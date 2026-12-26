use std::f32::consts::PI;

#[derive(Debug, Clone)]
pub struct MeshAsset {
    pub vertex_data: Vec<f32>, // 8 floats (32 bytes) per vertex: [pos.xyz, mat_id, normal.xyz, roughness]
    pub index_data: Vec<u32>,
    pub tri_data: Vec<f32>, // 16 floats (64 bytes) per MeshTri with Area CDF in [15]
    pub index_count: u32,
}

/// Exact port of `buildProceduralTorusKnot(3, 5, 160, 26, meshScale)` from `runtime/mesh-loader.mjs`.
pub fn build_procedural_torus_knot(
    p: u32,
    q: u32,
    tubular_segments: u32,
    radial_segments: u32,
    target_radius: f32,
) -> MeshAsset {
    let mut positions = Vec::new();
    let mut normals = Vec::new();
    let mut indices = Vec::new();
    let mut mat_ids = Vec::new();
    let mut roughnesses = Vec::new();

    let radius = 85.0_f32;
    let tube = 26.0_f32;
    let pf = p as f32;
    let qf = q as f32;

    let eval_knot = |u: f32| -> [f32; 3] {
        let (su, cu) = u.sin_cos();
        let qu_over_p = (qf / pf) * u;
        let cs = qu_over_p.cos();
        let x = radius * (2.0 + cs) * 0.5 * cu;
        let y = radius * (2.0 + cs) * 0.5 * su;
        let z = radius * qu_over_p.sin() * 0.55;
        [x, y, z]
    };

    for i in 0..=tubular_segments {
        let u = (i as f32 / tubular_segments as f32) * pf * PI * 2.0;
        let p0 = eval_knot(u);
        let p1 = eval_knot(u + 0.005);
        let t_vec = v_norm(v_sub(p1, p0));

        let n0 = v_add(p0, p1);
        let b_vec = v_norm(v_cross(t_vec, n0));
        let n_vec = v_cross(b_vec, t_vec);

        for j in 0..=radial_segments {
            let v = (j as f32 / radial_segments as f32) * PI * 2.0;
            let flute = 1.0 + 0.14 * (v * 5.0 + u * 2.0).cos();
            let (sv, cv) = v.sin_cos();
            let cx = n_vec[0] * cv + b_vec[0] * sv;
            let cy = n_vec[1] * cv + b_vec[1] * sv;
            let cz = n_vec[2] * cv + b_vec[2] * sv;
            positions.extend_from_slice(&[
                p0[0] + cx * tube * flute,
                p0[1] + cy * tube * flute,
                p0[2] + cz * tube * flute,
            ]);
            normals.extend_from_slice(&[cx, cy, cz]);
            mat_ids.push((i % 3) as f32);
            roughnesses.push(0.12);
        }
    }

    let ring = radial_segments + 1;
    for i in 0..tubular_segments {
        for j in 0..radial_segments {
            let a = i * ring + j;
            let b = (i + 1) * ring + j;
            let c = (i + 1) * ring + (j + 1);
            let d = i * ring + (j + 1);
            indices.extend_from_slice(&[a, b, d, b, c, d]);
        }
    }

    finalize_mesh_asset(&positions, &normals, &indices, &mat_ids, &roughnesses, target_radius)
}

fn finalize_mesh_asset(
    positions: &[f32],
    normals: &[f32],
    indices: &[u32],
    mat_ids: &[f32],
    roughnesses: &[f32],
    target_radius: f32,
) -> MeshAsset {
    let vert_count = positions.len() / 3;
    let mut min_v = [f32::INFINITY; 3];
    let mut max_v = [f32::NEG_INFINITY; 3];

    for i in 0..vert_count {
        for k in 0..3 {
            let val = positions[i * 3 + k];
            if val < min_v[k] {
                min_v[k] = val;
            }
            if val > max_v[k] {
                max_v[k] = val;
            }
        }
    }

    let center = [
        (min_v[0] + max_v[0]) * 0.5,
        (min_v[1] + max_v[1]) * 0.5,
        (min_v[2] + max_v[2]) * 0.5,
    ];
    let extent = (max_v[0] - min_v[0])
        .max(max_v[1] - min_v[1])
        .max(max_v[2] - min_v[2])
        .max(1e-5);
    let scale = (target_radius * 2.0) / extent;

    let mut norm_pos = vec![0.0_f32; vert_count * 3];
    for i in 0..vert_count {
        for k in 0..3 {
            norm_pos[i * 3 + k] = (positions[i * 3 + k] - center[k]) * scale;
        }
    }

    let mut vertex_data = vec![0.0_f32; vert_count * 8];
    for i in 0..vert_count {
        let o = i * 8;
        vertex_data[o] = norm_pos[i * 3];
        vertex_data[o + 1] = norm_pos[i * 3 + 1];
        vertex_data[o + 2] = norm_pos[i * 3 + 2];
        vertex_data[o + 3] = mat_ids.get(i).copied().unwrap_or(0.0);
        vertex_data[o + 4] = normals[i * 3];
        vertex_data[o + 5] = normals[i * 3 + 1];
        vertex_data[o + 6] = normals[i * 3 + 2];
        vertex_data[o + 7] = roughnesses.get(i).copied().unwrap_or(0.15);
    }

    let total_tris = indices.len() / 3;
    let max_cdf_tris = 32768usize;
    let stride = if total_tris > max_cdf_tris {
        total_tris.div_ceil(max_cdf_tris)
    } else {
        1
    };
    let sampled_tris = (total_tris / stride).max(1);
    let mut tri_data = vec![0.0_f32; sampled_tris * 16];
    let mut total_area = 0.0_f32;

    for s in 0..sampled_tris {
        let t = (s * stride).min(total_tris - 1);
        let i0 = indices[t * 3] as usize;
        let i1 = indices[t * 3 + 1] as usize;
        let i2 = indices[t * 3 + 2] as usize;
        let a = [norm_pos[i0 * 3], norm_pos[i0 * 3 + 1], norm_pos[i0 * 3 + 2]];
        let b = [norm_pos[i1 * 3], norm_pos[i1 * 3 + 1], norm_pos[i1 * 3 + 2]];
        let c = [norm_pos[i2 * 3], norm_pos[i2 * 3 + 1], norm_pos[i2 * 3 + 2]];

        let e1 = v_sub(b, a);
        let e2 = v_sub(c, a);
        let n_raw = v_cross(e1, e2);
        let cross_len = v_len(n_raw);
        let area = (cross_len * 0.5).max(1e-6);
        let inv_len = if cross_len > 1e-6 { 1.0 / cross_len } else { 1.0 };
        total_area += area;

        let o = s * 16;
        tri_data[o] = a[0];
        tri_data[o + 1] = a[1];
        tri_data[o + 2] = a[2];
        tri_data[o + 3] = mat_ids.get(i0).copied().unwrap_or(0.0);
        tri_data[o + 4] = b[0];
        tri_data[o + 5] = b[1];
        tri_data[o + 6] = b[2];
        tri_data[o + 7] = area;
        tri_data[o + 8] = c[0];
        tri_data[o + 9] = c[1];
        tri_data[o + 10] = c[2];
        tri_data[o + 11] = roughnesses.get(i0).copied().unwrap_or(0.15);
        tri_data[o + 12] = n_raw[0] * inv_len;
        tri_data[o + 13] = n_raw[1] * inv_len;
        tri_data[o + 14] = n_raw[2] * inv_len;
        tri_data[o + 15] = total_area;
    }

    let inv_total = if total_area > 1e-6 { 1.0 / total_area } else { 1.0 };
    for s in 0..sampled_tris {
        tri_data[s * 16 + 15] = if s + 1 == sampled_tris {
            1.0
        } else {
            tri_data[s * 16 + 15] * inv_total
        };
    }

    MeshAsset {
        vertex_data,
        index_count: indices.len() as u32,
        index_data: indices.to_vec(),
        tri_data,
    }
}

/// Camera state & Catmull-Rom autopilot matching `lagopus.core.perspective` and `lagopus.camera-rig`.
#[derive(Debug, Clone)]
pub struct CameraRig {
    pub position: [f32; 3],
    pub forward: [f32; 3],
    pub upward: [f32; 3],
    pub scale: f32,
    pub look_distance: f32,
    pub cone_back_scale: f32,
    lorenz_autopilot: bool,
    phase: f32,
    speed: f32,
}

#[derive(Clone, Copy)]
struct LorenzKf {
    pos: [f32; 3],
    target: [f32; 3],
    up: [f32; 3],
    scale: f32,
}

const LORENZ_KEYFRAMES: [LorenzKf; 10] = [
    LorenzKf { pos: [-440.0, 50.0, 1180.0], target: [-240.0, 70.0, -80.0], up: [0.0, 1.0, 0.0], scale: 1.0 },
    LorenzKf { pos: [-680.0, 140.0, 680.0], target: [-180.0, 80.0, -320.0], up: [-0.012, 0.9999, 0.0], scale: 1.0 },
    LorenzKf { pos: [-180.0, 110.0, 260.0], target: [320.0, 70.0, -360.0], up: [0.01, 0.9999, 0.0], scale: 1.0 },
    LorenzKf { pos: [480.0, 140.0, -120.0], target: [420.0, 60.0, -680.0], up: [0.014, 0.9999, 0.0], scale: 1.0 },
    LorenzKf { pos: [920.0, 180.0, -640.0], target: [220.0, 70.0, -280.0], up: [0.012, 0.9999, 0.0], scale: 1.0 },
    LorenzKf { pos: [640.0, 210.0, -1140.0], target: [-80.0, 60.0, -40.0], up: [0.008, 0.9999, 0.0], scale: 1.0 },
    LorenzKf { pos: [-220.0, 190.0, -1180.0], target: [40.0, 60.0, 140.0], up: [0.0, 1.0, 0.0], scale: 1.0 },
    LorenzKf { pos: [-880.0, 160.0, -760.0], target: [-240.0, 70.0, 280.0], up: [-0.012, 0.9999, 0.0], scale: 1.0 },
    LorenzKf { pos: [-900.0, 90.0, 220.0], target: [-120.0, 50.0, 520.0], up: [-0.01, 0.9999, 0.0], scale: 1.0 },
    LorenzKf { pos: [-660.0, 45.0, 920.0], target: [-240.0, 65.0, 80.0], up: [-0.006, 0.9999, 0.0], scale: 1.0 },
];

impl CameraRig {
    pub fn new(is_lorenz: bool) -> Self {
        let mut rig = Self {
            position: [0.0, 0.0, 600.0],
            forward: [0.0, 0.0, -1.0],
            upward: [0.0, 1.0, 0.0],
            scale: 1.0,
            look_distance: 600.0,
            cone_back_scale: 0.5,
            lorenz_autopilot: is_lorenz,
            phase: 0.0,
            speed: 0.055,
        };
        if is_lorenz {
            rig.tick(0.0);
        }
        rig
    }

    pub fn rightward(&self) -> [f32; 3] {
        v_cross(self.forward, self.upward)
    }

    pub fn tick(&mut self, dt_sec: f32) {
        if !self.lorenz_autopilot {
            return;
        }
        let n = LORENZ_KEYFRAMES.len() as f32;
        self.phase = wrap_phase(self.phase + dt_sec * self.speed, n);
        let (k0, k1, k2, k3, t) = spline_window(self.phase);
        let pos = catmull_rom_v3(k0.pos, k1.pos, k2.pos, k3.pos, t);

        let ahead_phase = wrap_phase(self.phase + 0.06, n);
        let (a0, a1, a2, a3, at) = spline_window(ahead_phase);
        let ahead = catmull_rom_v3(a0.pos, a1.pos, a2.pos, a3.pos, at);
        let tangent = v_norm(v_sub(ahead, pos));
        let target = catmull_rom_v3(k0.target, k1.target, k2.target, k3.target, t);
        let to_target = v_norm(v_sub(target, pos));
        let fwd = v_norm(v_add(v_scale(tangent, 0.55), v_scale(to_target, 0.45)));

        let raw_up = v_norm(catmull_rom_v3(k0.up, k1.up, k2.up, k3.up, t));
        let right = v_norm(v_cross(fwd, raw_up));
        let up = v_norm(v_cross(right, fwd));
        let sc = catmull_rom(k0.scale, k1.scale, k2.scale, k3.scale, t).max(0.2);

        self.position = pos;
        self.forward = fwd;
        self.upward = up;
        self.scale = sc;
    }
}

fn wrap_phase(p: f32, n: f32) -> f32 {
    p - (p / n).floor() * n
}

fn wrap_idx(i: isize, n: usize) -> usize {
    let m = i % (n as isize);
    if m < 0 {
        (m + n as isize) as usize
    } else {
        m as usize
    }
}

fn spline_window(phase: f32) -> (LorenzKf, LorenzKf, LorenzKf, LorenzKf, f32) {
    let n = LORENZ_KEYFRAMES.len();
    let i1 = phase.floor() as isize;
    let t = phase - (i1 as f32);
    (
        LORENZ_KEYFRAMES[wrap_idx(i1 - 1, n)],
        LORENZ_KEYFRAMES[wrap_idx(i1, n)],
        LORENZ_KEYFRAMES[wrap_idx(i1 + 1, n)],
        LORENZ_KEYFRAMES[wrap_idx(i1 + 2, n)],
        t,
    )
}

fn catmull_rom(p0: f32, p1: f32, p2: f32, p3: f32, t: f32) -> f32 {
    let t2 = t * t;
    let t3 = t2 * t;
    0.5 * ((2.0 * p1)
        + (-p0 + p2) * t
        + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
        + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)
}

fn catmull_rom_v3(a: [f32; 3], b: [f32; 3], c: [f32; 3], d: [f32; 3], t: f32) -> [f32; 3] {
    [
        catmull_rom(a[0], b[0], c[0], d[0], t),
        catmull_rom(a[1], b[1], c[1], d[1], t),
        catmull_rom(a[2], b[2], c[2], d[2], t),
    ]
}

pub fn v_add(a: [f32; 3], b: [f32; 3]) -> [f32; 3] {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}

pub fn v_sub(a: [f32; 3], b: [f32; 3]) -> [f32; 3] {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}

pub fn v_scale(a: [f32; 3], s: f32) -> [f32; 3] {
    [a[0] * s, a[1] * s, a[2] * s]
}

pub fn v_cross(a: [f32; 3], b: [f32; 3]) -> [f32; 3] {
    [
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    ]
}

pub fn v_len(a: [f32; 3]) -> f32 {
    (a[0] * a[0] + a[1] * a[1] + a[2] * a[2]).sqrt()
}

pub fn v_norm(a: [f32; 3]) -> [f32; 3] {
    let l = v_len(a);
    if l > 1e-6 {
        [a[0] / l, a[1] / l, a[2] / l]
    } else {
        a
    }
}
