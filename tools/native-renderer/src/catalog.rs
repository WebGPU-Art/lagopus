use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};

use cirru_edn::{Edn, EdnStructView};
use cirru_parser::Cirru;

#[derive(Debug, Clone)]
pub struct ParamSpec {
    pub key: String,
    #[allow(dead_code)]
    pub label: String,
    pub default_val: f32,
    pub min_val: f32,
    pub max_val: f32,
    #[allow(dead_code)]
    pub step_val: f32,
}

#[derive(Debug, Clone)]
pub struct DemoSpec {
    pub id: String,
    pub title: String,
    pub group: String,
    pub raw_shader: String,
    pub particle_count: u32,
    pub has_mesh: bool,
    pub mesh_scale: f32,
    pub params: Vec<ParamSpec>,
}

#[derive(Debug, Clone)]
pub struct SharedShaders {
    pub optics_cards: String,
    pub optics_frame: String,
    pub optics_math: String,
    pub optics_sdf: String,
    pub optics_mesh: String,
    pub optics_mesh_gbuffer: String,
    pub optics_mipmap: String,
    pub optics_postfx: String,
    pub optics_volume: String,
    pub optics_volume_read: String,
    pub lagopus_simplex: String,
    pub lagopus_perspective: String,
    pub lagopus_colors: String,
    pub lagopus_rand: String,
    pub lagopus_rotation: String,
    pub lagopus_hsluv: String,
}

#[derive(Debug, Clone)]
pub struct Catalog {
    #[allow(dead_code)]
    pub repo_root: PathBuf,
    pub demos: Vec<DemoSpec>,
    pub shared: SharedShaders,
}

impl Catalog {
    pub fn load_from_repo(repo_root: &Path) -> Result<Self, String> {
        let calcit_path = repo_root.join("calcit.cirru");
        let calcit_src = fs::read_to_string(&calcit_path)
            .map_err(|e| format!("Failed to read {}: {e}", calcit_path.display()))?;
        let root_edn = cirru_edn::parse(&calcit_src)
            .map_err(|e| format!("Failed to parse calcit.cirru EDN: {e}"))?;

        let shaders_dir = repo_root.join("shaders");
        let shared = SharedShaders {
            optics_cards: read_shader_file(&shaders_dir, "optics-cards")?,
            optics_frame: read_shader_file(&shaders_dir, "optics-frame")?,
            optics_math: read_shader_file(&shaders_dir, "optics-math")?,
            optics_sdf: read_shader_file(&shaders_dir, "optics-sdf")?,
            optics_mesh: read_shader_file(&shaders_dir, "optics-mesh")?,
            optics_mesh_gbuffer: read_shader_file(&shaders_dir, "optics-mesh-gbuffer")?,
            optics_mipmap: read_shader_file(&shaders_dir, "optics-mipmap")?,
            optics_postfx: read_shader_file(&shaders_dir, "optics-postfx")?,
            optics_volume: read_shader_file(&shaders_dir, "optics-volume")?,
            optics_volume_read: read_shader_file(&shaders_dir, "optics-volume-read")?,
            lagopus_simplex: read_shader_file(&shaders_dir, "lagopus-simplex")?,
            lagopus_perspective: read_shader_file(&shaders_dir, "lagopus-perspective")?,
            lagopus_colors: read_shader_file(&shaders_dir, "lagopus-colors")?,
            lagopus_rand: read_shader_file(&shaders_dir, "lagopus-rand")?,
            lagopus_rotation: read_shader_file(&shaders_dir, "lagopus-rotation")?,
            lagopus_hsluv: read_shader_file(&shaders_dir, "lagopus-hsluv")?,
        };

        let files_edn = get_edn_tag_field(&root_edn, "files")
            .ok_or_else(|| "Missing :files in calcit.cirru".to_string())?;
        let demos_ns = get_edn_symbol_or_str_field(files_edn, "lagopus.comp.optics-demos")
            .ok_or_else(|| "Missing 'lagopus.comp.optics-demos namespace in calcit.cirru".to_string())?;
        let defs_edn = get_edn_tag_field(demos_ns, "defs")
            .ok_or_else(|| "Missing :defs in lagopus.comp.optics-demos".to_string())?;

        let defs_map = match defs_edn {
            Edn::Map(m) => &m.0,
            _ => return Err("Expected :defs in lagopus.comp.optics-demos to be Edn::Map".to_string()),
        };

        // 1. Collect all `(def wgsl-* (inline-shader |...))` bindings from lagopus.comp.optics-demos
        let mut wgsl_vars: HashMap<String, String> = HashMap::new();
        let mut optical_demos_quote: Option<&Cirru> = None;

        for (k, v) in defs_map {
            let def_name = edn_key_name(k);
            let Some(code_quote) = extract_code_quote(v) else {
                continue;
            };
            if def_name == "optical-demos" {
                optical_demos_quote = Some(code_quote);
            } else if let Some(shader_stem) = parse_inline_shader_def(code_quote) {
                let wgsl_code = read_shader_file(&shaders_dir, &shader_stem)?;
                wgsl_vars.insert(def_name, wgsl_code);
            }
        }

        let demos_ast = optical_demos_quote
            .ok_or_else(|| "Missing 'optical-demos definition in lagopus.comp.optics-demos".to_string())?;
        let demos = parse_optical_demos_list(demos_ast, &wgsl_vars)?;

        if demos.is_empty() {
            return Err("Parsed 0 demos from optical-demos in calcit.cirru".to_string());
        }

        Ok(Self {
            repo_root: repo_root.to_path_buf(),
            demos,
            shared,
        })
    }

    pub fn find_demo(&self, raw_id: &str) -> Option<&DemoSpec> {
        let target = raw_id.trim().trim_start_matches(':');
        self.demos.iter().find(|d| d.id == target)
    }

    /// Expands `#import optics::*` and `#import lagopus::*` identically to
    /// `lagopus.optics/inject-optics-snippets` in `calcit.cirru`.
    pub fn expand_optics_wgsl(&self, raw_code: &str, params: &[ParamSpec]) -> String {
        let params_wgsl = build_params_wgsl(params);
        let mut code = raw_code.to_string();
        code = code.replacen("#import optics::params", &params_wgsl, 1);
        code = code.replacen("#import optics::frame", &self.shared.optics_frame, 1);
        code = code.replacen("#import optics::math", &self.shared.optics_math, 1);
        code = code.replacen("#import optics::sdf", &self.shared.optics_sdf, 1);
        code = code.replacen("#import optics::mesh", &self.shared.optics_mesh, 1);
        code = code.replacen("#import optics::volume", &self.shared.optics_volume_read, 1);
        code = code.replacen("#import optics::cards", &self.shared.optics_cards, 1);
        code = code.replacen("#import lagopus::simplex", &self.shared.lagopus_simplex, 1);
        code = code.replacen("#import lagopus::perspective", &self.shared.lagopus_perspective, 1);
        code = code.replacen("#import lagopus::colors", &self.shared.lagopus_colors, 1);
        code = code.replacen("#import lagopus::rand", &self.shared.lagopus_rand, 1);
        code = code.replacen("#import lagopus::rotation", &self.shared.lagopus_rotation, 1);
        code = code.replacen("#import lagopus::hsluv", &self.shared.lagopus_hsluv, 1);
        code
    }

    pub fn expanded_demo_wgsl(&self, demo: &DemoSpec) -> String {
        self.expand_optics_wgsl(&demo.raw_shader, &demo.params)
    }

    pub fn expanded_mesh_gbuffer_wgsl(&self) -> String {
        self.expand_optics_wgsl(&self.shared.optics_mesh_gbuffer, &[])
    }
}

pub fn build_params_wgsl(params: &[ParamSpec]) -> String {
    let mut out = String::from(
        "struct DemoParams {\n  data: array<vec4f, 8>,\n};\n@group(0) @binding(1) var<uniform> params: DemoParams;\n",
    );
    const LANES: [&str; 4] = ["x", "y", "z", "w"];
    for (idx, p) in params.iter().take(32).enumerate() {
        let vec_idx = idx / 4;
        let lane = LANES[idx % 4];
        out.push_str(&format!(
            "fn p_{}() -> f32 {{ return params.data[{}].{}; }}\n",
            p.key, vec_idx, lane
        ));
    }
    out
}

fn read_shader_file(shaders_dir: &Path, stem: &str) -> Result<String, String> {
    let filename = if stem.ends_with(".wgsl") {
        stem.to_string()
    } else {
        format!("{stem}.wgsl")
    };
    let path = shaders_dir.join(filename);
    fs::read_to_string(&path).map_err(|e| format!("Failed to read shader {}: {e}", path.display()))
}

fn get_edn_tag_field<'a>(edn: &'a Edn, tag_name: &str) -> Option<&'a Edn> {
    match edn {
        Edn::Map(m) => m.tag_get(tag_name),
        Edn::Struct(EdnStructView { pairs, .. }) => pairs
            .iter()
            .find(|(t, _)| t.arc_str().as_ref() == tag_name)
            .map(|(_, v)| v),
        _ => None,
    }
}

fn get_edn_symbol_or_str_field<'a>(edn: &'a Edn, name: &str) -> Option<&'a Edn> {
    match edn {
        Edn::Map(m) => m.0.iter().find_map(|(k, v)| {
            if edn_key_name(k) == name {
                Some(v)
            } else {
                None
            }
        }),
        _ => None,
    }
}

fn edn_key_name(edn: &Edn) -> String {
    match edn {
        Edn::Symbol(s) => s.trim_start_matches('\'').to_string(),
        Edn::Str(s) => s.to_string(),
        Edn::Tag(t) => t.arc_str().to_string(),
        _ => String::new(),
    }
}

fn extract_code_quote(entry: &Edn) -> Option<&Cirru> {
    let code_edn = get_edn_tag_field(entry, "code")?;
    match code_edn {
        Edn::Quote(c) => Some(c),
        _ => None,
    }
}

fn cirru_leaf(node: &Cirru) -> Option<&str> {
    match node {
        Cirru::Leaf(s) => Some(s.as_ref()),
        Cirru::List(_) => None,
    }
}

fn clean_token(raw: &str) -> &str {
    if let Some(s) = raw.strip_prefix(':') {
        s
    } else if let Some(s) = raw.strip_prefix('|') {
        s
    } else if let Some(s) = raw.strip_prefix('\'') {
        s
    } else {
        raw
    }
}

fn parse_inline_shader_def(code: &Cirru) -> Option<String> {
    // `(def wgsl-foo (inline-shader |demo-foo))`
    let Cirru::List(items) = code else {
        return None;
    };
    if items.len() < 3 || cirru_leaf(&items[0]) != Some("def") {
        return None;
    }
    let Cirru::List(rhs) = &items[2] else {
        return None;
    };
    if rhs.len() >= 2 && cirru_leaf(&rhs[0]) == Some("inline-shader") {
        return Some(clean_token(cirru_leaf(&rhs[1])?).to_string());
    }
    None
}

fn parse_optical_demos_list(
    code: &Cirru,
    wgsl_vars: &HashMap<String, String>,
) -> Result<Vec<DemoSpec>, String> {
    // `(def optical-demos ([] ...))`
    let Cirru::List(items) = code else {
        return Err("Expected optical-demos code to be a Cirru::List".to_string());
    };
    if items.len() < 3 || cirru_leaf(&items[0]) != Some("def") {
        return Err("Unexpected optical-demos form".to_string());
    };
    let Cirru::List(vec_items) = &items[2] else {
        return Err("Expected ([] ...) list in optical-demos".to_string());
    };
    if vec_items.first().and_then(cirru_leaf) != Some("[]") {
        return Err("Expected [] constructor at start of optical-demos".to_string());
    }

    let mut out = Vec::with_capacity(vec_items.len().saturating_sub(1));
    for expr in vec_items.iter().skip(1) {
        out.push(parse_demo_expr(expr, wgsl_vars)?);
    }
    Ok(out)
}

fn parse_demo_expr(
    expr: &Cirru,
    wgsl_vars: &HashMap<String, String>,
) -> Result<DemoSpec, String> {
    let Cirru::List(xs) = expr else {
        return Err(format!("Expected demo expression list, got {expr:?}"));
    };
    let head = xs
        .first()
        .and_then(cirru_leaf)
        .ok_or_else(|| format!("Missing constructor in demo expr: {xs:?}"))?;

    match head {
        // `(optical-demo :id "|title" wgsl-var particle-count ([] (param-spec ...)))`
        "optical-demo" => {
            if xs.len() < 6 {
                return Err(format!("optical-demo arity < 6: {xs:?}"));
            }
            let id = req_str(&xs[1], "optical-demo id")?;
            let title = req_str(&xs[2], "optical-demo title")?;
            let raw_shader = resolve_shader_arg(&xs[3], wgsl_vars, &id)?;
            let particle_count = req_u32(&xs[4], "optical-demo particle_count")?;
            let params = parse_params_list(&xs[5])?;
            Ok(DemoSpec {
                id,
                title,
                group: "optics".to_string(),
                raw_shader,
                particle_count,
                has_mesh: false,
                mesh_scale: 135.0,
                params,
            })
        }
        // `(mesh-demo :id "|title" wgsl-var particle-count mesh-scale ([] (param-spec ...)))`
        "mesh-demo" => {
            if xs.len() < 7 {
                return Err(format!("mesh-demo arity < 7: {xs:?}"));
            }
            let id = req_str(&xs[1], "mesh-demo id")?;
            let title = req_str(&xs[2], "mesh-demo title")?;
            let raw_shader = resolve_shader_arg(&xs[3], wgsl_vars, &id)?;
            let particle_count = req_u32(&xs[4], "mesh-demo particle_count")?;
            let mesh_scale = req_f32(&xs[5], "mesh-demo mesh_scale")?;
            let params = parse_params_list(&xs[6])?;
            Ok(DemoSpec {
                id,
                title,
                group: "mesh-optics".to_string(),
                raw_shader,
                particle_count,
                has_mesh: true,
                mesh_scale,
                params,
            })
        }
        // `(demo-spec :id "|title" :group wgsl-var particle-count has-mesh? mesh-scale ([] ...))`
        "demo-spec" => {
            if xs.len() < 9 {
                return Err(format!("demo-spec arity < 9: {xs:?}"));
            }
            let id = req_str(&xs[1], "demo-spec id")?;
            let title = req_str(&xs[2], "demo-spec title")?;
            let group = req_str(&xs[3], "demo-spec group")?;
            let raw_shader = resolve_shader_arg(&xs[4], wgsl_vars, &id)?;
            let particle_count = req_u32(&xs[5], "demo-spec particle_count")?;
            let has_mesh = req_bool(&xs[6], "demo-spec has_mesh")?;
            let mesh_scale = req_f32(&xs[7], "demo-spec mesh_scale")?;
            let params = parse_params_list(&xs[8])?;
            Ok(DemoSpec {
                id,
                title,
                group,
                raw_shader,
                particle_count,
                has_mesh,
                mesh_scale,
                params,
            })
        }
        // `(dsl-demo :id "|title" particle-count (recipe :warp :field :optics :palette))`
        "dsl-demo" => {
            if xs.len() < 5 {
                return Err(format!("dsl-demo arity < 5: {xs:?}"));
            }
            let id = req_str(&xs[1], "dsl-demo id")?;
            let title = req_str(&xs[2], "dsl-demo title")?;
            let particle_count = req_u32(&xs[3], "dsl-demo particle_count")?;
            let raw_shader = parse_dsl_recipe_wgsl(&xs[4])?;
            let params = vec![
                ParamSpec {
                    key: "ior".into(),
                    label: "折射率".into(),
                    default_val: 1.52,
                    min_val: 1.06,
                    max_val: 2.2,
                    step_val: 0.02,
                },
                ParamSpec {
                    key: "dispersion".into(),
                    label: "色散".into(),
                    default_val: 1.40,
                    min_val: 0.0,
                    max_val: 2.8,
                    step_val: 0.05,
                },
                ParamSpec {
                    key: "twist".into(),
                    label: "空间扭曲".into(),
                    default_val: 1.0,
                    min_val: 0.0,
                    max_val: 3.0,
                    step_val: 0.05,
                },
                ParamSpec {
                    key: "speed".into(),
                    label: "流速".into(),
                    default_val: 1.0,
                    min_val: 0.0,
                    max_val: 2.5,
                    step_val: 0.05,
                },
                ParamSpec {
                    key: "bounces".into(),
                    label: "折反次数".into(),
                    default_val: 8.0,
                    min_val: 2.0,
                    max_val: 10.0,
                    step_val: 1.0,
                },
            ];
            Ok(DemoSpec {
                id,
                title,
                group: "dsl-optics".to_string(),
                raw_shader,
                particle_count,
                has_mesh: false,
                mesh_scale: 135.0,
                params,
            })
        }
        other => Err(format!("Unsupported demo constructor '{other}' in optical-demos")),
    }
}

fn resolve_shader_arg(
    node: &Cirru,
    wgsl_vars: &HashMap<String, String>,
    demo_id: &str,
) -> Result<String, String> {
    if let Some(sym) = cirru_leaf(node) {
        if let Some(s) = sym.strip_prefix('|') {
            return Ok(s.to_string());
        }
        return wgsl_vars
            .get(sym)
            .cloned()
            .ok_or_else(|| format!("Unknown shader symbol '{sym}' for demo '{demo_id}'"));
    }
    parse_dsl_recipe_wgsl(node)
}

fn parse_params_list(node: &Cirru) -> Result<Vec<ParamSpec>, String> {
    let Cirru::List(items) = node else {
        return Err(format!("Expected params [] list, got {node:?}"));
    };
    if items.is_empty() {
        return Ok(Vec::new());
    }
    let start = if cirru_leaf(&items[0]) == Some("[]") { 1 } else { 0 };
    let mut out = Vec::with_capacity(items.len().saturating_sub(start));
    for p in items.iter().skip(start) {
        let Cirru::List(ps) = p else {
            return Err(format!("Expected (param-spec ...), got {p:?}"));
        };
        if ps.len() < 7 || cirru_leaf(&ps[0]) != Some("param-spec") {
            return Err(format!("Malformed param-spec: {ps:?}"));
        }
        out.push(ParamSpec {
            key: req_str(&ps[1], "param key")?,
            label: req_str(&ps[2], "param label")?,
            default_val: req_f32(&ps[3], "param default")?,
            min_val: req_f32(&ps[4], "param min")?,
            max_val: req_f32(&ps[5], "param max")?,
            step_val: req_f32(&ps[6], "param step")?,
        });
    }
    Ok(out)
}

fn parse_dsl_recipe_wgsl(node: &Cirru) -> Result<String, String> {
    let Cirru::List(xs) = node else {
        return Err(format!("Expected (recipe ...), got {node:?}"));
    };
    if xs.len() < 5 || cirru_leaf(&xs[0]) != Some("recipe") {
        return Err(format!("Expected (recipe warp field optics palette), got {xs:?}"));
    }
    let warp = req_str(&xs[1], "recipe warp")?;
    let field = req_str(&xs[2], "recipe field")?;
    let optics = req_str(&xs[3], "recipe optics")?;
    let palette = req_str(&xs[4], "recipe palette")?;
    Ok(compose_dsl_optical_wgsl(&warp, &field, &optics, &palette))
}

/// Exact mirror of `lagopus.dsl/compose-optical-wgsl` in `calcit.cirru`.
fn compose_dsl_optical_wgsl(warp: &str, field: &str, optics: &str, palette: &str) -> String {
    let preamble = "#import optics::frame\n#import optics::params\n#import optics::math\n#import optics::sdf\nstruct Particle { pos: vec4f, vel: vec4f };\n@group(1) @binding(0) var<storage, read> particles_in: array<Particle>;\n@group(1) @binding(1) var<storage, read_write> particles_out: array<Particle>;\n@group(2) @binding(0) var scene_sampler: sampler;\n@group(2) @binding(1) var scene_tex: texture_2d<f32>;\n";
    let warp_code = match warp {
        "helix-twist" => "fn dsl_warp(p: vec3f, t: f32) -> vec3f {\n  let ang = p.y * 0.008 * p_twist() + t * 0.45;\n  let xz = rot2(p.xz, ang);\n  return vec3f(xz.x, p.y, xz.y);\n}\n",
        "kaleido-fold" => "fn dsl_warp(p: vec3f, t: f32) -> vec3f {\n  let a = atan2(p.z, p.x);\n  let r = length(p.xz);\n  let seg = TAU / 6.0;\n  let folded = abs(((a + t * 0.25) % seg) - seg * 0.5) * (1.0 + 0.35 * p_twist());\n  return vec3f(cos(folded) * r, p.y, sin(folded) * r);\n}\n",
        "mobius-4d" => "fn dsl_warp(p: vec3f, t: f32) -> vec3f {\n  let r2 = max(dot(p, p) * 0.00004, 0.25);\n  let inv = p / r2;\n  let xz = rot2(inv.xz, t * 0.3 * p_twist());\n  return mix(p, vec3f(xz.x, inv.y, xz.y), 0.35);\n}\n",
        _ => "fn dsl_warp(p: vec3f, t: f32) -> vec3f { return p; }\n",
    };
    let field_code = match field {
        "apollonian-attract" => "fn dsl_force(pos: vec3f, phase: f32, t: f32) -> vec3f {\n  let wp = dsl_warp(pos, t);\n  let ap = apollonian_aura(wp * 0.85, t);\n  let r = max(length(pos), 1.0);\n  let dir = pos / r;\n  let xz_len = max(length(pos.xz), 1.0);\n  let spin = vec3f(-pos.z / xz_len, 0.0, pos.x / xz_len);\n  let target_r = 125.0 + 95.0 * fract(phase * 5.0) + 25.0 * sin(ap.y * 8.0 + t);\n  return spin * 95.0 + (target_r - r) * dir * 1.4 + swirl_field(wp, t * 0.8) * 52.0;\n}\n",
        "chladni-wave" => "fn dsl_force(pos: vec3f, phase: f32, t: f32) -> vec3f {\n  let wp = dsl_warp(pos, t);\n  let k = 0.016;\n  let wv = cos(wp.x * k * 2.0 + t * 0.3) * cos(wp.z * k * 2.0) + sin(wp.y * k * 1.8 - t * 0.2);\n  let g = vec3f(-sin(wp.x * k * 2.0 + t * 0.3), cos(wp.y * k * 1.8 - t * 0.2), -sin(wp.z * k * 2.0));\n  return -wv * g * 58.0 + swirl_field(wp, t * 0.6) * 34.0;\n}\n",
        _ => "fn dsl_force(pos: vec3f, phase: f32, t: f32) -> vec3f {\n  let wp = dsl_warp(pos, t);\n  let xz_len = max(length(pos.xz), 1.0);\n  let spin = vec3f(-pos.z / xz_len, 0.0, pos.x / xz_len);\n  return spin * 90.0 + swirl_field(wp, t * 0.75) * 48.0;\n}\n",
    };
    let palette_code = match palette {
        "prism-fire" => "fn dsl_particle_color(phase: f32, speed: f32, t: f32) -> vec3f {\n  let h = fract(0.04 + 0.16 * sin(phase * 19.0 + t * 0.4) + clamp(speed * 0.002, 0.0, 0.28));\n  return hsl_to_rgb(h, 0.94, 0.60) * 0.62;\n}\n",
        "abyss" => "fn dsl_particle_color(phase: f32, speed: f32, t: f32) -> vec3f {\n  let h = fract(0.48 + 0.18 * cos(phase * 13.0 - t * 0.3));\n  return hsl_to_rgb(h, 0.90, 0.58) * 0.62;\n}\n",
        _ => "fn dsl_particle_color(phase: f32, speed: f32, t: f32) -> vec3f {\n  let h = fract(phase * 3.0 + t * 0.08 + speed * 0.001);\n  return hsl_to_rgb(h, 0.90, 0.60) * 0.60;\n}\n",
    };
    let compute_body = "@compute @workgroup_size(64) fn init_main(@builtin(global_invocation_id) gid: vec3u) {\n  let idx = gid.x; let n = arrayLength(&particles_out); if (idx >= n) { return; }\n  let fi = f32(idx); let phase = fi / f32(n);\n  let a = hash11(fi * 0.73) * TAU; let r = 110.0 + sqrt(hash11(fi * 1.37)) * 160.0;\n  let y = (hash11(fi * 2.11) - 0.5) * 190.0;\n  particles_out[idx] = Particle(vec4f(cos(a) * r, y, sin(a) * r, phase), vec4f(-sin(a) * 60.0, 0.0, cos(a) * 60.0, 1.8 + hash11(fi * 3.1) * 2.4));\n}\n@compute @workgroup_size(64) fn compute_main(@builtin(global_invocation_id) gid: vec3u) {\n  let idx = gid.x; let n = arrayLength(&particles_in); if (idx >= n) { return; }\n  let pt = particles_in[idx]; var pos = pt.pos.xyz; var vel = pt.vel.xyz;\n  let t = frame.time * p_speed(); let dt = clamp(frame.dt, 0.001, 0.033) * p_speed();\n  let f = dsl_force(pos, pt.pos.w, t);\n  vel = mix(vel, f, clamp(dt * 2.4, 0.0, 1.0)); pos += vel * dt;\n  let r = length(pos); if (r < 85.0 && r > 0.001) { pos = (pos / r) * 85.0; vel = reflect(vel, pos / r); }\n  if (r > 310.0) { pos = (pos / r) * 310.0; vel = reflect(vel, -(pos / r)); }\n  particles_out[idx] = Particle(vec4f(pos, pt.pos.w), vec4f(vel, pt.vel.w));\n}\n";
    let render_body = "struct ParticleVertOut { @builtin(position) position: vec4f, @location(0) local_uv: vec2f, @location(1) color: vec3f, @location(2) alpha: f32 };\n@vertex fn particle_vert(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> ParticleVertOut {\n  var out: ParticleVertOut;\n  let c = array<vec2f, 6>(vec2f(-1.,-1.),vec2f(1.,-1.),vec2f(-1.,1.),vec2f(-1.,1.),vec2f(1.,-1.),vec2f(1.,1.))[vid % 6u];\n  let pt = particles_in[iid]; let speed = length(pt.vel.xyz);\n  let vd = select(frame.upward, pt.vel.xyz / speed, speed > 0.5);\n  let side = normalize(cross(frame.forward, vd) + frame.rightward * 0.001);\n  let proj = project_point(pt.pos.xyz + side * (c.x * pt.vel.w) + vd * (c.y * pt.vel.w * (1.2 + clamp(speed * 0.02, 0.0, 3.2))));\n  if (!proj.visible) { out.position = vec4f(2.0); out.alpha = 0.0; return out; }\n  out.position = vec4f(proj.ndc, 1.0); out.local_uv = c;\n  out.color = dsl_particle_color(pt.pos.w, speed, frame.time * p_speed()); out.alpha = 0.16;\n  return out;\n}\n@fragment fn particle_frag(in: ParticleVertOut) -> @location(0) vec4f {\n  let d2 = dot(in.local_uv, in.local_uv); if (d2 > 1.0) { discard; }\n  let a = (exp(-d2 * 4.5) + exp(-d2 * 16.0) * 0.6) * in.alpha;\n  return vec4f(in.color * a, a);\n}\nstruct FullscreenOut { @builtin(position) position: vec4f, @location(0) ndc: vec2f, @location(1) uv: vec2f };\n@vertex fn optics_vert(@builtin(vertex_index) vid: u32) -> FullscreenOut {\n  let p = array<vec2f, 3>(vec2f(-1.,-1.), vec2f(3.,-1.), vec2f(-1.,3.))[vid];\n  return FullscreenOut(vec4f(p, 0.0, 1.0), p, vec2f(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5));\n}\n";
    let optics_code = match optics {
        "dual-refract" => "fn dsl_trace_channel(ro_in: vec3f, rd_in: vec3f, ior_val: f32, max_b: u32, t: f32) -> vec3f {\n  var ro = ro_in;\n  var rd = rd_in;\n  var th = vec3f(1.0);\n  var acc = vec3f(0.0);\n  for (var b = 0u; b < max_b; b++) {\n    var best_t = 1e9;\n    var kind = 0;\n    var hit_n = vec3f(0.0, 1.0, 0.0);\n    let hs = intersect_sphere(ro, rd, vec3f(0.0), 82.0);\n    if (hs.hit) {\n      let ct = select(hs.t_far, hs.t_near, hs.t_near > 0.4);\n      if (ct > 0.4 && ct < best_t) { best_t = ct; kind = 1; hit_n = normalize((ro + rd * ct)); }\n    }\n    let cav = intersect_mirror_cavity(ro, rd, 340.0);\n    if (cav.hit && cav.t < best_t) { best_t = cav.t; kind = 2; hit_n = cav.inward_normal; }\n    if (kind == 0) { break; }\n    let hp = ro + rd * best_t;\n    if (kind == 1) {\n      let ds = step_dielectric(rd, hit_n, ior_val);\n      let uv = clamp(world_to_uv(hp + ds.dir * 180.0), vec2f(0.002), vec2f(0.998));\n      let p = textureSampleLevel(scene_tex, scene_sampler, uv, 0.0).rgb;\n      let rim = hsl_to_rgb(fract(0.08 + f32(b) * 0.14 + t * 0.05), 0.9, 0.62) * pow(1.0 - max(dot(ds.face_normal, -rd), 0.0), 2.8);\n      acc += th * (p / (vec3f(1.0) + p * 0.5) * 0.35 + rim * 0.45);\n      th *= vec3f(0.88, 0.92, 0.98);\n      ro = hp + ds.dir * 0.6;\n      rd = ds.dir;\n    } else {\n      let rdir = reflect(rd, hit_n);\n      let uv = clamp(world_to_uv(hp + rdir * 210.0), vec2f(0.002), vec2f(0.998));\n      let p = textureSampleLevel(scene_tex, scene_sampler, uv, 0.5).rgb;\n      let ap = apollonian_aura(dsl_warp(hp * 0.5, t), t);\n      let aura = hsl_to_rgb(fract(0.55 + f32(b) * 0.12 + ap.y * 0.4), 0.9, 0.6) * exp(-ap.x * 4.2) * 0.35;\n      acc += th * (p / (vec3f(1.0) + p * 0.55) * 0.38 + aura);\n      th *= vec3f(0.76, 0.80, 0.88);\n      ro = hp + hit_n * 0.6;\n      rd = rdir;\n    }\n    if (max(th.r, max(th.g, th.b)) < 0.04) { break; }\n  }\n  return acc;\n}\n@fragment fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {\n  let t = frame.time * p_speed();\n  let ray = compute_camera_ray(in.ndc);\n  let raw_p = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;\n  let soft_p = raw_p / (vec3f(1.0) + raw_p * 0.45);\n  let max_b = u32(clamp(p_bounces(), 2.0, 10.0));\n  let ior = p_ior();\n  let disp = p_dispersion();\n  let cr = dsl_trace_channel(ray.origin, ray.dir, ior - disp * 0.08, max_b, t).r;\n  let cg = dsl_trace_channel(ray.origin, ray.dir, ior, max_b, t).g;\n  let cb = dsl_trace_channel(ray.origin, ray.dir, ior + disp * 0.10, max_b, t).b;\n  return vec4f(aces_tonemap(vec3f(cr, cg, cb) + soft_p * 0.45), 1.0);\n}\n",
        _ => "@fragment fn optics_frag(in: FullscreenOut) -> @location(0) vec4f {\n  let raw_p = textureSampleLevel(scene_tex, scene_sampler, in.uv, 0.0).rgb;\n  return vec4f(aces_tonemap(raw_p / (vec3f(1.0) + raw_p * 0.4)), 1.0);\n}\n",
    };
    format!("{preamble}{warp_code}{field_code}{palette_code}{compute_body}{render_body}{optics_code}")
}

fn req_str(node: &Cirru, ctx: &str) -> Result<String, String> {
    cirru_leaf(node)
        .map(|s| clean_token(s).to_string())
        .ok_or_else(|| format!("Expected string/tag leaf for {ctx}, got {node:?}"))
}

fn req_f32(node: &Cirru, ctx: &str) -> Result<f32, String> {
    let raw = cirru_leaf(node).ok_or_else(|| format!("Expected f32 leaf for {ctx}, got {node:?}"))?;
    raw.parse::<f32>()
        .map_err(|e| format!("Invalid f32 '{raw}' for {ctx}: {e}"))
}

fn req_u32(node: &Cirru, ctx: &str) -> Result<u32, String> {
    let f = req_f32(node, ctx)?;
    Ok(f.round().max(1.0) as u32)
}

fn req_bool(node: &Cirru, ctx: &str) -> Result<bool, String> {
    let raw = cirru_leaf(node).ok_or_else(|| format!("Expected bool leaf for {ctx}, got {node:?}"))?;
    match raw {
        "true" => Ok(true),
        "false" => Ok(false),
        _ => Err(format!("Invalid bool '{raw}' for {ctx}")),
    }
}
