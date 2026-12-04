/**
 * Original, dependency-free geometry for the photo-to-solid facade laboratory.
 *
 * Matrices are flat row-major 3x3 arrays. Homography correspondences are
 * {source:{x,y}, target:{x,y}}: source is a facade plane, target is image pixels.
 * A homography describes ONE PLANE. It does not recover a 3D camera or depth.
 *
 * Mesh interface (plain arrays, also suitable for JSON and WebGL upload):
 *   positions: xyz triples; normals: xyz triples; uvs: uv pairs;
 *   indices: counter-clockwise triangle indices, viewed from outside;
 *   groups: [{start,count,material}] in INDEX units, covering all triangles.
 * Material 0 is the source photograph, 1 neutral/observed support, 2 inferred.
 * UV (0,0) is the TOP LEFT of the photograph, as in glTF. Do not flip upload Y.
 * "Observed" column intervals refer to supplied section evidence, not evidence
 * for every surface point on the assumed circular circumference.
 */

const POINT_LIMIT = 1e12;
const MATRIX_LIMIT = 1e15;
const LENGTH_LIMIT = 1e6;
const MIN_LENGTH = 1e-6;
const MAX_PAIRS = 4096;

function finite(value, name, limit = POINT_LIMIT) {
  if (typeof value !== 'number' || !Number.isFinite(value) || Math.abs(value) > limit) {
    throw new RangeError(`${name} must be a finite number with magnitude <= ${limit}.`);
  }
  return value;
}

function point(value, name) {
  if (!value || typeof value !== 'object') throw new TypeError(`${name} must be {x,y}.`);
  return { x: finite(value.x, `${name}.x`), y: finite(value.y, `${name}.y`) };
}

function matrix3(value) {
  if (!value || value.length !== 9) throw new TypeError('A homography must contain 9 row-major numbers.');
  return Array.from(value, (n, i) => finite(n, `matrix[${i}]`, MATRIX_LIMIT));
}

function multiply3(a, b) {
  const result = new Array(9).fill(0);
  for (let row = 0; row < 3; row++) {
    for (let col = 0; col < 3; col++) {
      for (let k = 0; k < 3; k++) result[row * 3 + col] += a[row * 3 + k] * b[k * 3 + col];
    }
  }
  return result;
}

/** Invert a nonsingular row-major 3x3; reject singular/cancellation-dominated inputs. */
export function inverse3(value) {
  const [a, b, c, d, e, f, g, h, i] = matrix3(value);
  const terms = [a * e * i, b * f * g, c * d * h, -c * e * g, -b * d * i, -a * f * h];
  const determinant = terms.reduce((sum, term) => sum + term, 0);
  const determinantScale = terms.reduce((sum, term) => sum + Math.abs(term), 0);
  if (!determinantScale || Math.abs(determinant) <= 1e-12 * determinantScale) {
    throw new RangeError('Singular or numerically unstable homography.');
  }
  return [e * i - f * h, c * h - b * i, b * f - c * e,
    f * g - d * i, a * i - c * g, c * d - a * f,
    d * h - e * g, b * g - a * h, a * e - b * d]
    .map((n, index) => finite(n / determinant, `inverse[${index}]`, MATRIX_LIMIT));
}

/** Project a plane coordinate. Points on/too close to the projective horizon fail. */
export function projectPoint(value, coordinate) {
  const h = matrix3(value);
  const { x, y } = point(coordinate, 'point');
  const denominatorTerms = [h[6] * x, h[7] * y, h[8]];
  const w = denominatorTerms.reduce((sum, term) => sum + term, 0);
  const denominatorScale = denominatorTerms.reduce((sum, term) => sum + Math.abs(term), 0);
  if (!denominatorScale || Math.abs(w) <= 1e-12 * denominatorScale) {
    throw new RangeError('Point lies on or too close to the homography horizon.');
  }
  return {
    x: finite((h[0] * x + h[1] * y + h[2]) / w, 'projected x'),
    y: finite((h[3] * x + h[4] * y + h[5]) / w, 'projected y'),
  };
}

function readPairs(pairs, minCount = 1) {
  if (!Array.isArray(pairs) || pairs.length < minCount || pairs.length > MAX_PAIRS) {
    throw new RangeError(`Expected ${minCount} to ${MAX_PAIRS} correspondence pairs.`);
  }
  return pairs.map((pair, i) => ({
    source: point(pair?.source, `pairs[${i}].source`),
    target: point(pair?.target, `pairs[${i}].target`),
  }));
}

// Center and scale each point set before constructing the homogeneous system.
// The covariance check catches a whole point set collapsing towards one line;
// the later rank check also catches four-point configurations with 3 collinear.
function normalizePoints(points, label) {
  const cx = points.reduce((sum, p) => sum + p.x / points.length, 0);
  const cy = points.reduce((sum, p) => sum + p.y / points.length, 0);
  const meanDistance = points.reduce((sum, p) => sum + Math.hypot(p.x - cx, p.y - cy) / points.length, 0);
  if (meanDistance <= 1e-12) throw new RangeError(`${label} points coincide or have insufficient spread.`);
  const scale = Math.SQRT2 / meanDistance;
  const normalized = points.map(p => ({ x: (p.x - cx) * scale, y: (p.y - cy) * scale }));
  let xx = 0, xy = 0, yy = 0;
  for (const p of normalized) { xx += p.x * p.x; xy += p.x * p.y; yy += p.y * p.y; }
  const trace = xx + yy;
  if (xx * yy - xy * xy <= 1e-10 * trace * trace) {
    throw new RangeError(`${label} points are collinear or nearly collinear.`);
  }
  return {
    points: normalized,
    transform: [scale, 0, -scale * cx, 0, scale, -scale * cy, 0, 0, 1],
    inverse: [1 / scale, 0, cx, 0, 1 / scale, cy, 0, 0, 1],
  };
}

// Symmetric Jacobi eigensolver. This operates on a normalized 9x9 A^T A and
// finds its least eigenvector without fixing h33 (which may legitimately be 0).
function symmetricEigen(matrix, size) {
  const a = matrix.map(row => row.slice());
  const vectors = Array.from({ length: size }, (_, i) => Array.from({ length: size }, (_, j) => +(i === j)));
  let converged = false;
  for (let sweep = 0; sweep < 120; sweep++) {
    let maxOff = 0, diagonalScale = 0;
    for (let p = 0; p < size; p++) {
      diagonalScale = Math.max(diagonalScale, Math.abs(a[p][p]));
      for (let q = p + 1; q < size; q++) maxOff = Math.max(maxOff, Math.abs(a[p][q]));
    }
    if (maxOff <= 1e-14 * Math.max(diagonalScale, Number.MIN_VALUE)) { converged = true; break; }
    for (let p = 0; p < size - 1; p++) {
      for (let q = p + 1; q < size; q++) {
        const off = a[p][q];
        if (Math.abs(off) <= 1e-16 * diagonalScale) continue;
        const tau = (a[q][q] - a[p][p]) / (2 * off);
        const t = tau >= 0 ? 1 / (tau + Math.hypot(1, tau)) : -1 / (-tau + Math.hypot(1, tau));
        const cosine = 1 / Math.hypot(1, t), sine = t * cosine;
        const app = a[p][p], aqq = a[q][q];
        a[p][p] = app - t * off;
        a[q][q] = aqq + t * off;
        a[p][q] = a[q][p] = 0;
        for (let k = 0; k < size; k++) {
          if (k !== p && k !== q) {
            const akp = a[k][p], akq = a[k][q];
            a[k][p] = a[p][k] = cosine * akp - sine * akq;
            a[k][q] = a[q][k] = sine * akp + cosine * akq;
          }
          const vkp = vectors[k][p], vkq = vectors[k][q];
          vectors[k][p] = cosine * vkp - sine * vkq;
          vectors[k][q] = sine * vkp + cosine * vkq;
        }
      }
    }
  }
  if (!converged) throw new RangeError('Homography fit did not converge. Check the point layout.');
  return Array.from({ length: size }, (_, index) => ({
    value: a[index][index], vector: vectors.map(row => row[index]),
  })).sort((a, b) => a.value - b.value);
}

/** Euclidean target-space residuals. Usually target coordinates are image pixels. */
export function evaluateHomography(matrix, pairs) {
  const h = matrix3(matrix);
  const checked = readPairs(pairs);
  const residuals = checked.map(({ source, target }) => {
    const predicted = projectPoint(h, source);
    const dx = predicted.x - target.x, dy = predicted.y - target.y;
    return { source, target, predicted, dx, dy, error: Math.hypot(dx, dy) };
  });
  return {
    count: residuals.length,
    rms: Math.sqrt(residuals.reduce((sum, r) => sum + r.error * r.error / residuals.length, 0)),
    mean: residuals.reduce((sum, r) => sum + r.error / residuals.length, 0),
    max: Math.max(...residuals.map(r => r.error)),
    residuals,
  };
}

/**
 * Fit >=4 pairs using normalized homogeneous least squares (DLT).
 * validationPairs are excluded from fitting and must use new source locations.
 * No outlier rejection is hidden here; inspect fit and held-out residuals.
 */
export function fitHomography(pairs, { validationPairs = [] } = {}) {
  const checked = readPairs(pairs, 4);
  if (!Array.isArray(validationPairs)) throw new TypeError('validationPairs must be an array.');
  const validation = validationPairs.length ? readPairs(validationPairs) : [];
  const source = normalizePoints(checked.map(pair => pair.source), 'Source');
  const target = normalizePoints(checked.map(pair => pair.target), 'Target');
  for (const v of validation) {
    // Compare normalized coordinates so independence does not depend on units.
    const vNormalized = projectPoint(source.transform, v.source);
    if (source.points.some(p => Math.hypot(p.x - vNormalized.x, p.y - vNormalized.y) < 1e-9)) {
      throw new RangeError('Validation pairs must be independent: a source location was already used for fitting.');
    }
  }
  const ata = Array.from({ length: 9 }, () => new Array(9).fill(0));
  for (let index = 0; index < checked.length; index++) {
    const { x, y } = source.points[index];
    const { x: u, y: v } = target.points[index];
    const rows = [[-x, -y, -1, 0, 0, 0, u * x, u * y, u], [0, 0, 0, -x, -y, -1, v * x, v * y, v]];
    for (const row of rows) {
      for (let j = 0; j < 9; j++) {
        for (let k = j; k < 9; k++) ata[j][k] += row[j] * row[k] / checked.length;
      }
    }
  }
  for (let j = 0; j < 9; j++) for (let k = 0; k < j; k++) ata[j][k] = ata[k][j];
  const eigensystem = symmetricEigen(ata, 9);
  const largest = eigensystem[8].value;
  const rankRatio = eigensystem[1].value / largest;
  if (!Number.isFinite(rankRatio) || rankRatio <= 1e-10) {
    throw new RangeError('Degenerate correspondence layout: homography is not uniquely constrained.');
  }
  let matrix = multiply3(target.inverse, multiply3(eigensystem[0].vector, source.transform));
  const norm = Math.hypot(...matrix);
  const divisor = Math.abs(matrix[8]) > 1e-10 * norm ? matrix[8] : norm;
  matrix = matrix.map(n => n / divisor);
  const inverse = inverse3(matrix);
  return {
    matrix,
    inverse,
    fit: evaluateHomography(matrix, checked),
    validation: validation.length ? { ...evaluateHomography(matrix, validation), independent: true } : null,
    conditioning: { rankRatio, normalized: true },
    method: 'Original normalized homogeneous least-squares DLT with Jacobi eigensolution',
    limitations: 'One planar mapping only; no calibrated 3D camera, physical scale, hidden structure, or depth is recovered.',
  };
}

function positiveLength(value, name) {
  finite(value, name, LENGTH_LIMIT);
  if (value < MIN_LENGTH) throw new RangeError(`${name} must be >= ${MIN_LENGTH}.`);
  return value;
}

function integer(value, name, min, max) {
  if (!Number.isInteger(value) || value < min || value > max) throw new RangeError(`${name} must be an integer from ${min} to ${max}.`);
  return value;
}

function freshMesh() {
  return { positions: [], normals: [], uvs: [], indices: [], groups: [], materialIds: [] };
}

function addGroup(mesh, start, count, material) {
  if (!count) return;
  const prior = mesh.groups.at(-1);
  if (prior && prior.material === material && prior.start + prior.count === start) prior.count += count;
  else mesh.groups.push({ start, count, material });
  for (let i = 0; i < count / 3; i++) mesh.materialIds.push(material);
}

function withAliases(mesh) {
  // Nonenumerable aliases avoid doubling vertex data in JSON exports.
  Object.defineProperties(mesh, {
    vertices: { get: () => mesh.positions }, uv: { get: () => mesh.uvs },
  });
  return mesh;
}

function gridFace(mesh, origin, axisU, axisV, normal, nx, ny, material, uvAt) {
  const offset = mesh.positions.length / 3, firstIndex = mesh.indices.length;
  for (let j = 0; j <= ny; j++) {
    for (let i = 0; i <= nx; i++) {
      const u = i / nx, v = j / ny;
      const xyz = origin.map((n, k) => n + axisU[k] * u + axisV[k] * v);
      mesh.positions.push(...xyz);
      mesh.normals.push(...normal);
      mesh.uvs.push(...uvAt(xyz, u, v));
    }
  }
  for (let j = 0; j < ny; j++) {
    for (let i = 0; i < nx; i++) {
      const a = offset + j * (nx + 1) + i, b = a + 1, c = a + nx + 1, d = c + 1;
      mesh.indices.push(a, b, d, a, d, c);
    }
  }
  addGroup(mesh, firstIndex, mesh.indices.length - firstIndex, material);
}

/**
 * Closed facade prism. Plane x=0..width, y=0..height (UP), z=0; back z=-depth.
 * Front UVs are exact at grid vertices; piecewise-linear UV interpolation is an
 * approximation inside each triangle. Subdivision reduces projective distortion.
 * All six faces share matching boundary subdivisions after welding by position.
 * Source-image bounds are enforced at every front vertex. Explicitly set
 * allowOutsideImage=true only when an extrapolating texture mapping is intended.
 */
export function createFacadeMesh({ width, height, depth, homography, imageWidth, imageHeight, segmentsX = 24, segmentsY = 24, allowOutsideImage = false }) {
  positiveLength(width, 'width'); positiveLength(height, 'height'); positiveLength(depth, 'depth');
  positiveLength(imageWidth, 'imageWidth'); positiveLength(imageHeight, 'imageHeight');
  integer(segmentsX, 'segmentsX', 1, 256); integer(segmentsY, 'segmentsY', 1, 256);
  const h = matrix3(homography?.matrix ?? homography);
  inverse3(h);
  const corners = [{ x: 0, y: 0 }, { x: width, y: 0 }, { x: width, y: height }, { x: 0, y: height }];
  const denominators = corners.map(p => h[6] * p.x + h[7] * p.y + h[8]);
  if (denominators.some(w => w === 0 || Math.sign(w) !== Math.sign(denominators[0]))) {
    throw new RangeError('The projective horizon crosses the facade. Choose a valid quadrilateral.');
  }
  for (const corner of corners) projectPoint(h, corner);
  const mesh = freshMesh();
  const plainUV = (_xyz, u, v) => [u, v];
  const photoUV = ([x, y]) => {
    const image = projectPoint(h, { x, y });
    const uv = [finite(image.x / imageWidth, 'u', LENGTH_LIMIT), finite(image.y / imageHeight, 'v', LENGTH_LIMIT)];
    if (!allowOutsideImage && uv.some(n => n < -1e-8 || n > 1 + 1e-8)) {
      throw new RangeError('Facade texture mapping falls outside the source image. Keep all facade corners inside the photograph.');
    }
    return allowOutsideImage ? uv : uv.map(n => Math.min(1, Math.max(0, n)));
  };
  gridFace(mesh, [0, 0, 0], [width, 0, 0], [0, height, 0], [0, 0, 1], segmentsX, segmentsY, 0, photoUV);
  gridFace(mesh, [width, 0, -depth], [-width, 0, 0], [0, height, 0], [0, 0, -1], segmentsX, segmentsY, 1, plainUV);
  gridFace(mesh, [0, 0, -depth], [0, 0, depth], [0, height, 0], [-1, 0, 0], 1, segmentsY, 1, plainUV);
  gridFace(mesh, [width, 0, 0], [0, 0, -depth], [0, height, 0], [1, 0, 0], 1, segmentsY, 1, plainUV);
  gridFace(mesh, [0, 0, -depth], [width, 0, 0], [0, 0, depth], [0, -1, 0], segmentsX, 1, 1, plainUV);
  gridFace(mesh, [0, height, 0], [width, 0, 0], [0, 0, -depth], [0, 1, 0], segmentsX, 1, 1, plainUV);
  mesh.metadata = {
    kind: 'facade-prism', width, height, depth,
    plane: 'x=0..width, y=0..height up, z=0; back z=-depth',
    uvOrigin: 'image-top-left', photoMaterial: 0, neutralMaterial: 1,
    segmentsX, segmentsY, allowOutsideImage, mapping: 'subdivided projective UV approximation',
    provenance: { front: 'photo-constrained plane', depth: 'user-supplied extrusion', sides: 'inferred neutral closure' },
    limitations: 'Depth and hidden surfaces are supplied modeling assumptions. A planar homography is not a solved 3D camera.',
  };
  return withAliases(mesh);
}

/**
 * Continue an explicitly supplied circular shaft to supplied base/top planes.
 * Either use radius/observedBottom/observedTop or
 * observedSection:{radius,bottomY,topY,centerX?,centerZ?}.
 * Both baseY and topY constraints are required; neither is guessed.
 */
export function completeColumn(options) {
  if (!options || typeof options !== 'object') throw new TypeError('Column section and base/top constraints are required.');
  const section = options.observedSection ?? {};
  const radius = positiveLength(options.radius ?? section.radius, 'observed radius');
  const observedBottom = finite(options.observedBottom ?? section.bottomY, 'observedBottom', LENGTH_LIMIT);
  const observedTop = finite(options.observedTop ?? section.topY, 'observedTop', LENGTH_LIMIT);
  const baseY = finite(options.baseY, 'baseY', LENGTH_LIMIT), topY = finite(options.topY, 'topY', LENGTH_LIMIT);
  const centerX = finite(options.centerX ?? section.centerX ?? 0, 'centerX', LENGTH_LIMIT);
  const centerZ = finite(options.centerZ ?? section.centerZ ?? 0, 'centerZ', LENGTH_LIMIT);
  const radialSegments = integer(options.segments ?? 32, 'segments', 8, 256);
  positiveLength(observedTop - observedBottom, 'observed section height');
  positiveLength(topY - baseY, 'column height');
  if (baseY > observedBottom || topY < observedTop) {
    throw new RangeError('Base/top constraints must contain the entire observed section.');
  }
  const segments = [];
  if (baseY < observedBottom) segments.push({ from: baseY, to: observedBottom, status: 'inferred', material: 2, evidence: ['observed circular shaft radius and axis', 'supplied base plane'], rule: 'constant-radius extension' });
  segments.push({ from: observedBottom, to: observedTop, status: 'observed', material: 1, evidence: ['supplied observed shaft interval', 'supplied circular section radius and axis'], rule: 'circular-section assumption over observed support interval' });
  if (observedTop < topY) segments.push({ from: observedTop, to: topY, status: 'inferred', material: 2, evidence: ['observed circular shaft radius and axis', 'supplied top plane'], rule: 'constant-radius extension' });
  const mesh = freshMesh();
  const totalHeight = topY - baseY;
  for (const segment of segments) {
    const offset = mesh.positions.length / 3, firstIndex = mesh.indices.length;
    for (const y of [segment.from, segment.to]) {
      for (let i = 0; i <= radialSegments; i++) {
        const angle = i === radialSegments ? 0 : i * 2 * Math.PI / radialSegments;
        const nx = Math.cos(angle), nz = Math.sin(angle);
        mesh.positions.push(centerX + radius * nx, y, centerZ + radius * nz);
        mesh.normals.push(nx, 0, nz);
        mesh.uvs.push(i / radialSegments, (topY - y) / totalHeight);
      }
    }
    const stride = radialSegments + 1;
    for (let i = 0; i < radialSegments; i++) {
      const a = offset + i, b = a + 1, c = a + stride, d = c + 1;
      // y then theta gives an outward radial normal.
      mesh.indices.push(a, c, d, a, d, b);
    }
    addGroup(mesh, firstIndex, mesh.indices.length - firstIndex, segment.material);
  }
  for (const [y, normalY, segment] of [[baseY, -1, segments[0]], [topY, 1, segments.at(-1)]]) {
    const center = mesh.positions.length / 3, firstIndex = mesh.indices.length;
    mesh.positions.push(centerX, y, centerZ); mesh.normals.push(0, normalY, 0); mesh.uvs.push(0.5, 0.5);
    for (let i = 0; i < radialSegments; i++) {
      const angle = i * 2 * Math.PI / radialSegments, x = Math.cos(angle), z = Math.sin(angle);
      mesh.positions.push(centerX + radius * x, y, centerZ + radius * z);
      mesh.normals.push(0, normalY, 0); mesh.uvs.push(0.5 + x * 0.5, 0.5 + z * 0.5);
    }
    for (let i = 0; i < radialSegments; i++) {
      const a = center + 1 + i, b = center + 1 + (i + 1) % radialSegments;
      if (normalY > 0) mesh.indices.push(center, b, a);
      else mesh.indices.push(center, a, b);
    }
    addGroup(mesh, firstIndex, mesh.indices.length - firstIndex, segment.material);
  }
  const metadata = {
    kind: 'constrained-column-completion', radius, centerX, centerZ, baseY, topY, observedBottom, observedTop,
    rule: 'Continue the observed circular section at constant radius on a shared vertical axis, stopping at explicit base and top planes.',
    assumptions: ['circular section', 'vertical axis', 'constant radius', 'unseen circumference follows the same section'],
    observedMeaning: 'Observed labels identify the supplied axial support interval; the full circumference is a modeling assumption.',
    constraints: { base: { y: baseY, source: 'user-supplied' }, top: { y: topY, source: 'user-supplied' }, radius: { value: radius, source: 'observed-section input' } },
    inferredLength: observedBottom - baseY + topY - observedTop,
    observedLength: observedTop - observedBottom,
    limitation: 'No capital, base ornament, taper, or hidden structural detail is recovered from the photograph.',
  };
  mesh.metadata = metadata;
  return { mesh: withAliases(mesh), segments, metadata };
}

/** Concatenate mesh buffers and preserve materials; does not boolean-union solids. */
export function mergeMeshes(meshes) {
  if (!Array.isArray(meshes) || !meshes.length) throw new TypeError('At least one mesh is required.');
  const merged = freshMesh();
  for (const mesh of meshes) {
    const { positions, normals, uvs, indices, groups } = mesh;
    if (!positions || positions.length % 3 || !normals || normals.length !== positions.length || !uvs || uvs.length !== positions.length / 3 * 2 || !indices || indices.length % 3 || !Array.isArray(groups)) {
      throw new TypeError('Invalid mesh buffers.');
    }
    const offset = merged.positions.length / 3, indexOffset = merged.indices.length;
    for (const [label, values] of [['positions', positions], ['normals', normals], ['uvs', uvs]]) {
      for (const n of values) finite(n, label);
    }
    for (const i of indices) {
      if (!Number.isInteger(i) || i < 0 || i >= positions.length / 3) throw new RangeError('Mesh index is out of range.');
    }
    let cursor = 0;
    for (const group of groups) {
      if (group.start !== cursor || !Number.isInteger(group.count) || group.count <= 0 || group.count % 3 || ![0, 1, 2].includes(group.material)) {
        throw new RangeError('Mesh groups must cover contiguous triangles with a supported material.');
      }
      cursor += group.count;
    }
    if (cursor !== indices.length) throw new RangeError('Mesh groups must cover every index.');
    for (const n of positions) merged.positions.push(n);
    for (const n of normals) merged.normals.push(n);
    for (const n of uvs) merged.uvs.push(n);
    for (const i of indices) merged.indices.push(i + offset);
    for (const group of groups) addGroup(merged, group.start + indexOffset, group.count, group.material);
  }
  merged.metadata = { kind: 'mesh-assembly', components: meshes.map(mesh => mesh.metadata ?? {}), booleanUnion: false };
  return withAliases(merged);
}
