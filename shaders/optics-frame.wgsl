// Lagopus Optics — Shared Frame Uniforms & Exact Cone-Perspective + VR180 SBS + VR360 OU ODS Projection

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
  vr180_mode: f32, // 0 = perspective, -1/+1 = VR180 SBS Left/Right, -2/+2 = VR360 Over-Under Left(Top)/Right(Bottom), -3/+3 = Spatial SBS
  vr180_ipd: f32,  // interpupillary distance in world units (default ~18.0 for comfortable Vision Pro stereo)
  jitter_ndc: vec2f,     // sub-pixel Halton SSAA jitter in full-canvas NDC units (2/W, 2/H)
  hdr_exposure: f32,     // optional HDR exposure gain (0 => 1.0)
  subframe_index: f32,   // active SSAA subframe index (0 .. S-1)
};

@group(0) @binding(0) var<uniform> frame: FrameUniforms;

// Aspect-aware focal length for vertical 9:16 portrait exports (Shorts / Reels / Xiaohongshu / Douyin):
// Keeps landscape (viewport_ratio <= 1.0) 100% unchanged while framing 3D sculptures at ~75% width in 9:16 without wide-angle vertical distortion.
fn effective_focal_k(base_k: f32) -> f32 {
  if (frame.viewport_ratio > 1.05) {
    let portrait_zoom = clamp(1.0 + (frame.viewport_ratio - 1.0) * 0.24, 1.0, 1.22);
    return base_k * portrait_zoom;
  }
  return base_k;
}

// Per-eye active viewport dimensions in pixels (accounts for half-width SBS in VR180/Spatial and half-height OU in VR360)
fn active_viewport_wh() -> vec2f {
  let abs_vr = abs(frame.vr180_mode);
  let half_w = (abs_vr > 0.5 && abs_vr < 1.5) || (abs_vr > 2.5);
  let half_h = abs_vr > 1.5 && abs_vr < 2.5;
  let vx = select(frame.screen_wh.x, frame.screen_wh.x * 0.5, half_w);
  let vy = select(frame.screen_wh.y, frame.screen_wh.y * 0.5, half_h);
  return max(vec2f(vx, vy), vec2f(1.0));
}

struct ProjectedPoint {
  ndc: vec3f,
  r: f32,
  visible: bool,
};

fn project_point(p: vec3f) -> ProjectedPoint {
  let abs_vr = abs(frame.vr180_mode);
  if (abs_vr > 2.5) {
    // Rectilinear Perspective Side-by-Side Stereo for Apple Spatial Video (-3 Left / +3 Right)
    let eye_sign = select(-1.0, 1.0, frame.vr180_mode > 0.0);
    let eye_shift = frame.rightward * (eye_sign * frame.vr180_ipd * 0.5);
    let moved_s = p - (frame.camera_position + eye_shift);
    let s_sp = frame.cone_back_scale;
    let r_sp = dot(moved_s, frame.forward) / max(frame.look_distance, 0.001);
    if (r_sp < -s_sp * 0.85) {
      return ProjectedPoint(vec3f(0.0, 0.0, 2.0), r_sp, false);
    }
    let screen_scale_s = (s_sp + 1.0) / (r_sp + s_sp);
    let k_s = 0.002 * frame.scale;
    let eye_aspect = max(frame.viewport_ratio * 2.0, 0.001);
    let x_ndc_s = dot(moved_s, frame.rightward) * screen_scale_s * k_s + frame.jitter_ndc.x * 2.0;
    let y_ndc_s = (dot(moved_s, frame.upward) * screen_scale_s / eye_aspect) * k_s + frame.jitter_ndc.y;
    let z_ndc_s = clamp((r_sp + s_sp * 0.85) / (12.0 + r_sp + s_sp * 0.85), 0.0001, 0.9999);
    return ProjectedPoint(vec3f(x_ndc_s, y_ndc_s, z_ndc_s), r_sp, true);
  }

  if (abs_vr > 1.5) {
    // Full 360° x 180° Equirectangular Spherical Projection for VR360 Over-Under Left (-2) / Right (+2) Eye
    let eye_sign = select(-1.0, 1.0, frame.vr180_mode > 0.0);
    let eye_center = frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
    let rel0 = p - eye_center;
    let lx0 = dot(rel0, frame.rightward);
    let lz0 = dot(rel0, frame.forward);
    let lon0 = atan2(lx0, lz0);
    let dist0 = max(length(rel0), 1.0);
    let lat0 = asin(clamp(dot(rel0, frame.upward) / dist0, -1.0, 1.0));
    // Smoothly attenuate IPD near poles (cos(lat)) so zenith/nadir looking has zero stereo singularity
    let eye_tangent = cos(lon0) * frame.rightward - sin(lon0) * frame.forward;
    let eye_pos = eye_center + eye_tangent * (eye_sign * frame.vr180_ipd * 0.5 * cos(lat0));

    let rel = p - eye_pos;
    let lx = dot(rel, frame.rightward);
    let ly = dot(rel, frame.upward);
    let lz = dot(rel, frame.forward);
    let dist = max(length(rel), 1.0);
    let lon = atan2(lx, lz); // [-PI, +PI] full 360 deg
    let lat = asin(clamp(ly / dist, -1.0, 1.0)); // [-PI/2, +PI/2]
    let x_ndc = lon * 0.31830988618 + frame.jitter_ndc.x; // 1 / PI
    let y_ndc = lat * 0.63661977237 + frame.jitter_ndc.y * 2.0; // 2 / PI (half-height viewport)
    let z_ndc = clamp(dist / (dist + 600.0), 0.0001, 0.9999);
    let r_equiv = dist / max(frame.look_distance, 0.001) - frame.cone_back_scale;
    return ProjectedPoint(vec3f(x_ndc, y_ndc, z_ndc), r_equiv, true);
  }

  if (abs_vr > 0.5) {
    // Half-Equirectangular 180° x 180° Spherical Projection for VR180 SBS Left (-1) / Right (+1) Eye
    let eye_sign = select(-1.0, 1.0, frame.vr180_mode > 0.0);
    let eye_center = frame.camera_position - frame.cone_back_scale * frame.look_distance * frame.forward;
    let eye_pos = eye_center + frame.rightward * (eye_sign * frame.vr180_ipd * 0.5);
    let rel = p - eye_pos;
    let lx = dot(rel, frame.rightward);
    let ly = dot(rel, frame.upward);
    let lz = dot(rel, frame.forward);
    if (lz <= 1.0) {
      return ProjectedPoint(vec3f(0.0, 0.0, 2.0), -1.0, false);
    }
    let dist = max(length(rel), 1.0);
    let lon = atan2(lx, lz);
    let lat = asin(clamp(ly / dist, -1.0, 1.0));
    let inv_half_pi = 0.63661977237; // 2 / PI
    let x_ndc = lon * inv_half_pi + frame.jitter_ndc.x * 2.0; // half-width viewport
    let y_ndc = lat * inv_half_pi + frame.jitter_ndc.y;
    let z_ndc = clamp(dist / (dist + 600.0), 0.0001, 0.9999);
    let r_equiv = dist / max(frame.look_distance, 0.001) - frame.cone_back_scale;
    return ProjectedPoint(vec3f(x_ndc, y_ndc, z_ndc), r_equiv, true);
  }

  let moved = p - frame.camera_position;
  let s = frame.cone_back_scale;
  let r = dot(moved, frame.forward) / max(frame.look_distance, 0.001);
  if (r < -s * 0.85) {
    return ProjectedPoint(vec3f(0.0, 0.0, 2.0), r, false);
  }
  let screen_scale = (s + 1.0) / (r + s);
  let k = effective_focal_k(0.002 * frame.scale);
  let x_ndc = dot(moved, frame.rightward) * screen_scale * k + frame.jitter_ndc.x;
  let y_ndc = (dot(moved, frame.upward) * screen_scale / max(frame.viewport_ratio, 0.001)) * k + frame.jitter_ndc.y;
  let z_ndc = clamp((r + s * 0.85) / (12.0 + r + s * 0.85), 0.0001, 0.9999);
  return ProjectedPoint(vec3f(x_ndc, y_ndc, z_ndc), r, true);
}

struct CameraRay {
  origin: vec3f,
  dir: vec3f,
  eye_offset: f32,
};

// Exact inverse of project_point(p) in perspective, VR180 SBS, and VR360 Over-Under ODS modes!
fn compute_camera_ray(raw_ndc: vec2f) -> CameraRay {
  let s = frame.cone_back_scale;
  let eye_offset = s * frame.look_distance;
  let eye_center = frame.camera_position - eye_offset * frame.forward;
  let abs_vr = abs(frame.vr180_mode);
  let ndc = raw_ndc - frame.jitter_ndc;

  if (abs_vr > 2.5) {
    // Side-by-Side Rectilinear Perspective Stereo for Apple Spatial Video (floating 3D window)
    let is_right = raw_ndc.x >= 0.0;
    let eye_sign = select(-1.0, 1.0, is_right);
    let eye_ndc_x = select(ndc.x * 2.0 + 1.0, ndc.x * 2.0 - 1.0, is_right);
    let eye_aspect = max(frame.viewport_ratio * 2.0, 0.001);
    let k_s = max(0.002 * frame.scale * (s + 1.0), 0.00001);
    let unnorm_s = (eye_ndc_x / k_s) * frame.rightward
      + (ndc.y * eye_aspect / k_s) * frame.upward
      + frame.look_distance * frame.forward;
    let origin_s = eye_center + frame.rightward * (eye_sign * frame.vr180_ipd * 0.5);
    return CameraRay(origin_s, normalize(unnorm_s), eye_offset);
  }

  if (abs_vr > 1.5) {
    // Over-Under (Top-Bottom) Full 360° x 180° Equirectangular ODS VR360:
    // Top half (raw_ndc.y >= 0) = Left Eye (-1), Bottom half (raw_ndc.y < 0) = Right Eye (+1)
    let is_right = raw_ndc.y < 0.0;
    let eye_sign = select(-1.0, 1.0, is_right);
    let u = ndc.x * 0.5 + 0.5;                    // [0, 1] left -> right = 360 deg
    let v = select(ndc.y, ndc.y + 1.0, is_right); // [0, 1] bottom -> top per eye = 180 deg

    let lon = (u - 0.5) * 6.28318530718; // [-PI, +PI] = 360 deg horizontal FOV
    let lat = clamp(v - 0.5, -0.5, 0.5) * 3.14159265359; // [-PI/2, +PI/2] = 180 deg vertical FOV
    let cl = cos(lat);
    let dir_local = vec3f(cl * sin(lon), sin(lat), cl * cos(lon));
    let dir = normalize(
      dir_local.x * frame.rightward +
      dir_local.y * frame.upward +
      dir_local.z * frame.forward
    );

    // Pole-attenuated Omnidirectional Stereo (ODS) horizontal eye tangent offset
    let eye_tangent = cos(lon) * frame.rightward - sin(lon) * frame.forward;
    let origin = eye_center + eye_tangent * (eye_sign * frame.vr180_ipd * 0.5 * cl);
    return CameraRay(origin, dir, eye_offset);
  }

  if (abs_vr > 0.5) {
    // Side-by-Side (SBS) Half-Equirectangular VR180:
    // Left half (raw_ndc.x < 0) = Left Eye (-1), Right half (raw_ndc.x >= 0) = Right Eye (+1)
    let is_right = raw_ndc.x >= 0.0;
    let eye_sign = select(-1.0, 1.0, is_right);
    let u = clamp(select(ndc.x + 1.0, ndc.x, is_right), 0.0, 1.0); // [0, 1] per eye
    let v = clamp(ndc.y * 0.5 + 0.5, 0.0, 1.0);                    // [0, 1] bottom -> top

    let lon = (u - 0.5) * 3.14159265359; // [-PI/2, +PI/2] = 180 deg horizontal FOV
    let lat = (v - 0.5) * 3.14159265359; // [-PI/2, +PI/2] = 180 deg vertical FOV
    let cl = cos(lat);
    let dir_local = vec3f(cl * sin(lon), sin(lat), cl * cos(lon));
    let dir = normalize(
      dir_local.x * frame.rightward +
      dir_local.y * frame.upward +
      dir_local.z * frame.forward
    );

    let eye_tangent = cos(lon) * frame.rightward - sin(lon) * frame.forward;
    let origin = eye_center + eye_tangent * (eye_sign * frame.vr180_ipd * 0.5);
    return CameraRay(origin, dir, eye_offset);
  }

  let k = max(effective_focal_k(0.002 * frame.scale) * (s + 1.0), 0.00001);
  let unnorm = (ndc.x / k) * frame.rightward
    + (ndc.y * frame.viewport_ratio / k) * frame.upward
    + frame.look_distance * frame.forward;
  return CameraRay(eye_center, normalize(unnorm), eye_offset);
}

fn world_to_uv(p: vec3f) -> vec2f {
  let proj = project_point(p);
  return vec2f(proj.ndc.x * 0.5 + 0.5, 0.5 - proj.ndc.y * 0.5);
}

fn quad_corner(vid: u32) -> vec2f {
  let corners = array<vec2f, 6>(
    vec2f(-1.0, -1.0), vec2f( 1.0, -1.0), vec2f(-1.0,  1.0),
    vec2f( 1.0, -1.0), vec2f( 1.0,  1.0), vec2f(-1.0,  1.0)
  );
  return corners[vid % 6u];
}
