import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import path from 'node:path';
import os from 'node:os';
import * as fs from 'node:fs/promises';
import { buildGlb, decodeImageDataUrl, validateMesh } from './export-glb.mjs';
import { createLabServer, normalizeExportName, parsePort, MAX_BODY_BYTES } from './server.mjs';

const PNG = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Wl6jK8AAAAASUVORK5CYII=';
function sampleMesh() {
  return {
    positions: [0, 0, 0, 2, 0, 0, 0, 3, 0, 0, 0, -1],
    normals: [0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1],
    uvs: [0, 1, 1, 1, 0, 0, 0, 1],
    indices: [0, 1, 2, 0, 2, 3, 0, 3, 1],
    groups: [{ start: 0, count: 3, material: 0 }, { start: 3, count: 3, material: 1 },
      { start: 6, count: 3, material: 2 }],
  };
}
function parseGlb(bytes) {
  assert.equal(bytes.readUInt32LE(0), 0x46546c67);
  assert.equal(bytes.readUInt32LE(4), 2);
  assert.equal(bytes.readUInt32LE(8), bytes.length);
  assert.equal(bytes.readUInt32LE(16), 0x4e4f534a);
  const jsonLength = bytes.readUInt32LE(12);
  const json = JSON.parse(bytes.toString('utf8', 20, 20 + jsonLength));
  const binHeader = 20 + jsonLength;
  const binLength = bytes.readUInt32LE(binHeader);
  assert.equal(bytes.readUInt32LE(binHeader + 4), 0x004e4942);
  assert.equal(binHeader + 8 + binLength, bytes.length);
  const binary = bytes.subarray(binHeader + 8);
  assert.ok(binary.length >= json.buffers[0].byteLength);
  assert.ok(binary.length - json.buffers[0].byteLength <= 3);
  return { json, binary };
}

test('GLB stores aligned, bounded accessors, embedded photo, and distinct surface materials', () => {
  const mesh = sampleMesh();
  const glb = buildGlb({ mesh, imageDataUrl: PNG, name: 'Proof facade', metadata: { certainty: 'inferred depth' } });
  const { json, binary } = parseGlb(glb);
  assert.deepEqual(json.accessors[0].min, [0, 0, -1]);
  assert.deepEqual(json.accessors[0].max, [2, 3, 0]);
  assert.deepEqual(json.meshes[0].primitives.map((item) => item.material), [0, 1, 2]);
  assert.deepEqual(json.meshes[0].primitives.map((item) => json.accessors[item.indices].count), [3, 3, 3]);
  assert.equal(json.materials[0].pbrMetallicRoughness.baseColorTexture.index, 0);
  assert.equal(json.materials[1].pbrMetallicRoughness.baseColorTexture, undefined);
  assert.equal(json.materials[2].pbrMetallicRoughness.baseColorTexture, undefined);
  assert.equal(json.extras.reconstructionLab.metadata.certainty, 'inferred depth');
  for (const view of json.bufferViews) {
    assert.equal(view.byteOffset % 4, 0);
    assert.ok(view.byteOffset + view.byteLength <= json.buffers[0].byteLength);
  }
  for (const accessor of json.accessors) {
    const view = json.bufferViews[accessor.bufferView];
    const width = { SCALAR: 1, VEC2: 2, VEC3: 3 }[accessor.type];
    assert.ok((accessor.byteOffset ?? 0) + accessor.count * width * 4 <= view.byteLength);
  }
  const photoView = json.bufferViews[json.images[0].bufferView];
  assert.deepEqual(binary.subarray(photoView.byteOffset, photoView.byteOffset + photoView.byteLength),
    decodeImageDataUrl(PNG).bytes);
  const indexView = json.bufferViews[json.accessors[3].bufferView];
  assert.deepEqual(Array.from({ length: mesh.indices.length }, (_, i) => binary.readUInt32LE(indexView.byteOffset + i * 4)), mesh.indices);
});

test('mesh validation rejects non-finite values, invalid indices, mismatched attributes and overlapping groups', () => {
  for (const change of [
    (m) => { m.positions[0] = NaN; },
    (m) => { m.positions[0] = Infinity; },
    (m) => { m.positions[0] = 1e20; },
    (m) => { m.normals[0] = 0.5; },
    (m) => { m.indices[0] = -1; },
    (m) => { m.indices[0] = 4; },
    (m) => { m.indices[0] = 0.5; },
    (m) => { m.uvs.pop(); },
    (m) => { m.indices.pop(); },
    (m) => { m.groups[1].start = 0; },
    (m) => { m.groups[0].material = 9; },
    (m) => { m.groups.pop(); },
  ]) {
    const mesh = sampleMesh();
    change(mesh);
    assert.throws(() => validateMesh(mesh), TypeError);
  }
  const typed = sampleMesh();
  typed.positions = new Float32Array(typed.positions);
  typed.indices = new Uint32Array(typed.indices);
  assert.equal(validateMesh(typed).stats.vertices, 4);
});

test('image validation rejects arbitrary bytes, mismatched MIME and truncated PNG chunks', () => {
  assert.equal(decodeImageDataUrl(PNG).width, 1);
  for (const value of ['', 'https://example.invalid/photo.jpg', 'data:text/html;base64,YQ==',
    'data:image/png;base64,YQ==', PNG.replace('image/png', 'image/jpeg'), PNG.slice(0, -4)]) {
    assert.throws(() => decodeImageDataUrl(value), TypeError);
  }
});

test('export names and CLI ports cannot carry paths or invalid port values', () => {
  assert.equal(normalizeExportName('Fachada del portal'), 'fachada-del-portal');
  for (const value of ['../game', '..\\game', 'C:\\game', 'a/b', '\0', '???']) {
    assert.throws(() => normalizeExportName(value));
  }
  assert.equal(parsePort([], {}), 8767);
  assert.equal(parsePort(['--port=8769'], {}), 8769);
  assert.equal(parsePort(['--port', '8770'], { RECONSTRUCTION_LAB_PORT: '8768' }), 8770);
  assert.equal(parsePort([], { RECONSTRUCTION_LAB_PORT: '8768' }), 8768);
  for (const args of [['--port', '0'], ['--port=65536'], ['--port'], ['--host=0.0.0.0']]) {
    assert.throws(() => parsePort(args, {}));
  }
});

function request(port, route, { method = 'GET', headers = {}, body } = {}) {
  return new Promise((resolve, reject) => {
    const outgoing = http.request({ hostname: '127.0.0.1', port, path: route, method, headers }, (incoming) => {
      const chunks = [];
      incoming.on('data', (chunk) => chunks.push(chunk));
      incoming.on('end', () => resolve({ status: incoming.statusCode, headers: incoming.headers, body: Buffer.concat(chunks) }));
      incoming.on('error', reject);
    });
    outgoing.on('error', reject);
    outgoing.end(body);
  });
}

test('loopback server serves only whitelisted files and exports only inside outputs', async (t) => {
  const fixture = await fs.mkdtemp(path.join(os.tmpdir(), 'reconstruction-lab-test-'));
  const labRoot = path.join(fixture, 'lab');
  const referencesRoot = path.join(fixture, 'references');
  await fs.mkdir(labRoot);
  await fs.mkdir(referencesRoot);
  await fs.writeFile(path.join(labRoot, 'index.html'), '<!doctype html><title>Lab test</title>');
  await fs.writeFile(path.join(labRoot, 'server.mjs'), 'never expose this server source');
  await fs.writeFile(path.join(fixture, 'private.txt'), 'not public');
  await fs.writeFile(path.join(referencesRoot, 'reference.png'), decodeImageDataUrl(PNG).bytes);
  await fs.writeFile(path.join(referencesRoot, 'unlisted.png'), decodeImageDataUrl(PNG).bytes);
  await fs.writeFile(path.join(referencesRoot, 'references.json'), JSON.stringify({ source: 'Mapillary', references: [
    { id: 'reference', url: 'https://example.invalid/source', local_file: 'reference.png' },
    { id: 'bad', local_file: '../private.txt' },
  ] }));
  const server = createLabServer({ labRoot, referencesRoot });
  await new Promise((resolve, reject) => { server.once('error', reject); server.listen(0, '127.0.0.1', resolve); });
  t.after(async () => {
    await new Promise((resolve) => server.close(resolve));
    await fs.rm(fixture, { recursive: true, force: true });
  });
  const port = server.address().port;
  assert.equal((await request(port, '/')).status, 200);
  assert.equal((await request(port, '/', { method: 'HEAD' })).body.length, 0);
  const health = await request(port, '/api/health');
  assert.equal(JSON.parse(health.body).app, 'reconstruction-lab');
  const references = JSON.parse((await request(port, '/api/references')).body);
  assert.equal(references.source, 'Mapillary');
  assert.equal(references.references.length, 1);
  assert.equal(references.references[0].localUrl, '/references/reference.png');
  assert.equal((await request(port, references.references[0].localUrl)).status, 200);
  for (const route of ['/server.mjs', '/export-glb.mjs', '/private.txt', '/../private.txt',
    '/%2e%2e/private.txt', '/references/%2e%2e/private.txt', '/references/unlisted.png',
    '/outputs/../private.txt', '/%5c..%5cprivate.txt', '/references/reference.png%00']) {
    assert.equal((await request(port, route)).status, 404, route);
  }
  assert.equal((await request(port, '/', { headers: { Host: 'attacker.invalid' } })).status, 403);
  const payload = JSON.stringify({ name: 'Portal study', mesh: sampleMesh(), imageDataUrl: PNG,
    metadata: { depth: { value: 1, certainty: 'user assumption' } } });
  const exportHeaders = { 'Content-Type': 'application/json' };
  assert.equal((await request(port, '/api/export', { method: 'POST', headers: { ...exportHeaders,
    Origin: 'https://attacker.invalid' }, body: payload })).status, 403);
  assert.equal((await request(port, '/api/export', { method: 'POST', headers: { 'Content-Type': 'text/plain' }, body: payload })).status, 415);
  assert.equal((await request(port, '/api/export', { method: 'POST', headers: { ...exportHeaders,
    'Content-Length': MAX_BODY_BYTES + 1 } })).status, 413);
  assert.equal((await request(port, '/api/export', { method: 'POST', headers: exportHeaders, body: '{' })).status, 400);
  assert.equal((await request(port, '/api/export', { method: 'POST', headers: exportHeaders,
    body: JSON.stringify({ ...JSON.parse(payload), name: '../game' }) })).status, 400);
  const exported = await request(port, '/api/export', { method: 'POST', headers: exportHeaders, body: payload });
  assert.equal(exported.status, 201, exported.body.toString());
  const result = JSON.parse(exported.body);
  assert.equal(result.ok, true);
  assert.match(result.glbUrl, /^\/outputs\/portal-study-[a-zA-Z0-9_-]+\.glb$/);
  const downloaded = await request(port, result.glbUrl);
  assert.equal(downloaded.status, 200);
  parseGlb(downloaded.body);
  const saved = JSON.parse((await request(port, result.metadataUrl)).body);
  assert.equal(saved.metadata.depth.certainty, 'user assumption');
  assert.equal(saved.stats.triangles, 3);
  assert.deepEqual((await fs.readdir(labRoot)).sort(), ['index.html', 'outputs', 'server.mjs']);
  assert.equal((await fs.readdir(path.join(labRoot, 'outputs'))).length, 2);
  assert.equal(await fs.readFile(path.join(fixture, 'private.txt'), 'utf8'), 'not public');
});
