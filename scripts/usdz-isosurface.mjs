// Fast, Watertight 3D Surface Nets Isosurface Extractor for Procedural Fractal USDZ Sculptures
// Extracts smooth quad meshes with Newton-projected exact surface vertices, analytical gradient normals,
// and orbit-trap iridescent vertex colors for Apple Vision Pro Quick Look / RealityKit.

function hslToRgb(h, s, l) {
  const c = (1 - Math.abs(2 * l - 1)) * s;
  const hp = (((h % 1) + 1) % 1) * 6;
  const x = c * (1 - Math.abs((hp % 2) - 1));
  let r = 0, g = 0, b = 0;
  if (hp < 1) [r, g, b] = [c, x, 0];
  else if (hp < 2) [r, g, b] = [x, c, 0];
  else if (hp < 3) [r, g, b] = [0, c, x];
  else if (hp < 4) [r, g, b] = [0, x, c];
  else if (hp < 5) [r, g, b] = [x, 0, c];
  else [r, g, b] = [c, 0, x];
  const m = l - c * 0.5;
  return [r + m, g + m, b + m];
}

// Power-8 3D Mandelbulb signed distance estimator + orbit-trap color telemetry
export function mandelbulbField(x, y, z, power = 8, maxIter = 7) {
  let zx = x, zy = y, zz = z;
  let dr = 1.0;
  let r = 0.0;
  let trapMin = 1e6;
  let trapPlane = 1e6;

  for (let i = 0; i < maxIter; i++) {
    r = Math.hypot(zx, zy, zz);
    if (r < trapMin) trapMin = r;
    const ap = Math.abs(zy);
    if (ap < trapPlane) trapPlane = ap;
    if (r > 2.0) break;

    const rSafe = Math.max(r, 1e-6);
    const theta = Math.acos(Math.max(-1, Math.min(1, zz / rSafe)));
    const phi = Math.atan2(zy, zx);
    dr = Math.pow(rSafe, power - 1.0) * power * dr + 1.0;

    const zr = Math.pow(rSafe, power);
    const nt = theta * power;
    const np = phi * power;
    const sinNt = Math.sin(nt);
    zx = zr * sinNt * Math.cos(np) + x;
    zy = zr * sinNt * Math.sin(np) + y;
    zz = zr * Math.cos(nt) + z;
  }

  const rFinal = Math.max(r, 1e-6);
  const de = (0.5 * Math.log(rFinal) * rFinal) / Math.max(dr, 1e-6);
  return { de, trapMin, trapPlane, rFinal };
}

// Extract a smooth, watertight, Newton-refined quad mesh of a 3D scalar SDF using Surface Nets
export function extractMandelbulbMesh({
  gridN = 82,
  bound = 1.32,
  isoLevel = 0.012,
  scale = 0.30,
  yOffset = 0.34,
  power = 8,
} = {}) {
  const N = gridN;
  const N1 = N + 1;
  const step = (bound * 2) / N;
  const vals = new Float32Array(N1 * N1 * N1);

  const vIdx = (x, y, z) => (z * N1 + y) * N1 + x;
  for (let z = 0; z <= N; z++) {
    const wz = -bound + z * step;
    for (let y = 0; y <= N; y++) {
      const wy = -bound + y * step;
      for (let x = 0; x <= N; x++) {
        const wx = -bound + x * step;
        // Fast outer sphere cull outside Mandelbulb escape radius
        const rad = Math.hypot(wx, wy, wz);
        if (rad > 1.30) {
          vals[vIdx(x, y, z)] = rad - 1.15;
        } else {
          vals[vIdx(x, y, z)] = mandelbulbField(wx, wy, wz, power, 7).de - isoLevel;
        }
      }
    }
  }

  const cellVert = new Int32Array(N * N * N).fill(-1);
  const cIdx = (x, y, z) => (z * N + y) * N + x;

  const points = [];
  const normals = [];
  const colors = [];
  const uvs = [];
  const faceCounts = [];
  const faceIndices = [];

  const cornerOffsets = [
    [0, 0, 0], [1, 0, 0], [0, 1, 0], [1, 1, 0],
    [0, 0, 1], [1, 0, 1], [0, 1, 1], [1, 1, 1],
  ];
  const cubeEdges = [
    [0, 1], [2, 3], [4, 5], [6, 7],
    [0, 2], [1, 3], [4, 6], [5, 7],
    [0, 4], [1, 5], [2, 6], [3, 7],
  ];

  // 1. Place one Newton-refined vertex per sign-changing voxel cell
  const cv = new Float32Array(8);
  for (let z = 0; z < N; z++) {
    for (let y = 0; y < N; y++) {
      for (let x = 0; x < N; x++) {
        let mask = 0;
        for (let c = 0; c < 8; c++) {
          const [ox, oy, oz] = cornerOffsets[c];
          const val = vals[vIdx(x + ox, y + oy, z + oz)];
          cv[c] = val;
          if (val < 0) mask |= 1 << c;
        }
        if (mask === 0 || mask === 255) continue;

        let sx = 0, sy = 0, sz = 0, crossings = 0;
        for (let e = 0; e < 12; e++) {
          const [a, b] = cubeEdges[e];
          const va = cv[a];
          const vb = cv[b];
          if ((va < 0) === (vb < 0)) continue;
          const t = va / (va - vb);
          const [ax, ay, az] = cornerOffsets[a];
          const [bx, by, bz] = cornerOffsets[b];
          sx += ax + (bx - ax) * t;
          sy += ay + (by - ay) * t;
          sz += az + (bz - az) * t;
          crossings++;
        }
        if (crossings === 0) continue;

        let wx = -bound + (x + sx / crossings) * step;
        let wy = -bound + (y + sy / crossings) * step;
        let wz = -bound + (z + sz / crossings) * step;

        // Analytical gradient normal + 1 Newton projection step onto exact de == isoLevel surface
        const eps = step * 0.25;
        const f0 = mandelbulbField(wx, wy, wz, power, 8);
        const gx = mandelbulbField(wx + eps, wy, wz, power, 8).de - mandelbulbField(wx - eps, wy, wz, power, 8).de;
        const gy = mandelbulbField(wx, wy + eps, wz, power, 8).de - mandelbulbField(wx, wy - eps, wz, power, 8).de;
        const gz = mandelbulbField(wx, wy, wz + eps, power, 8).de - mandelbulbField(wx, wy, wz - eps, power, 8).de;
        const gl = Math.hypot(gx, gy, gz) || 1;
        const nx = gx / gl, ny = gy / gl, nz = gz / gl;

        const err = Math.max(-step * 0.45, Math.min(step * 0.45, f0.de - isoLevel));
        wx -= nx * err;
        wy -= ny * err;
        wz -= nz * err;

        // Rich jewel-toned orbit-trap iridescence (indigo crevices -> sapphire -> turquoise -> gold ridges -> rose tips)
        const rLen = Math.hypot(wx, wy, wz);
        const trap = Math.max(0, Math.min(1, Math.pow(f0.trapMin, 0.42)));
        const radial = Math.max(0, Math.min(1, (rLen - 0.72) / 0.46));
        const gradT = Math.max(0.02, Math.min(0.98, 0.04 + radial * 0.64 + (1.0 - trap) * 0.30));
        const hue = (0.64 - trap * 0.52 + (rLen - 0.75) * 0.28) % 1.0;
        const light = 0.28 + Math.min(0.42, rLen * 0.34) + (1 - Math.min(1, f0.trapPlane * 2.5)) * 0.12;
        const rgb = hslToRgb(hue, 0.82, Math.max(0.22, Math.min(0.76, light)));

        const id = points.length;
        cellVert[cIdx(x, y, z)] = id;
        points.push([wx * scale, wy * scale + yOffset, wz * scale]);
        normals.push([nx, ny, nz]);
        colors.push(rgb);
        uvs.push([gradT, 0.5]);
      }
    }
  }

  // 2. Emit one manifold quad for each interior grid edge with a sign change
  const emitQuad = (a, b, c, d, flip) => {
    if (a < 0 || b < 0 || c < 0 || d < 0) return;
    faceCounts.push(4);
    if (flip) faceIndices.push(a, d, c, b);
    else faceIndices.push(a, b, c, d);
  };

  for (let z = 1; z < N; z++) {
    for (let y = 1; y < N; y++) {
      for (let x = 1; x < N; x++) {
        const v0 = vals[vIdx(x, y, z)] < 0;

        // Edge along +X: (x,y,z) -> (x+1,y,z), shared by 4 cells around (y-1..y, z-1..z)
        if (x < N - 1) {
          const vx = vals[vIdx(x + 1, y, z)] < 0;
          if (v0 !== vx) {
            emitQuad(
              cellVert[cIdx(x, y - 1, z - 1)],
              cellVert[cIdx(x, y, z - 1)],
              cellVert[cIdx(x, y, z)],
              cellVert[cIdx(x, y - 1, z)],
              !v0
            );
          }
        }
        // Edge along +Y: (x,y,z) -> (x,y+1,z)
        if (y < N - 1) {
          const vy = vals[vIdx(x, y + 1, z)] < 0;
          if (v0 !== vy) {
            emitQuad(
              cellVert[cIdx(x - 1, y, z - 1)],
              cellVert[cIdx(x - 1, y, z)],
              cellVert[cIdx(x, y, z)],
              cellVert[cIdx(x, y, z - 1)],
              !v0
            );
          }
        }
        // Edge along +Z: (x,y,z) -> (x,y,z+1)
        if (z < N - 1) {
          const vz = vals[vIdx(x, y, z + 1)] < 0;
          if (v0 !== vz) {
            emitQuad(
              cellVert[cIdx(x - 1, y - 1, z)],
              cellVert[cIdx(x, y - 1, z)],
              cellVert[cIdx(x, y, z)],
              cellVert[cIdx(x - 1, y, z)],
              !v0
            );
          }
        }
      }
    }
  }

  return {
    name: "MandelbulbSurface",
    material: "SculptureMat",
    points,
    normals,
    colors,
    uvs,
    faceCounts,
    faceIndices,
  };
}

// 4D Quaternion Julia Set (q_{n+1} = q_n^2 + c) 3D slice signed distance estimator + orbit traps
export function quaternionJuliaField(
  x,
  y,
  z,
  c = [-0.20, 0.64, 0.22, -0.18],
  sliceW = 0.04,
  maxIter = 10
) {
  let qx = x, qy = y, qz = z, qw = sliceW;
  let dz = 1.0;
  let r2 = 0.0;
  let trapMin = 1e6;
  let trapCross = 1e6;

  for (let i = 0; i < maxIter; i++) {
    r2 = qx * qx + qy * qy + qz * qz + qw * qw;
    const r = Math.sqrt(r2);
    if (r < trapMin) trapMin = r;
    const cr = Math.hypot(qy, qz);
    if (cr < trapCross) trapCross = cr;
    if (r2 > 6.0) break;

    dz = 2.0 * r * dz;
    // Quaternion square: (qx, qy, qz, qw)^2 = (qx^2 - qy^2 - qz^2 - qw^2, 2*qx*qy, 2*qx*qz, 2*qx*qw)
    const nx = qx * qx - qy * qy - qz * qz - qw * qw + c[0];
    const ny = 2.0 * qx * qy + c[1];
    const nz = 2.0 * qx * qz + c[2];
    const nw = 2.0 * qx * qw + c[3];
    qx = nx;
    qy = ny;
    qz = nz;
    qw = nw;
  }

  const rFinal = Math.max(Math.sqrt(r2), 1e-6);
  const de = (0.5 * rFinal * Math.log(rFinal)) / Math.max(dz, 1e-6);
  return { de, trapMin, trapCross, rFinal };
}

// Schoen Gyroid Triply Periodic Minimal Surface carved into a solid spherical reef sculpture
export function gyroidReefField(x, y, z, freq = 5.2, wallHalfThick = 0.16) {
  const smax = (a, b, k = 0.045) => {
    const h = Math.max(k - Math.abs(a - b), 0.0) / k;
    return Math.max(a, b) + h * h * k * 0.25;
  };
  const k = freq;
  const g =
    Math.sin(k * x) * Math.cos(k * y) +
    Math.sin(k * y) * Math.cos(k * z) +
    Math.sin(k * z) * Math.cos(k * x);
  const gyroidShell = (Math.abs(g) - wallHalfThick * freq * 0.22) / k;
  const r = Math.hypot(x, y, z);
  const outerSphere = r - 0.96;
  const innerChamber = 0.24 - r;
  const de = smax(smax(gyroidShell, outerSphere, 0.045), innerChamber, 0.035);
  return { de, gVal: g, r };
}

// Generic watertight Surface Nets extractor for arbitrary smooth 3D SDFs
export function extractSdfSurfaceMesh({
  name = "IsoSurface",
  gridN = 84,
  bound = 1.25,
  scale = 0.30,
  yOffset = 0.44,
  evalSdf,
  colorAndGradFn,
}) {
  const N = gridN;
  const N1 = N + 1;
  const step = (bound * 2) / N;
  const vals = new Float32Array(N1 * N1 * N1);
  const vIdx = (x, y, z) => (z * N1 + y) * N1 + x;

  for (let z = 0; z <= N; z++) {
    const wz = -bound + z * step;
    for (let y = 0; y <= N; y++) {
      const wy = -bound + y * step;
      for (let x = 0; x <= N; x++) {
        const wx = -bound + x * step;
        vals[vIdx(x, y, z)] = evalSdf(wx, wy, wz);
      }
    }
  }

  const cellVert = new Int32Array(N * N * N).fill(-1);
  const cIdx = (x, y, z) => (z * N + y) * N + x;

  const points = [];
  const normals = [];
  const colors = [];
  const uvs = [];
  const faceCounts = [];
  const faceIndices = [];

  const cornerOffsets = [
    [0, 0, 0], [1, 0, 0], [0, 1, 0], [1, 1, 0],
    [0, 0, 1], [1, 0, 1], [0, 1, 1], [1, 1, 1],
  ];
  const cubeEdges = [
    [0, 1], [2, 3], [4, 5], [6, 7],
    [0, 2], [1, 3], [4, 6], [5, 7],
    [0, 4], [1, 5], [2, 6], [3, 7],
  ];

  const cv = new Float32Array(8);
  for (let z = 0; z < N; z++) {
    for (let y = 0; y < N; y++) {
      for (let x = 0; x < N; x++) {
        let mask = 0;
        for (let c = 0; c < 8; c++) {
          const [ox, oy, oz] = cornerOffsets[c];
          const val = vals[vIdx(x + ox, y + oy, z + oz)];
          cv[c] = val;
          if (val < 0) mask |= 1 << c;
        }
        if (mask === 0 || mask === 255) continue;

        let sx = 0, sy = 0, sz = 0, crossings = 0;
        for (let e = 0; e < 12; e++) {
          const [a, b] = cubeEdges[e];
          const va = cv[a];
          const vb = cv[b];
          if ((va < 0) === (vb < 0)) continue;
          const t = va / (va - vb);
          const [ax, ay, az] = cornerOffsets[a];
          const [bx, by, bz] = cornerOffsets[b];
          sx += ax + (bx - ax) * t;
          sy += ay + (by - ay) * t;
          sz += az + (bz - az) * t;
          crossings++;
        }
        if (crossings === 0) continue;

        let wx = -bound + (x + sx / crossings) * step;
        let wy = -bound + (y + sy / crossings) * step;
        let wz = -bound + (z + sz / crossings) * step;

        const eps = step * 0.25;
        const f0 = evalSdf(wx, wy, wz);
        const gx = evalSdf(wx + eps, wy, wz) - evalSdf(wx - eps, wy, wz);
        const gy = evalSdf(wx, wy + eps, wz) - evalSdf(wx, wy - eps, wz);
        const gz = evalSdf(wx, wy, wz + eps) - evalSdf(wx, wy, wz - eps);
        const gl = Math.hypot(gx, gy, gz) || 1;
        const nx = gx / gl, ny = gy / gl, nz = gz / gl;

        const err = Math.max(-step * 0.42, Math.min(step * 0.42, f0));
        wx -= nx * err;
        wy -= ny * err;
        wz -= nz * err;

        const { rgb, gradT } = colorAndGradFn(wx, wy, wz, nx, ny, nz);
        const id = points.length;
        cellVert[cIdx(x, y, z)] = id;
        points.push([wx * scale, wy * scale + yOffset, wz * scale]);
        normals.push([nx, ny, nz]);
        colors.push(rgb);
        uvs.push([Math.max(0.02, Math.min(0.98, gradT)), 0.5]);
      }
    }
  }

  const emitQuad = (a, b, c, d, flip) => {
    if (a < 0 || b < 0 || c < 0 || d < 0) return;
    faceCounts.push(4);
    if (flip) faceIndices.push(a, d, c, b);
    else faceIndices.push(a, b, c, d);
  };

  for (let z = 1; z < N; z++) {
    for (let y = 1; y < N; y++) {
      for (let x = 1; x < N; x++) {
        const v0 = vals[vIdx(x, y, z)] < 0;
        if (x < N - 1) {
          const vx = vals[vIdx(x + 1, y, z)] < 0;
          if (v0 !== vx) {
            emitQuad(
              cellVert[cIdx(x, y - 1, z - 1)],
              cellVert[cIdx(x, y, z - 1)],
              cellVert[cIdx(x, y, z)],
              cellVert[cIdx(x, y - 1, z)],
              !v0
            );
          }
        }
        if (y < N - 1) {
          const vy = vals[vIdx(x, y + 1, z)] < 0;
          if (v0 !== vy) {
            emitQuad(
              cellVert[cIdx(x - 1, y, z - 1)],
              cellVert[cIdx(x - 1, y, z)],
              cellVert[cIdx(x, y, z)],
              cellVert[cIdx(x, y, z - 1)],
              !v0
            );
          }
        }
        if (z < N - 1) {
          const vz = vals[vIdx(x, y, z + 1)] < 0;
          if (v0 !== vz) {
            emitQuad(
              cellVert[cIdx(x - 1, y - 1, z)],
              cellVert[cIdx(x, y - 1, z)],
              cellVert[cIdx(x, y, z)],
              cellVert[cIdx(x - 1, y, z)],
              !v0
            );
          }
        }
      }
    }
  }

  return {
    name,
    material: "SculptureMat",
    points,
    normals,
    colors,
    uvs,
    faceCounts,
    faceIndices,
  };
}

export function extractQuaternionJuliaMesh({
  gridN = 86,
  bound = 1.38,
  isoLevel = 0.013,
  scale = 0.27,
  yOffset = 0.45,
} = {}) {
  return extractSdfSurfaceMesh({
    name: "QuaternionJuliaSurface",
    gridN,
    bound,
    scale,
    yOffset,
    evalSdf: (x, y, z) => {
      const r = Math.hypot(x, y, z);
      if (r > 1.34) return r - 1.15;
      return quaternionJuliaField(x, y, z).de - isoLevel;
    },
    colorAndGradFn: (wx, wy, wz) => {
      const f = quaternionJuliaField(wx, wy, wz);
      const rLen = Math.hypot(wx, wy, wz);
      const trap = Math.max(0, Math.min(1, f.trapMin * 1.1));
      const gradT = 0.10 + (1.0 - trap) * 0.52 + Math.min(0.38, rLen * 0.34);
      const rgb = hslToRgb((0.78 - gradT * 0.65 + 1.0) % 1.0, 0.85, 0.52);
      return { rgb, gradT };
    },
  });
}

export function extractGyroidReefMesh({
  gridN = 84,
  bound = 1.06,
  scale = 0.33,
  yOffset = 0.45,
} = {}) {
  return extractSdfSurfaceMesh({
    name: "GyroidReefSurface",
    gridN,
    bound,
    scale,
    yOffset,
    evalSdf: (x, y, z) => gyroidReefField(x, y, z).de,
    colorAndGradFn: (wx, wy, wz) => {
      const r = Math.hypot(wx, wy, wz);
      const wave = 0.5 + 0.5 * Math.sin(wx * 5.4 + wy * 3.2 - wz * 4.1);
      const gradT = Math.max(0.02, Math.min(0.98, r * 0.72 + wave * 0.28));
      const rgb = hslToRgb((0.48 - gradT * 0.42 + 1.0) % 1.0, 0.86, 0.54);
      return { rgb, gradT };
    },
  });
}

// 3D Pseudo-Kleinian / Apollonian Box-Sphere Inversion Fractal Cathedral Dome SDF
export function kleinianCathedralField(x, y, z, maxIter = 7) {
  let px = x * 1.15;
  let py = y * 1.15;
  let pz = z * 1.15;
  let scale = 1.15;
  let trapMin = 1e6;

  for (let i = 0; i < maxIter; i++) {
    // Box-fold [-1, 1]^3
    px = 2.0 * Math.max(-1.0, Math.min(1.0, px)) - px;
    py = 2.0 * Math.max(-1.0, Math.min(1.0, py)) - py;
    pz = 2.0 * Math.max(-1.0, Math.min(1.0, pz)) - pz;
    const r2 = px * px + py * py + pz * pz;
    if (r2 < trapMin) trapMin = r2;
    const k = Math.max(1.34 / Math.max(r2, 0.16), 1.0);
    px *= k;
    py *= k;
    pz *= k;
    scale *= k;
  }

  // Kleinian rib-vault colonnade distance estimator
  const kleinianDe = (Math.hypot(px, pz) - 0.56) / scale - 0.011;

  // Carve into a spherical cathedral sanctuary with 4 grand arched viewing portals & central nave chamber
  const r = Math.hypot(x, y, z);
  const outerDome = r - 0.96;
  const innerSanctum = 0.26 - r;
  const portalCross = Math.min(Math.hypot(x, y * 0.82), Math.hypot(z, y * 0.82));
  const grandPortals = 0.22 - portalCross;

  const smax = (a, b, k = 0.03) => {
    const h = Math.max(k - Math.abs(a - b), 0.0) / k;
    return Math.max(a, b) + h * h * k * 0.25;
  };
  const de = smax(smax(smax(kleinianDe, outerDome, 0.032), innerSanctum, 0.025), grandPortals, 0.025);
  return { de, trap: Math.sqrt(trapMin), r };
}

export function extractKleinianCathedralMesh({
  gridN = 240,
  bound = 1.04,
  scale = 0.36,
  yOffset = 0.0,
} = {}) {
  return extractSdfSurfaceMesh({
    name: "KleinianCathedralSurface",
    gridN,
    bound,
    scale,
    yOffset,
    evalSdf: (x, y, z) => {
      const r = Math.hypot(x, y, z);
      if (r > 1.03) return r - 0.96;
      return kleinianCathedralField(x, y, z).de;
    },
    colorAndGradFn: (wx, wy, wz) => {
      const f = kleinianCathedralField(wx, wy, wz);
      const rNorm = Math.min(1, f.r / 0.98);
      const trapNorm = Math.max(0, Math.min(1, Math.pow(f.trap, 0.45)));
      const gradT = Math.max(0.02, Math.min(0.98, 0.08 + trapNorm * 0.54 + rNorm * 0.36));
      const rgb = hslToRgb((0.66 - gradT * 0.55 + 1.0) % 1.0, 0.86, 0.54);
      return { rgb, gradT };
    },
  });
}

// High-frequency Dual-Channel Schoen Gyroid + Secondary Harmonic Minimal-Surface Hyper-Labyrinth
export function dualGyroidLabyrinthField(x, y, z, freq = 8.4) {
  const smax = (a, b, k = 0.032) => {
    const h = Math.max(k - Math.abs(a - b), 0.0) / k;
    return Math.max(a, b) + h * h * k * 0.25;
  };
  const k = freq;
  const g =
    Math.sin(k * x) * Math.cos(k * y) +
    Math.sin(k * y) * Math.cos(k * z) +
    Math.sin(k * z) * Math.cos(k * x);
  // Dual interpenetrating thin Gyroid shells at g = +0.55 and g = -0.55 -> ultra-dense double labyrinth!
  const dualShells = (Math.abs(Math.abs(g) - 0.52) - 0.16) / k;
  const r = Math.hypot(x, y, z);
  const outerSphere = r - 0.96;
  const innerChamber = 0.26 - r;
  // Carve 3 orthogonal viewing windows so the deep interior double-labyrinth is visible
  const windowCross = Math.min(Math.hypot(x, y), Math.min(Math.hypot(y, z), Math.hypot(z, x)));
  const viewingWindows = 0.18 - windowCross;
  const de = smax(smax(smax(dualShells, outerSphere, 0.032), innerChamber, 0.028), viewingWindows, 0.024);
  return { de, g, r };
}

export function extractDualGyroidLabyrinthMesh({
  gridN = 208,
  bound = 1.02,
  scale = 0.36,
  yOffset = 0.0,
} = {}) {
  return extractSdfSurfaceMesh({
    name: "DualGyroidLabyrinthSurface",
    gridN,
    bound,
    scale,
    yOffset,
    evalSdf: (x, y, z) => {
      const r = Math.hypot(x, y, z);
      if (r > 1.01) return r - 0.96;
      return dualGyroidLabyrinthField(x, y, z).de;
    },
    colorAndGradFn: (wx, wy, wz) => {
      const f = dualGyroidLabyrinthField(wx, wy, wz);
      // Differentiate the +0.52 and -0.52 complementary minimal-surface networks across the jewel palette!
      const channelShift = f.g >= 0 ? 0.0 : 0.42;
      const rNorm = Math.min(1, f.r / 0.96);
      const gradT = Math.max(0.02, Math.min(0.98, 0.06 + channelShift + rNorm * 0.50));
      const rgb = hslToRgb((0.58 - gradT * 0.48 + 1.0) % 1.0, 0.88, 0.54);
      return { rgb, gradT };
    },
  });
}
