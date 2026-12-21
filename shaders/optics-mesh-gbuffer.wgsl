// Lagopus Optics — Dual-Face Mesh G-Buffer Shader (Front + Back Normal & Linear Depth)
// Renders any imported glTF / OBJ / STL / PLY mesh into:
//   - mesh_front_tex (rgba16float): world normal .xyz + cone-perspective linear depth r (.w)
//   - mesh_back_tex  (rgba16float): world normal .xyz + cone-perspective linear depth r (.w)
//   - mesh_id_tex    (rgba8unorm):  mat_id, roughness, edge_factor, hit_mask (1.0)

#import optics::frame

struct MeshVertIn {
  @location(0) pos_mat: vec4f,    // xyz: local pos, w: material_id
  @location(1) norm_rough: vec4f, // xyz: local normal, w: roughness
};

struct MeshVertOut {
  @builtin(position) position: vec4f,
  @location(0) world_normal: vec3f,
  @location(1) linear_r: f32,
  @location(2) mat_id: f32,
  @location(3) roughness: f32,
};

fn rotate_mesh_y(p: vec3f, angle: f32) -> vec3f {
  let c = cos(angle);
  let s = sin(angle);
  return vec3f(c * p.x + s * p.z, p.y, -s * p.x + c * p.z);
}

fn rotate_mesh_x(p: vec3f, angle: f32) -> vec3f {
  let c = cos(angle);
  let s = sin(angle);
  return vec3f(p.x, c * p.y - s * p.z, s * p.y + c * p.z);
}

@vertex
fn mesh_vert(in: MeshVertIn) -> MeshVertOut {
  var out: MeshVertOut;
  // Gentle sculptural levitation & slow showcase rotation
  let ang_y = frame.time * 0.28;
  let ang_x = sin(frame.time * 0.19) * 0.18;
  let p_rot = rotate_mesh_x(rotate_mesh_y(in.pos_mat.xyz, ang_y), ang_x);
  let n_rot = normalize(rotate_mesh_x(rotate_mesh_y(in.norm_rough.xyz, ang_y), ang_x));

  let proj = project_point(p_rot);
  if (!proj.visible) {
    out.position = vec4f(2.0, 2.0, 2.0, 1.0);
    out.world_normal = vec3f(0.0, 1.0, 0.0);
    out.linear_r = 100.0;
    out.mat_id = 0.0;
    out.roughness = 0.0;
    return out;
  }

  out.position = vec4f(proj.ndc, 1.0);
  out.world_normal = n_rot;
  out.linear_r = proj.r;
  out.mat_id = in.pos_mat.w;
  out.roughness = in.norm_rough.w;
  return out;
}

struct FrontFragOut {
  @location(0) front_nd: vec4f,
  @location(1) mesh_id: vec4f,
};

@fragment
fn mesh_front_frag(in: MeshVertOut) -> FrontFragOut {
  var out: FrontFragOut;
  let n = normalize(in.world_normal);
  out.front_nd = vec4f(n, in.linear_r);
  out.mesh_id = vec4f(clamp(in.mat_id / 16.0, 0.0, 1.0), clamp(in.roughness, 0.0, 1.0), 0.0, 1.0);
  return out;
}

@fragment
fn mesh_back_frag(in: MeshVertOut) -> @location(0) vec4f {
  let n = normalize(in.world_normal);
  return vec4f(n, in.linear_r);
}
