import test from 'node:test';
import assert from 'node:assert/strict';
import { fitHomography, evaluateHomography, projectPoint, inverse3, createFacadeMesh, completeColumn, mergeMeshes } from './geometry.mjs';

const CAMERA_PLANE_MAP = [96, -11, 220, 7, -83, 590, 0.012, -0.017, 1];
const facadeCorners = [{ x: 0, y: 0 }, { x: 12, y: 0 }, { x: 12, y: 6 }, { x: 0, y: 6 }];
const pairsFor = (points, matrix = CAMERA_PLANE_MAP) => points.map(source => ({ source, target: projectPoint(matrix, source) }));

function near(actual, expected, tolerance = 1e-8) {
  assert.ok(Math.abs(actual - expected) <= tolerance, `${actual} should be within ${tolerance} of ${expected}`);
}

function cross(a, b) {
  return [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
}

// Mesh closure is checked after welding by physical position because material,
// UV, and hard-normal boundaries intentionally duplicate vertices.
function closedMeshVolume(mesh) {
  const key = index => mesh.positions.slice(index * 3, index * 3 + 3).map(n => Math.round(n * 1e8)).join(',');
  const edges = new Map();
  let volume = 0;
  assert.equal(mesh.normals.length, mesh.positions.length);
  assert.equal(mesh.uvs.length * 3, mesh.positions.length * 2);
  for (const values of [mesh.positions, mesh.normals, mesh.uvs]) assert.ok(values.every(Number.isFinite));
  for (let i = 0; i < mesh.indices.length; i += 3) {
    const triangle = mesh.indices.slice(i, i + 3);
    assert.ok(triangle.every(n => Number.isInteger(n) && n >= 0 && n * 3 < mesh.positions.length));
    const xyz = triangle.map(index => mesh.positions.slice(index * 3, index * 3 + 3));
    const ab = xyz[1].map((n, k) => n - xyz[0][k]), ac = xyz[2].map((n, k) => n - xyz[0][k]);
    const geometricNormal = cross(ab, ac);
    assert.ok(Math.hypot(...geometricNormal) > 1e-12, 'triangle has positive area');
    const vertexNormal = mesh.normals.slice(triangle[0] * 3, triangle[0] * 3 + 3);
    assert.ok(geometricNormal.reduce((sum, n, k) => sum + n * vertexNormal[k], 0) > 0, 'winding agrees with outward normals');
    volume += xyz[0].reduce((sum, n, k) => sum + n * cross(xyz[1], xyz[2])[k], 0) / 6;
    for (let j = 0; j < 3; j++) {
      const a = key(triangle[j]), b = key(triangle[(j + 1) % 3]);
      assert.notEqual(a, b, 'welded edge is not degenerate');
      const edge = a < b ? `${a}|${b}` : `${b}|${a}`;
      const prior = edges.get(edge) ?? { count: 0, orientation: 0 };
      prior.count++;
      prior.orientation += a < b ? 1 : -1;
      edges.set(edge, prior);
    }
  }
  for (const [edge, { count, orientation }] of edges) {
    assert.equal(count, 2, `watertight edge ${edge}`);
    assert.equal(orientation, 0, `opposing edge direction ${edge}`);
  }
  let cursor = 0;
  for (const group of mesh.groups) {
    assert.equal(group.start, cursor);
    assert.ok(group.count > 0 && group.count % 3 === 0);
    for (let i = cursor / 3; i < (cursor + group.count) / 3; i++) assert.equal(mesh.materialIds[i], group.material);
    cursor += group.count;
  }
  assert.equal(cursor, mesh.indices.length);
  assert.equal(mesh.materialIds.length * 3, mesh.indices.length);
  assert.ok(volume > 0);
  return volume;
}

test('four pairs recover a perspective plane mapping at independent held-out points', () => {
  const validationPairs = pairsFor([{ x: 2.4, y: 1.3 }, { x: 5.5, y: 5.1 }, { x: 10.7, y: 2.8 }]);
  const fit = fitHomography(pairsFor(facadeCorners), { validationPairs });
  assert.ok(fit.fit.rms < 1e-8);
  assert.ok(fit.validation.rms < 1e-8);
  assert.equal(fit.validation.independent, true);
  assert.equal(fit.fit.count, 4);
  assert.equal(fit.validation.count, 3);
  for (const pair of validationPairs) {
    const back = projectPoint(fit.inverse, pair.target);
    near(back.x, pair.source.x);
    near(back.y, pair.source.y);
  }
  assert.match(fit.limitations, /no calibrated 3D camera/);
});

test('more than four observations use least squares; validation does not affect the fit', () => {
  const train = [];
  for (let y = 0; y <= 6; y += 2) for (let x = 0; x <= 12; x += 3) {
    const target = projectPoint(CAMERA_PLANE_MAP, { x, y });
    train.push({ source: { x, y }, target: { x: target.x + Math.sin(x * 3 + y) * 0.2, y: target.y + Math.cos(x + y * 2) * 0.2 } });
  }
  const validationPairs = pairsFor([{ x: 1.3, y: 2.2 }, { x: 10.2, y: 4.7 }]);
  const first = fitHomography(train, { validationPairs });
  const corruptedValidation = validationPairs.map(pair => ({ ...pair, target: { x: pair.target.x + 30, y: pair.target.y - 40 } }));
  const second = fitHomography(train, { validationPairs: corruptedValidation });
  assert.deepEqual(first.matrix, second.matrix, 'held-out targets cannot leak into fitting');
  assert.ok(first.fit.rms < 0.3);
  assert.ok(first.validation.rms < 0.3);
  assert.ok(second.validation.rms > 49);
});

test('normalization handles a plane and image with large coordinate offsets', () => {
  const original = [1.2, 0.03, 5000000, -0.02, 0.9, -2000000, 1e-9, -2e-9, 1];
  const points = [{ x: 1e7, y: 2e7 }, { x: 1e7 + 1400, y: 2e7 }, { x: 1e7 + 1400, y: 2e7 + 900 }, { x: 1e7, y: 2e7 + 900 }, { x: 1e7 + 700, y: 2e7 + 300 }];
  const fit = fitHomography(pairsFor(points, original));
  const actual = projectPoint(fit.matrix, { x: 1e7 + 450, y: 2e7 + 610 });
  const expected = projectPoint(original, { x: 1e7 + 450, y: 2e7 + 610 });
  near(actual.x, expected.x, 1e-6); near(actual.y, expected.y, 1e-6);
});

test('homogeneous fitting permits a valid map whose bottom-right coefficient is zero', () => {
  const original = [2, 0.2, 3, 0.1, -2, 4, 0.1, 0.2, 0];
  const points = [{ x: 1, y: 1 }, { x: 7, y: 1 }, { x: 7, y: 5 }, { x: 1, y: 5 }, { x: 4, y: 3 }];
  const fit = fitHomography(pairsFor(points, original));
  assert.ok(evaluateHomography(fit.matrix, pairsFor([{ x: 2.3, y: 4.1 }], original)).rms < 1e-9);
});

test('validation at a training source is rejected instead of called independent', () => {
  assert.throws(() => fitHomography(pairsFor(facadeCorners), { validationPairs: pairsFor([facadeCorners[0]]) }), /independent/);
});

test('collinear, three-on-one-line, repeated and nonfinite observations fail', () => {
  const onLine = Array.from({ length: 5 }, (_, i) => ({ x: i, y: i * 2 }));
  assert.throws(() => fitHomography(pairsFor(onLine)), /collinear/);
  const threeOnLine = [{ x: 0, y: 0 }, { x: 1, y: 0 }, { x: 2, y: 0 }, { x: 0, y: 2 }];
  assert.throws(() => fitHomography(pairsFor(threeOnLine)), /Degenerate/);
  assert.throws(() => fitHomography(pairsFor([facadeCorners[0], facadeCorners[0], facadeCorners[1], facadeCorners[2]])), /Degenerate/);
  assert.throws(() => fitHomography(pairsFor(facadeCorners).slice(0, 3)), /4 to/);
  const invalid = pairsFor(facadeCorners); invalid[0].target.x = Infinity;
  assert.throws(() => fitHomography(invalid), /finite/);
});

test('matrix inverse roundtrips and singular/horizon/finite limits are explicit', () => {
  const coordinate = { x: 4.2, y: 2.6 };
  const back = projectPoint(inverse3(CAMERA_PLANE_MAP), projectPoint(CAMERA_PLANE_MAP, coordinate));
  near(back.x, coordinate.x); near(back.y, coordinate.y);
  assert.throws(() => inverse3([1, 0, 0, 0, 0, 0, 0, 0, 1]), /Singular/);
  assert.throws(() => projectPoint([1, 0, 0, 0, 1, 0, 1, 0, -2], { x: 2, y: 3 }), /horizon/);
  assert.throws(() => projectPoint(CAMERA_PLANE_MAP, { x: NaN, y: 0 }), /finite/);
  assert.throws(() => projectPoint(CAMERA_PLANE_MAP, { x: 1e20, y: 0 }), /magnitude/);
  assert.throws(() => projectPoint([1, 0, 0, 0, 1, 0, 0, 0, 1e-15], { x: 1, y: 0 }), /magnitude/);
});

test('subdivided facade is a closed oriented prism with exact photo UVs at front vertices', () => {
  const mesh = createFacadeMesh({ width: 12, height: 6, depth: 1.7, homography: CAMERA_PLANE_MAP, imageWidth: 1600, imageHeight: 900, segmentsX: 9, segmentsY: 7 });
  near(closedMeshVolume(mesh), 12 * 6 * 1.7, 1e-8);
  assert.equal(mesh.groups[0].material, 0);
  assert.equal(mesh.groups[0].count, 9 * 7 * 6);
  assert.deepEqual(new Set(mesh.materialIds), new Set([0, 1]));
  const frontVertices = (9 + 1) * (7 + 1);
  for (let index = 0; index < frontVertices; index++) {
    const expected = projectPoint(CAMERA_PLANE_MAP, { x: mesh.positions[index * 3], y: mesh.positions[index * 3 + 1] });
    near(mesh.uvs[index * 2], expected.x / 1600, 1e-12);
    near(mesh.uvs[index * 2 + 1], expected.y / 900, 1e-12);
    assert.equal(mesh.positions[index * 3 + 2], 0);
  }
  assert.equal(mesh.metadata.uvOrigin, 'image-top-left');
  assert.equal(mesh.vertices, mesh.positions);
  assert.equal(mesh.uv, mesh.uvs);
});

test('front subdivision reduces within-triangle projective UV interpolation error', () => {
  const error = segmentsX => {
    const mesh = createFacadeMesh({ width: 12, height: 6, depth: 1, homography: CAMERA_PLANE_MAP, imageWidth: 1600, imageHeight: 900, segmentsX, segmentsY: segmentsX });
    const tri = mesh.indices.slice(0, 3);
    const x = tri.reduce((sum, index) => sum + mesh.positions[index * 3] / 3, 0);
    const y = tri.reduce((sum, index) => sum + mesh.positions[index * 3 + 1] / 3, 0);
    const interpolated = [0, 1].map(k => tri.reduce((sum, index) => sum + mesh.uvs[index * 2 + k] / 3, 0));
    const exact = projectPoint(CAMERA_PLANE_MAP, { x, y });
    return Math.hypot(interpolated[0] * 1600 - exact.x, interpolated[1] * 900 - exact.y);
  };
  assert.ok(error(24) < error(1) / 100);
});

test('facade cannot cross a projective horizon and unsafe dimensions fail', () => {
  const base = { width: 12, height: 6, depth: 1, homography: CAMERA_PLANE_MAP, imageWidth: 1600, imageHeight: 900 };
  assert.throws(() => createFacadeMesh({ ...base, homography: [1, 0, 0, 0, 1, 0, 1, 0, -5] }), /horizon crosses/);
  assert.throws(() => createFacadeMesh({ ...base, depth: 0 }), />=/);
  assert.throws(() => createFacadeMesh({ ...base, segmentsX: 1e6 }), /integer/);
  assert.throws(() => createFacadeMesh({ ...base, height: Infinity }), /finite/);
  assert.throws(() => createFacadeMesh({ ...base, imageWidth: 100 }), /outside the source image/);
  const extrapolated = createFacadeMesh({ ...base, imageWidth: 100, allowOutsideImage: true });
  assert.ok(extrapolated.uvs.some(n => n > 1));
});

test('column completion stops at both supplied planes, keeps radius, and labels evidence', () => {
  const result = completeColumn({ radius: 0.4, observedBottom: 1.2, observedTop: 2.8, baseY: 0, topY: 4.5, centerX: 2, centerZ: 0.5, segments: 48 });
  assert.deepEqual(result.segments.map(s => [s.from, s.to, s.status]), [[0, 1.2, 'inferred'], [1.2, 2.8, 'observed'], [2.8, 4.5, 'inferred']]);
  assert.ok(result.segments.every(segment => segment.evidence.length >= 2));
  assert.match(result.segments[0].evidence.join(' '), /base plane/);
  assert.match(result.segments[2].evidence.join(' '), /top plane/);
  near(result.metadata.observedLength, 1.6);
  near(result.metadata.inferredLength, 2.9);
  assert.match(result.metadata.observedMeaning, /circumference is a modeling assumption/);
  const { positions } = result.mesh;
  const ys = [];
  for (let i = 0; i < positions.length; i += 3) {
    const r = Math.hypot(positions[i] - 2, positions[i + 2] - 0.5);
    assert.ok(r < 1e-9 || Math.abs(r - 0.4) < 1e-9, 'all non-center vertices retain observed radius');
    ys.push(positions[i + 1]);
  }
  near(Math.min(...ys), 0); near(Math.max(...ys), 4.5);
  const polygonArea = 48 * 0.4 ** 2 * Math.sin(2 * Math.PI / 48) / 2;
  near(closedMeshVolume(result.mesh), polygonArea * 4.5, 1e-8);
  assert.deepEqual(new Set(result.mesh.materialIds), new Set([1, 2]));
});

test('fully observed interval needs no inferred extension; missing/contradictory evidence fails', () => {
  const result = completeColumn({ observedSection: { radius: 0.3, bottomY: 1, topY: 4 }, baseY: 1, topY: 4 });
  assert.equal(result.segments.length, 1);
  assert.equal(result.segments[0].status, 'observed');
  assert.equal(result.metadata.inferredLength, 0);
  assert.deepEqual(new Set(result.mesh.materialIds), new Set([1]));
  closedMeshVolume(result.mesh);
  const base = { radius: 0.4, observedBottom: 1, observedTop: 3, baseY: 0, topY: 4 };
  assert.throws(() => completeColumn({ ...base, baseY: 2 }), /contain/);
  assert.throws(() => completeColumn({ ...base, topY: 2 }), /contain/);
  assert.throws(() => completeColumn({ ...base, radius: undefined }), /finite/);
  assert.throws(() => completeColumn({ ...base, observedTop: 1 }), />=/);
  assert.throws(() => completeColumn({ ...base, topY: undefined }), /finite/);
});

test('mesh assembly offsets indices, retains material groups, and rejects corrupt buffers', () => {
  const facade = createFacadeMesh({ width: 12, height: 6, depth: 1, homography: CAMERA_PLANE_MAP, imageWidth: 1600, imageHeight: 900, segmentsX: 3, segmentsY: 2 });
  const column = completeColumn({ radius: 0.4, observedBottom: 1, observedTop: 3, baseY: 0, topY: 4 }).mesh;
  const merged = mergeMeshes([facade, column]);
  assert.equal(merged.positions.length, facade.positions.length + column.positions.length);
  const offset = facade.positions.length / 3;
  assert.deepEqual(merged.indices.slice(facade.indices.length), column.indices.map(index => index + offset));
  near(closedMeshVolume(merged), closedMeshVolume(facade) + closedMeshVolume(column), 1e-8);
  assert.equal(merged.metadata.booleanUnion, false);
  assert.deepEqual(JSON.parse(JSON.stringify(merged)).positions, merged.positions);
  assert.throws(() => mergeMeshes([{ ...column, normals: [] }]), /buffers/);
  assert.throws(() => mergeMeshes([{ ...column, indices: [999999, 0, 1] }]), /out of range/);
  assert.throws(() => mergeMeshes([{ ...column, groups: [] }]), /every index/);
});
