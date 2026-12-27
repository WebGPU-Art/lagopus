mod cards;
mod catalog;
mod engine;
mod mesh;

use std::collections::HashMap;
use std::env;
use std::path::{Path, PathBuf};
use std::process;

use catalog::Catalog;
use engine::{apply_desktop_friendly_qos, render_video, validate_all_demos, GpuContext, RenderConfig, RenderMode};

fn print_help() {
    eprintln!(
        "Lagopus Single-Source Native Rust GPU Offline Video Renderer (wgpu / Metal -> 10-bit VideoToolbox)

Usage:
  lagopus-native-render [options]

Catalog & Validation (Single-Source from calcit.cirru + shaders/*.wgsl):
  --repo <path>          Path to Lagopus repository root [default: auto-detect]
  --list-demos           List all optical / VR / high-dim / mesh / DSL demos from calcit.cirru
  --validate-all         Compile & validate all demo WGSL pipelines on Metal/wgpu

Rendering Options:
  --demo <id>            Demo ID from calcit.cirru [default: dyson-orb-360]
  --mode <mode>          vr180 | vr360 | spatial | 2d | portrait [default: vr180]
  --width <W>            Frame width (multiple of 4) [default: 7680]
  --height <H>           Frame height (multiple of 2) [default: 3840]
  --fps <N>              Output framerate [default: 60]
  --duration <sec>       Duration in seconds (used when --frames is omitted) [default: 8]
  --start-frame <N>      Global starting frame index (runs fast deterministic sim warm-up) [default: 0]
  --frames <N>           Exact number of frames to render (overrides --duration)
  --hdr                  10-bit ITU-R BT.2100 Rec.2020 HLG HDR (yuv420p10le -> main10)
  --bit-depth <8|10>     Output HEVC bit depth [default: 10]
  --ssaa <1..8>          Halton multi-subframe supersampling + shutter motion blur [default: 1]
  --shutter <0..1>       Shutter angle fraction for SSAA subframes [default: 0.5]
  --ipd <N>              Stereo IPD in world units [default: 18.0]
  --bitrate <Mbps>       Target VideoToolbox HEVC bitrate in Mbps [default: 68]
  --intra-fast           High-bitrate bf=0 g=15 intermediate for Swift MV-HEVC stereo splitter
  --audio-wav <path>     Optional 48kHz stereo WAV soundtrack to mux directly as AAC
  --cam-pos <x,y,z>      Override initial camera world position (e.g. 0,0,140 for close-up VR)
  --card-deck <path>     Explicit pinned .cards.json / .lgpa deck snapshot path for sharded renders
  --param <key=value>    Override any demo ParamSpec by name (repeatable)
  --out <file.mp4|mov>   Output HEVC MP4/MOV file path
  --raw-stdout           Stream raw planar yuv420p10le frames to stdout instead of spawning ffmpeg

Desktop Smoothness & GPU Pacing:
  --tile-bands <0..64>   Horizontal Scissor bands per frame (0 = auto TBDR-optimal: 16 at 8K, 10 at 4K) [default: 0]
  --yield-ms <ms>        Pause in ms between bands (0 = auto adaptive yield for WindowServer) [default: 0]
  --fg-qos               Disable macOS QOS_CLASS_UTILITY background GPU scheduling"
    );
}

fn detect_repo_root() -> Result<PathBuf, String> {
    if let Ok(cwd) = env::current_dir() {
        for anc in cwd.ancestors() {
            if anc.join("calcit.cirru").is_file() && anc.join("shaders").is_dir() {
                return Ok(anc.to_path_buf());
            }
        }
    }
    let manifest_dir = Path::new(env!("CARGO_MANIFEST_DIR"));
    for anc in manifest_dir.ancestors() {
        if anc.join("calcit.cirru").is_file() && anc.join("shaders").is_dir() {
            return Ok(anc.to_path_buf());
        }
    }
    Err("Could not locate Lagopus repo root containing calcit.cirru and shaders/".to_string())
}

fn run() -> Result<(), String> {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.is_empty() || args.iter().any(|a| a == "-h" || a == "--help") {
        print_help();
        return Ok(());
    }

    let mut repo_root: Option<PathBuf> = None;
    let mut list_demos = false;
    let mut validate_only = false;
    let mut demo_id = String::from("dyson-orb-360");
    let mut mode = RenderMode::Vr180;
    let mut width = 7680u32;
    let mut height = 3840u32;
    let mut fps = 60u32;
    let mut duration_sec = 8.0_f64;
    let mut start_frame = 0u32;
    let mut explicit_frames: Option<u32> = None;
    let mut hdr = false;
    let mut bit_depth = 10u32;
    let mut ssaa = 1usize;
    let mut shutter = 0.5_f32;
    let mut ipd = 18.0_f32;
    let mut bitrate_mbps = 68u32;
    let mut intra_fast = false;
    let mut audio_wav: Option<PathBuf> = None;
    let mut out_path: Option<PathBuf> = None;
    let mut raw_stdout = false;
    let mut tile_bands = 0u32;
    let mut yield_ms = 0u64;
    let mut background_qos = true;
    let mut cam_pos: Option<[f32; 3]> = None;
    let mut card_deck_override: Option<PathBuf> = None;
    let mut param_overrides: HashMap<String, f32> = HashMap::new();

    let mut i = 0;
    while i < args.len() {
        let a = args[i].as_str();
        let next_val = |idx: &mut usize, flag: &str| -> Result<String, String> {
            *idx += 1;
            args.get(*idx)
                .cloned()
                .ok_or_else(|| format!("Missing value for {flag}"))
        };
        match a {
            "--repo" => repo_root = Some(PathBuf::from(next_val(&mut i, a)?)),
            "--list-demos" => list_demos = true,
            "--validate-all" => validate_only = true,
            "--demo" => demo_id = next_val(&mut i, a)?,
            "--mode" => mode = RenderMode::parse(&next_val(&mut i, a)?)?,
            "--width" => {
                width = next_val(&mut i, a)?
                    .parse::<u32>()
                    .map_err(|e| format!("Invalid --width: {e}"))?;
            }
            "--height" => {
                height = next_val(&mut i, a)?
                    .parse::<u32>()
                    .map_err(|e| format!("Invalid --height: {e}"))?;
            }
            "--fps" => {
                fps = next_val(&mut i, a)?
                    .parse::<u32>()
                    .map_err(|e| format!("Invalid --fps: {e}"))?
                    .clamp(1, 240);
            }
            "--duration" => {
                duration_sec = next_val(&mut i, a)?
                    .parse::<f64>()
                    .map_err(|e| format!("Invalid --duration: {e}"))?;
            }
            "--start-frame" => {
                start_frame = next_val(&mut i, a)?
                    .parse::<u32>()
                    .map_err(|e| format!("Invalid --start-frame: {e}"))?;
            }
            "--frames" => {
                explicit_frames = Some(
                    next_val(&mut i, a)?
                        .parse::<u32>()
                        .map_err(|e| format!("Invalid --frames: {e}"))?
                        .max(1),
                );
            }
            "--hdr" => {
                hdr = true;
                bit_depth = 10;
            }
            "--10bit" => bit_depth = 10,
            "--8bit" => bit_depth = 8,
            "--bit-depth" => {
                bit_depth = next_val(&mut i, a)?
                    .parse::<u32>()
                    .map_err(|e| format!("Invalid --bit-depth: {e}"))?;
            }
            "--ssaa" => {
                ssaa = next_val(&mut i, a)?
                    .parse::<usize>()
                    .map_err(|e| format!("Invalid --ssaa: {e}"))?
                    .clamp(1, 8);
            }
            "--shutter" => {
                shutter = next_val(&mut i, a)?
                    .parse::<f32>()
                    .map_err(|e| format!("Invalid --shutter: {e}"))?
                    .clamp(0.0, 1.0);
            }
            "--ipd" => {
                ipd = next_val(&mut i, a)?
                    .parse::<f32>()
                    .map_err(|e| format!("Invalid --ipd: {e}"))?
                    .clamp(0.0, 200.0);
            }
            "--bitrate" => {
                bitrate_mbps = next_val(&mut i, a)?
                    .parse::<f32>()
                    .map_err(|e| format!("Invalid --bitrate: {e}"))?
                    .round()
                    .clamp(4.0, 600.0) as u32;
            }
            "--intra-fast" => intra_fast = true,
            "--audio-wav" => audio_wav = Some(PathBuf::from(next_val(&mut i, a)?)),
            "--card-deck" => card_deck_override = Some(PathBuf::from(next_val(&mut i, a)?)),
            "--out" => out_path = Some(PathBuf::from(next_val(&mut i, a)?)),
            "--raw-stdout" => raw_stdout = true,
            "--tile-bands" => {
                tile_bands = next_val(&mut i, a)?
                    .parse::<u32>()
                    .map_err(|e| format!("Invalid --tile-bands: {e}"))?
                    .clamp(0, 64);
            }
            "--yield-ms" => {
                yield_ms = next_val(&mut i, a)?
                    .parse::<u64>()
                    .map_err(|e| format!("Invalid --yield-ms: {e}"))?;
            }
            "--fg-qos" => background_qos = false,
            "--cam-pos" => {
                let raw = next_val(&mut i, a)?;
                let parts: Vec<f32> = raw
                    .split(',')
                    .map(|s| {
                        s.trim()
                            .parse::<f32>()
                            .map_err(|e| format!("Invalid float in --cam-pos '{raw}': {e}"))
                    })
                    .collect::<Result<Vec<f32>, String>>()?;
                if parts.len() != 3 {
                    return Err(format!("Expected --cam-pos x,y,z (3 floats), got '{raw}'"));
                }
                cam_pos = Some([parts[0], parts[1], parts[2]]);
            }
            "--param" => {
                let kv = next_val(&mut i, a)?;
                let (k, v) = kv
                    .split_once('=')
                    .ok_or_else(|| format!("Expected --param key=value, got '{kv}'"))?;
                let val = v
                    .parse::<f32>()
                    .map_err(|e| format!("Invalid float in --param '{kv}': {e}"))?;
                param_overrides.insert(k.trim().trim_start_matches(':').to_string(), val);
            }
            other => return Err(format!("Unknown CLI argument '{other}'")),
        }
        i += 1;
    }

    if background_qos {
        apply_desktop_friendly_qos();
    }

    let root = match repo_root {
        Some(p) => p,
        None => detect_repo_root()?,
    };
    let catalog = Catalog::load_from_repo(&root)?;

    if list_demos {
        println!(
            "Loaded {} single-source demos from {}:",
            catalog.demos.len(),
            root.join("calcit.cirru").display()
        );
        for d in &catalog.demos {
            let params_summary: Vec<String> = d
                .params
                .iter()
                .map(|p| format!("{}={}", p.key, p.default_val))
                .collect();
            println!(
                "  {:<28} [{}] {} (particles={}, mesh={}, params=[{}])",
                d.id,
                d.group,
                d.title,
                d.particle_count,
                d.has_mesh,
                params_summary.join(", ")
            );
        }
        return Ok(());
    }

    let ctx = GpuContext::init()?;
    eprintln!("→ Native GPU Adapter: {}", ctx.adapter_name);

    if validate_only {
        let count = validate_all_demos(&ctx, &catalog)?;
        println!(
            "✓ Validated all {count} single-source demos (compute + particle + optics + mesh + postfx + 10-bit I420P10) on {}!",
            ctx.adapter_name
        );
        return Ok(());
    }

    let frame_count = explicit_frames.unwrap_or_else(|| {
        ((duration_sec * (fps as f64)).round() as u32).max(1)
    });

    let cfg = RenderConfig {
        demo_id,
        mode,
        width,
        height,
        fps,
        start_frame,
        frame_count,
        hdr,
        bit_depth,
        ssaa,
        shutter,
        ipd,
        bitrate_mbps,
        intra_fast,
        audio_wav,
        out_path,
        raw_stdout,
        tile_bands,
        yield_ms,
        background_qos,
        cam_pos,
        card_deck_override,
        param_overrides,
    };

    render_video(&ctx, &catalog, &cfg)
}

fn main() {
    if let Err(err) = run() {
        eprintln!("Error: {err}");
        process::exit(1);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn loads_all_single_source_demos_from_calcit_cirru() {
        let root = detect_repo_root().expect("detect repo root");
        let catalog = Catalog::load_from_repo(&root).expect("load catalog from calcit.cirru");
        assert!(
            catalog.demos.len() >= 47,
            "expected >= 47 demos in calcit.cirru, got {}",
            catalog.demos.len()
        );
        for required in [
            "water-scatter",
            "crystal-sculpture",
            "dsl-kaleido-prism",
            "lorenz-attractor",
            "dyson-orb-360",
            "christmas-plaza-vr",
            "xianxia-sword-array-vr",
            "calabi-yau-quintic",
        ] {
            let demo = catalog
                .find_demo(required)
                .unwrap_or_else(|| panic!("missing demo {required}"));
            let expanded = catalog.expanded_demo_wgsl(demo);
            assert!(
                !expanded
                    .lines()
                    .any(|line| line.trim_start().starts_with("#import ")),
                "unexpanded #import directive remained in {required}"
            );
            assert!(expanded.contains("fn init_main("));
            assert!(expanded.contains("fn compute_main("));
            assert!(expanded.contains("fn particle_vert("));
            assert!(expanded.contains("fn optics_frag("));
        }
    }

    #[test]
    fn validates_all_demos_on_gpu_if_available() {
        let root = detect_repo_root().expect("detect repo root");
        let catalog = Catalog::load_from_repo(&root).expect("load catalog");
        if let Ok(ctx) = GpuContext::init() {
            let count = validate_all_demos(&ctx, &catalog).expect("all demos must validate on wgpu");
            assert_eq!(count, catalog.demos.len());
        }
    }
}
