// Lagopus Optics — Shared Frame Uniforms & Exact Cone-Perspective Ray/Projection

struct FrameUniforms {
  cone_back_scale: f32,
  viewport_ratio: f32,
  look_distance: f32,
  scale: f32,
  forward: vec3f,
  time: f32,
  upward: vec3f,
  dt: f32,
  rightward: vec3f,
  frame_index: f32,
  camera_position: vec3f,
  pixel_ratio: f32,
  screen_wh: vec2f,
  _pad0: vec2f,
};

@group(0) @binding(0) var<uniform> frame: FrameUniforms;

struct ProjectedPoint {
  ndc: vec3f,
  r: f32,
  visible: bool,
};

fn project_point(p: vec3f) -> ProjectedPoint {
  let moved = p - frame.camera_position;
  let s = frame.cone_back_scale;
  let r = dot(moved, frame.forward) / max(frame.look_distance, 0.001);
  if (r < -s * 0.85) {
    return ProjectedPoint(vec3f(0.0, 0.0, 2.0), r, false);
  }
  let screen_scale = (s + 1.0) / (r + s);
  let k = 0.002 * frame.scale;
  let x_ndc = dot(moved, frame.rightward) * screen_scale * k;
  let y_ndc = (dot(moved, frame.upward) * screen_scale / max(frame.viewport_ratio, 0.001)) * k;
  let z_ndc = clamp((r + s * 0.85) / (12.0 + r + s * 0.85), 0.0001, 0.9999);
  return ProjectedPoint(vec3f(x_ndc, y_ndc, z_ndc), r, true);
}

struct CameraRay {
  origin: vec3f,
  dir: vec3f,
  eye_offset: f32,
};

// Exact inverse of project_point(p): every point on ray(t) projects to exact ndc!
fn compute_camera_ray(ndc: vec2f) -> CameraRay {
  let s = frame.cone_back_scale;
  let k = max(0.002 * frame.scale * (s + 1.0), 0.00001);
  let unnorm = (ndc.x / k) * frame.rightward
    + (ndc.y * frame.viewport_ratio / k) * frame.upward
    + frame.look_distance * frame.forward;
  let origin = frame.camera_position - s * frame.look_distance * frame.forward;
  let eye_offset = s * frame.look_distance;
  return CameraRay(origin, normalize(unnorm), eye_offset);
}

fn world_to_uv(p: vec3f) -> vec2f {
  let proj = project_point(p);
  return vec2f(proj.ndc.x * 0.5 + 0.5, 0.5 - proj.ndc.y * 0.5);
}
