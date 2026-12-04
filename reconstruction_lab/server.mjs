// Loopback-only local workspace. No packages, remote services, or game writes.
import http from 'node:http';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { randomUUID } from 'node:crypto';
import { createReadStream } from 'node:fs';
import * as fs from 'node:fs/promises';
import { buildGlb, validateMesh } from './export-glb.mjs';

const DEFAULT_LAB_ROOT = path.dirname(fileURLToPath(import.meta.url));
export const MAX_BODY_BYTES = 30 * 1024 * 1024;
const STATIC_FILES = new Set(['index.html', 'app.mjs', 'app.js', 'style.css', 'styles.css',
  'geometry-core.mjs', 'geometry.mjs']);
const MIME = { '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8', '.js': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg',
  '.png': 'image/png', '.md': 'text/plain; charset=utf-8', '.glb': 'model/gltf-binary' };

function httpError(status, message) {
  return Object.assign(new Error(message), { status });
}

export function normalizeExportName(value = 'facade-study') {
  if (typeof value !== 'string' || value.length > 120 || /[\\/\0]|\.\./.test(value)) {
    throw httpError(400, 'Export name must be a short name without paths.');
  }
  const name = value.normalize('NFKD').replace(/[\u0300-\u036f]/g, '')
    .toLowerCase().trim().replace(/[^a-z0-9_-]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 64);
  if (!name) throw httpError(400, 'Export name must contain a letter or number.');
  return name;
}

function isWithin(root, target) {
  const relative = path.relative(root, target);
  return relative !== '..' && !relative.startsWith(`..${path.sep}`) && !path.isAbsolute(relative);
}

async function safeFile(root, name) {
  if (!name || name !== path.basename(name) || /[\\/\0]/.test(name)) throw httpError(404, 'File not found.');
  const target = path.join(root, name);
  try {
    const [rootReal, rootItem, item, targetReal] = await Promise.all([
      fs.realpath(root), fs.lstat(root), fs.lstat(target), fs.realpath(target),
    ]);
    if (!rootItem.isDirectory() || rootItem.isSymbolicLink() || !item.isFile() || item.isSymbolicLink() || !isWithin(rootReal, targetReal)) {
      throw httpError(404, 'File not found.');
    }
    return { target: targetReal, size: item.size };
  } catch (error) {
    if (error.code === 'ENOENT' || error.code === 'ENOTDIR') throw httpError(404, 'File not found.');
    throw error;
  }
}

function commonHeaders(response) {
  response.setHeader('X-Content-Type-Options', 'nosniff');
  response.setHeader('Referrer-Policy', 'no-referrer');
  response.setHeader('Cross-Origin-Resource-Policy', 'same-origin');
  response.setHeader('Cache-Control', 'no-store');
  response.setHeader('Content-Security-Policy', "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; connect-src 'self'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'self'");
}

function jsonResponse(response, status, value, head = false) {
  const bytes = Buffer.from(JSON.stringify(value));
  response.writeHead(status, { 'Content-Type': MIME['.json'], 'Content-Length': bytes.length });
  response.end(head ? undefined : bytes);
}

async function sendFile(request, response, root, name, download = false) {
  const { target, size } = await safeFile(root, name);
  response.setHeader('Content-Type', MIME[path.extname(name).toLowerCase()] ?? 'application/octet-stream');
  response.setHeader('Content-Length', size);
  if (download) response.setHeader('Content-Disposition', `attachment; filename="${name}"`);
  response.writeHead(200);
  if (request.method === 'HEAD') return response.end();
  const stream = createReadStream(target);
  stream.on('error', () => response.destroy());
  response.on('close', () => stream.destroy());
  stream.pipe(response);
}

async function loadReferences(root) {
  try {
    const file = await safeFile(root, 'references.json');
    if (file.size > 1024 * 1024) throw new Error('Reference manifest is unexpectedly large.');
    const manifest = JSON.parse(await fs.readFile(file.target, 'utf8'));
    const references = [];
    for (const entry of Array.isArray(manifest.references) ? manifest.references : []) {
      const name = entry.local_file;
      if (typeof name !== 'string' || !/^[A-Za-z0-9_-]+\.(?:jpg|jpeg|png)$/i.test(name)) continue;
      try {
        await safeFile(root, name);
        references.push({ ...entry, name, localUrl: `/references/${encodeURIComponent(name)}` });
      } catch (error) {
        if (error.status !== 404) throw error;
      }
    }
    return { ...manifest, references, manifestUrl: '/references/references.json' };
  } catch (error) {
    if (error.status === 404) return { references: [], manifestUrl: '/references/references.json' };
    throw error;
  }
}

function readJson(request) {
  if (request.headers['content-type']?.split(';')[0].trim().toLowerCase() !== 'application/json') {
    request.resume();
    throw httpError(415, 'Send application/json.');
  }
  const declared = request.headers['content-length'];
  if (declared && (!/^\d+$/.test(declared) || Number(declared) > MAX_BODY_BYTES)) {
    request.resume();
    throw httpError(413, 'Export request exceeds 30 MB.');
  }
  return new Promise((resolve, reject) => {
    let size = 0;
    let exceeded = false;
    const chunks = [];
    request.on('data', (chunk) => {
      size += chunk.length;
      if (size > MAX_BODY_BYTES) {
        if (!exceeded) { exceeded = true; chunks.length = 0; reject(httpError(413, 'Export request exceeds 30 MB.')); }
      } else if (!exceeded) chunks.push(chunk);
    });
    request.on('end', () => {
      if (exceeded) return;
      try { resolve(JSON.parse(Buffer.concat(chunks).toString('utf8'))); }
      catch { reject(httpError(400, 'Request body is not valid JSON.')); }
    });
    request.on('error', reject);
    request.on('aborted', () => reject(httpError(400, 'Request was interrupted.')));
  });
}

async function saveExport(labRoot, payload) {
  if (!payload || typeof payload !== 'object' || Array.isArray(payload)) throw httpError(400, 'Export payload is required.');
  const name = normalizeExportName(payload.name);
  const metadata = payload.metadata ?? {};
  if (!metadata || typeof metadata !== 'object' || Array.isArray(metadata) ||
      Buffer.byteLength(JSON.stringify(metadata)) > 512 * 1024) {
    throw httpError(400, 'metadata must be an object of at most 512 KB.');
  }
  let geometry;
  let glb;
  try {
    geometry = validateMesh(payload.mesh);
    glb = buildGlb({ mesh: payload.mesh, imageDataUrl: payload.imageDataUrl, name, metadata });
  } catch (error) {
    if (error instanceof TypeError || error instanceof RangeError) throw httpError(400, error.message);
    throw error;
  }
  const outputsRoot = path.join(labRoot, 'outputs');
  await fs.mkdir(outputsRoot, { recursive: true });
  const [rootReal, outputReal, outputItem] = await Promise.all([
    fs.realpath(labRoot), fs.realpath(outputsRoot), fs.lstat(outputsRoot),
  ]);
  if (!outputItem.isDirectory() || outputItem.isSymbolicLink() || !isWithin(rootReal, outputReal)) {
    throw httpError(500, 'The outputs directory must be a real directory inside the lab.');
  }
  const createdAt = new Date().toISOString();
  const basename = `${name}-${createdAt.replace(/[-:.]/g, '').toLowerCase()}-${randomUUID().slice(0, 8)}`;
  const glbName = `${basename}.glb`;
  const metadataName = `${basename}.json`;
  const glbPath = path.join(outputReal, glbName);
  const metadataPath = path.join(outputReal, metadataName);
  const savedMetadata = { schema: 1, name, createdAt, file: glbName, bytes: glb.length,
    stats: geometry.stats, bounds: geometry.bounds, units: 'meters',
    reconstruction: 'Single-image, user-parameterized reconstruction; hidden geometry is inferred.', metadata };
  let wroteGlb = false;
  try {
    await fs.writeFile(glbPath, glb, { flag: 'wx' });
    wroteGlb = true;
    await fs.writeFile(metadataPath, `${JSON.stringify(savedMetadata, null, 2)}\n`, { flag: 'wx' });
  } catch (error) {
    if (wroteGlb) await fs.unlink(glbPath).catch(() => {});
    throw error;
  }
  return { ok: true, name, glbUrl: `/outputs/${glbName}`, metadataUrl: `/outputs/${metadataName}`,
    bytes: glb.length, stats: geometry.stats };
}

export function createLabServer({ labRoot = DEFAULT_LAB_ROOT,
  referencesRoot = path.resolve(DEFAULT_LAB_ROOT, '../assets/references/monte-pila-matadero') } = {}) {
  labRoot = path.resolve(labRoot);
  referencesRoot = path.resolve(referencesRoot);
  const server = http.createServer(async (request, response) => {
    commonHeaders(response);
    try {
      const port = request.socket.localPort;
      const hosts = new Set([`127.0.0.1:${port}`, `localhost:${port}`]);
      if (!hosts.has(request.headers.host)) throw httpError(403, 'Use the loopback address shown by the launcher.');
      if (request.headers.origin && ![...hosts].some((host) => request.headers.origin === `http://${host}`)) {
        throw httpError(403, 'Cross-origin requests are disabled.');
      }
      let route;
      try { route = decodeURIComponent((request.url ?? '').split('?')[0]); }
      catch { throw httpError(400, 'Invalid URL encoding.'); }
      if (!route.startsWith('/') || /[\\\0]/.test(route) || route.split('/').some((part) => part === '..' || part === '.')) {
        throw httpError(404, 'Route not found.');
      }
      if (request.method === 'POST' && route === '/api/export') {
        return jsonResponse(response, 201, await saveExport(labRoot, await readJson(request)));
      }
      if (!['GET', 'HEAD'].includes(request.method)) {
        request.resume();
        response.setHeader('Allow', route === '/api/export' ? 'POST' : 'GET, HEAD');
        throw httpError(405, 'Method not allowed.');
      }
      const head = request.method === 'HEAD';
      if (route === '/api/health') return jsonResponse(response, 200,
        { ok: true, app: 'reconstruction-lab', root: labRoot, port }, head);
      if (route === '/api/references') return jsonResponse(response, 200, await loadReferences(referencesRoot), head);
      if (route.startsWith('/references/')) {
        const name = route.slice('/references/'.length);
        const manifest = await loadReferences(referencesRoot);
        if (!['references.json', 'README.md', ...manifest.references.map((entry) => entry.name)].includes(name)) {
          throw httpError(404, 'Reference not found.');
        }
        return await sendFile(request, response, referencesRoot, name);
      }
      if (route.startsWith('/outputs/')) {
        const name = route.slice('/outputs/'.length);
        if (!/^[a-z0-9][a-z0-9_-]{0,120}\.(?:glb|json)$/.test(name)) throw httpError(404, 'Output not found.');
        return await sendFile(request, response, path.join(labRoot, 'outputs'), name, true);
      }
      const name = route === '/' ? 'index.html' : route.slice(1);
      if (!STATIC_FILES.has(name)) throw httpError(404, 'Route not found.');
      return await sendFile(request, response, labRoot, name);
    } catch (error) {
      if (response.headersSent) { response.destroy(); return; }
      // A rejected POST may still advertise unread bytes. Do not reuse that
      // socket for another request, which would be parsed as its body.
      if (request.method === 'POST' && !request.complete) {
        response.setHeader('Connection', 'close');
        request.resume();
      }
      const status = error.status ?? 500;
      if (status === 500) console.error('[reconstruction-lab]', error.message);
      jsonResponse(response, status, { ok: false, error: status === 500 ? 'Local server error. See the server log.' : error.message }, request.method === 'HEAD');
    }
  });
  server.requestTimeout = 60_000;
  server.headersTimeout = 15_000;
  return server;
}

export function parsePort(args = process.argv.slice(2), environment = process.env) {
  let value = environment.RECONSTRUCTION_LAB_PORT ?? '8767';
  for (let i = 0; i < args.length; i++) {
    if (args[i] === '--port') value = args[++i];
    else if (args[i].startsWith('--port=')) value = args[i].slice(7);
    else throw new Error(`Unknown argument: ${args[i]}`);
  }
  if (!/^\d+$/.test(String(value)) || Number(value) < 1 || Number(value) > 65535) throw new Error('Port must be an integer from 1 to 65535.');
  return Number(value);
}

if (process.argv[1] && pathToFileURL(path.resolve(process.argv[1])).href === import.meta.url) {
  try {
    const port = parsePort();
    const server = createLabServer();
    server.on('error', (error) => { console.error(`[reconstruction-lab] ${error.message}`); process.exitCode = 1; });
    server.listen(port, '127.0.0.1', () => {
      console.log(`Reconstruction Lab: http://127.0.0.1:${port}`);
      console.log(`Exports remain inside ${path.join(DEFAULT_LAB_ROOT, 'outputs')}`);
    });
    for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => server.close(() => process.exit(0)));
  } catch (error) { console.error(`[reconstruction-lab] ${error.message}`); process.exitCode = 1; }
}
