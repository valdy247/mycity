// A small, dependency-free glTF 2.0 binary writer for the reconstruction lab.
// Geometry uses meters, +Y up, with the photographed facade at Z = 0.
import { Buffer } from 'node:buffer';

export const MAX_VERTICES = 250_000;
export const MAX_INDICES = 1_500_000;
export const MAX_IMAGE_BYTES = 20 * 1024 * 1024;

function fail(message) {
  throw new TypeError(message);
}

function numericArray(value, name, count, limit = 1_000_000) {
  if (!Array.isArray(value) && !(ArrayBuffer.isView(value) && !(value instanceof DataView))) {
    fail(`${name} must be an array.`);
  }
  if (value.length !== count) fail(`${name} must contain ${count} numbers.`);
  const result = new Float32Array(count);
  for (let i = 0; i < count; i++) {
    const number = value[i];
    if (typeof number !== 'number' || !Number.isFinite(number) || Math.abs(number) > limit) {
      fail(`${name}[${i}] must be finite and within +/-${limit}.`);
    }
    result[i] = number;
  }
  return result;
}

export function validateMesh(mesh) {
  if (!mesh || typeof mesh !== 'object' || Array.isArray(mesh)) fail('mesh is required.');
  const positionCount = mesh.positions?.length;
  if (!Number.isInteger(positionCount) || positionCount < 9 || positionCount % 3 !== 0) {
    fail('positions must contain at least three XYZ vertices.');
  }
  const vertexCount = positionCount / 3;
  if (vertexCount > MAX_VERTICES) fail(`mesh exceeds ${MAX_VERTICES} vertices.`);
  const positions = numericArray(mesh.positions, 'positions', positionCount);
  const normals = numericArray(mesh.normals, 'normals', positionCount, 1.001);
  const uvs = numericArray(mesh.uvs, 'uvs', vertexCount * 2);
  for (let i = 0; i < normals.length; i += 3) {
    const length = Math.hypot(normals[i], normals[i + 1], normals[i + 2]);
    if (Math.abs(length - 1) > 0.002) fail('normals must be unit vectors.');
  }
  if ((!Array.isArray(mesh.indices) && !ArrayBuffer.isView(mesh.indices)) ||
      mesh.indices.length < 3 || mesh.indices.length % 3 !== 0 || mesh.indices.length > MAX_INDICES) {
    fail(`indices must contain complete triangles, up to ${MAX_INDICES} entries.`);
  }
  const indices = new Uint32Array(mesh.indices.length);
  for (let i = 0; i < indices.length; i++) {
    const index = mesh.indices[i];
    if (!Number.isInteger(index) || index < 0 || index >= vertexCount) {
      fail(`indices[${i}] is outside the vertex array.`);
    }
    indices[i] = index;
  }
  const sourceGroups = mesh.groups ?? [{ start: 0, count: indices.length, material: 0 }];
  if (!Array.isArray(sourceGroups) || sourceGroups.length === 0 || sourceGroups.length > 1024) {
    fail('groups must be a nonempty array of at most 1024 material groups.');
  }
  let covered = 0;
  const groups = sourceGroups.map((group) => {
    if (!group || group.start !== covered || !Number.isInteger(group.count) || group.count < 3 ||
        group.count % 3 !== 0 || group.start + group.count > indices.length ||
        ![0, 1, 2].includes(group.material)) {
      fail('groups must cover all triangles in order, using materials 0, 1, or 2.');
    }
    covered += group.count;
    return { start: group.start, count: group.count, material: group.material };
  });
  if (covered !== indices.length) fail('groups must cover all indices.');
  const min = [Infinity, Infinity, Infinity];
  const max = [-Infinity, -Infinity, -Infinity];
  for (let i = 0; i < positions.length; i++) {
    const axis = i % 3;
    min[axis] = Math.min(min[axis], positions[i]);
    max[axis] = Math.max(max[axis], positions[i]);
  }
  return {
    positions, normals, uvs, indices, groups, bounds: { min, max },
    stats: { vertices: vertexCount, triangles: indices.length / 3, primitives: groups.length },
  };
}

function validateDimensions(width, height) {
  if (!Number.isInteger(width) || !Number.isInteger(height) || width < 1 || height < 1 ||
      width > 16384 || height > 16384 || width * height > 64_000_000) {
    fail('Image dimensions must be positive and at most 64 megapixels / 16384 per side.');
  }
  return { width, height };
}

function pngDimensions(bytes) {
  const signature = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  if (bytes.length < 45 || !bytes.subarray(0, 8).equals(signature) ||
      bytes.toString('ascii', 12, 16) !== 'IHDR' || bytes.readUInt32BE(8) !== 13) {
    fail('The PNG image has an invalid header.');
  }
  const dimensions = validateDimensions(bytes.readUInt32BE(16), bytes.readUInt32BE(20));
  let offset = 8;
  let sawData = false;
  while (offset + 12 <= bytes.length) {
    const length = bytes.readUInt32BE(offset);
    if (offset + length + 12 > bytes.length) fail('The PNG image is truncated.');
    const type = bytes.toString('ascii', offset + 4, offset + 8);
    if (type === 'IDAT') sawData = true;
    offset += length + 12;
    if (type === 'IEND') {
      if (length !== 0 || offset !== bytes.length || !sawData) fail('The PNG image has invalid chunks.');
      return dimensions;
    }
  }
  fail('The PNG image is missing its end marker.');
}

function jpegDimensions(bytes) {
  if (bytes.length < 12 || bytes[0] !== 0xff || bytes[1] !== 0xd8 ||
      bytes[bytes.length - 2] !== 0xff || bytes[bytes.length - 1] !== 0xd9) {
    fail('The JPEG image has an invalid header or end marker.');
  }
  let offset = 2;
  while (offset < bytes.length - 2) {
    if (bytes[offset++] !== 0xff) fail('The JPEG image has an invalid marker.');
    while (bytes[offset] === 0xff) offset++;
    const marker = bytes[offset++];
    if (marker === 0xda || marker === 0xd9) break;
    if (marker === 0x01 || (marker >= 0xd0 && marker <= 0xd7)) continue;
    if (offset + 2 > bytes.length) break;
    const length = bytes.readUInt16BE(offset);
    if (length < 2 || offset + length > bytes.length) break;
    if ([0xc0, 0xc1, 0xc2, 0xc3, 0xc5, 0xc6, 0xc7, 0xc9, 0xca, 0xcb, 0xcd, 0xce, 0xcf].includes(marker)) {
      if (length < 8) fail('The JPEG image has an invalid frame.');
      return validateDimensions(bytes.readUInt16BE(offset + 5), bytes.readUInt16BE(offset + 3));
    }
    offset += length;
  }
  fail('The JPEG image is missing a supported frame header.');
}

export function decodeImageDataUrl(dataUrl) {
  if (typeof dataUrl !== 'string' || dataUrl.length > Math.ceil(MAX_IMAGE_BYTES * 4 / 3) + 64) {
    fail('A PNG or JPEG image data URL of at most 20 MB is required.');
  }
  const match = /^data:(image\/(?:png|jpeg));base64,([A-Za-z0-9+/]+={0,2})$/.exec(dataUrl);
  if (!match || match[2].length % 4 !== 0) fail('imageDataUrl must be a base64 PNG or JPEG data URL.');
  const bytes = Buffer.from(match[2], 'base64');
  if (!bytes.length || bytes.length > MAX_IMAGE_BYTES || bytes.toString('base64') !== match[2]) {
    fail('The image data is invalid or too large.');
  }
  const dimensions = match[1] === 'image/png' ? pngDimensions(bytes) : jpegDimensions(bytes);
  return { bytes, mimeType: match[1], ...dimensions };
}

function floatBuffer(values) {
  const buffer = Buffer.alloc(values.length * 4);
  for (let i = 0; i < values.length; i++) buffer.writeFloatLE(values[i], i * 4);
  return buffer;
}

export function buildGlb({ mesh, imageDataUrl, name = 'Facade study', metadata = {} }) {
  const geometry = validateMesh(mesh);
  const photo = decodeImageDataUrl(imageDataUrl);
  const binaryParts = [];
  const bufferViews = [];
  let binaryLength = 0;
  function addView(buffer, target) {
    const padding = (4 - binaryLength % 4) % 4;
    if (padding) { binaryParts.push(Buffer.alloc(padding)); binaryLength += padding; }
    const view = { buffer: 0, byteOffset: binaryLength, byteLength: buffer.length };
    if (target) view.target = target;
    const index = bufferViews.push(view) - 1;
    binaryParts.push(buffer);
    binaryLength += buffer.length;
    return index;
  }
  const positionView = addView(floatBuffer(geometry.positions), 34962);
  const normalView = addView(floatBuffer(geometry.normals), 34962);
  const uvView = addView(floatBuffer(geometry.uvs), 34962);
  const indexBuffer = Buffer.alloc(geometry.indices.length * 4);
  for (let i = 0; i < geometry.indices.length; i++) indexBuffer.writeUInt32LE(geometry.indices[i], i * 4);
  const indexView = addView(indexBuffer, 34963);
  const imageView = addView(photo.bytes);
  const accessors = [
    { bufferView: positionView, componentType: 5126, count: geometry.stats.vertices, type: 'VEC3', ...geometry.bounds },
    { bufferView: normalView, componentType: 5126, count: geometry.stats.vertices, type: 'VEC3' },
    { bufferView: uvView, componentType: 5126, count: geometry.stats.vertices, type: 'VEC2' },
  ];
  const primitives = geometry.groups.map((group) => {
    const indices = accessors.push({ bufferView: indexView, byteOffset: group.start * 4,
      componentType: 5125, count: group.count, type: 'SCALAR' }) - 1;
    return { attributes: { POSITION: 0, NORMAL: 1, TEXCOORD_0: 2 }, indices, material: group.material, mode: 4 };
  });
  const document = {
    asset: { version: '2.0', generator: 'Reconstruction Lab / original dependency-free GLB writer' },
    scene: 0,
    scenes: [{ nodes: [0] }],
    nodes: [{ mesh: 0, name: String(name).slice(0, 160) }],
    meshes: [{ name: String(name).slice(0, 160), primitives }],
    materials: [
      { name: 'Photograph: front only', doubleSided: true, pbrMetallicRoughness:
        { baseColorTexture: { index: 0 }, metallicFactor: 0, roughnessFactor: 1 } },
      { name: 'Neutral: sides, back, observed column', doubleSided: true, pbrMetallicRoughness:
        { baseColorFactor: [0.60, 0.64, 0.65, 1], metallicFactor: 0, roughnessFactor: 1 } },
      { name: 'Inferred: completed column', doubleSided: true, pbrMetallicRoughness:
        { baseColorFactor: [0.88, 0.57, 0.24, 1], metallicFactor: 0, roughnessFactor: 1 } },
    ],
    textures: [{ sampler: 0, source: 0 }],
    samplers: [{ magFilter: 9729, minFilter: 9729, wrapS: 33071, wrapT: 33071 }],
    images: [{ bufferView: imageView, mimeType: photo.mimeType, name: 'Source photograph' }],
    accessors, bufferViews, buffers: [{ byteLength: binaryLength }],
    extras: { reconstructionLab: { units: 'meters', facadePlane: 'Z = 0', depthDirection: '-Z',
      kind: 'Single-image, user-parameterized reconstruction', metadata } },
  };
  const json = Buffer.from(JSON.stringify(document), 'utf8');
  const jsonPadding = (4 - json.length % 4) % 4;
  const binaryPadding = (4 - binaryLength % 4) % 4;
  const jsonChunkLength = json.length + jsonPadding;
  const binChunkLength = binaryLength + binaryPadding;
  const header = Buffer.alloc(20);
  header.writeUInt32LE(0x46546c67, 0);
  header.writeUInt32LE(2, 4);
  header.writeUInt32LE(12 + 8 + jsonChunkLength + 8 + binChunkLength, 8);
  header.writeUInt32LE(jsonChunkLength, 12);
  header.writeUInt32LE(0x4e4f534a, 16);
  const binHeader = Buffer.alloc(8);
  binHeader.writeUInt32LE(binChunkLength, 0);
  binHeader.writeUInt32LE(0x004e4942, 4);
  return Buffer.concat([header, json, Buffer.alloc(jsonPadding, 0x20), binHeader,
    ...binaryParts, Buffer.alloc(binaryPadding)]);
}
