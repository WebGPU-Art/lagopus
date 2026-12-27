use std::collections::HashMap;
use std::io::Write;
use std::path::PathBuf;
use std::process::{Child, Command, Stdio};
use std::sync::mpsc::{self, SyncSender};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

use wgpu::util::DeviceExt;

use crate::catalog::{Catalog, DemoSpec};
use crate::mesh::{build_procedural_torus_knot, CameraRig};

const MAX_SSAA_SAMPLES: usize = 8;

/// Direct non-atomic `u32`-pair `I420P10` (`yuv420p10le`) GPU packer.
/// Supports both ITU-R BT.709 10-bit SDR (`color_matrix == 0u`) and
/// ITU-R BT.2100 / BT.2020nc 10-bit HLG HDR (`color_matrix == 1u`).
///
/// Each invocation packs a `4x2` luma block (`2x1` chroma pair):
///   - `2 x u32` top luma words (`4` 16-bit pixels)
///   - `2 x u32` bottom luma words (`4` 16-bit pixels)
///   - `1 x u32` Cb word (`2` 16-bit chroma samples)
///   - `1 x u32` Cr word (`2` 16-bit chroma samples)
/// Zero `atomicOr` contention and zero `clearBuffer` overhead!
const PACK_I420P10_WGSL: &str = r#"
struct PackParams {
  width: u32,
  height: u32,
  color_matrix: u32, // 0 = BT.709 10-bit SDR, 1 = BT.2020nc 10-bit HLG HDR
  pad: u32,
};

@group(0) @binding(0) var src_tex: texture_2d<f32>;
@group(0) @binding(1) var<storage, read_write> out_words: array<u32>;
@group(0) @binding(2) var<uniform> pack_cfg: PackParams;

fn rgb_to_y01(c: vec3f) -> f32 {
  if (pack_cfg.color_matrix == 1u) {
    return 0.2627 * c.r + 0.6780 * c.g + 0.0593 * c.b;
  }
  return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
}

fn rgb_to_cbcr10(avg: vec3f) -> vec2u {
  let y_avg = rgb_to_y01(avg);
  var cb01: f32;
  var cr01: f32;
  if (pack_cfg.color_matrix == 1u) {
    cb01 = (avg.b - y_avg) / 1.8814;
    cr01 = (avg.r - y_avg) / 1.4746;
  } else {
    cb01 = (avg.b - y_avg) / 1.8556;
    cr01 = (avg.r - y_avg) / 1.5748;
  }
  let cb10 = u32(clamp(round(512.0 + 896.0 * cb01), 64.0, 960.0));
  let cr10 = u32(clamp(round(512.0 + 896.0 * cr01), 64.0, 960.0));
  return vec2u(cb10, cr10);
}

fn y10(c: vec3f) -> u32 {
  return u32(clamp(round(64.0 + 876.0 * rgb_to_y01(c)), 64.0, 940.0));
}

fn load_clamped(x: u32, y: u32) -> vec3f {
  let sx = min(x, pack_cfg.width - 1u);
  let sy = min(y, pack_cfg.height - 1u);
  return clamp(textureLoad(src_tex, vec2i(i32(sx), i32(sy)), 0).rgb, vec3f(0.0), vec3f(1.0));
}

@compute @workgroup_size(8, 8, 1)
fn pack_i420p10_main(@builtin(global_invocation_id) gid: vec3u) {
  let w = pack_cfg.width & ~3u;
  let h = pack_cfg.height & ~1u;
  let cw = w >> 1u;          // even because w is multiple of 4
  let ch = h >> 1u;
  let pair_cols = cw >> 1u;  // w / 4
  if (gid.x >= pair_cols || gid.y >= ch) {
    return;
  }

  let x0 = gid.x * 4u;
  let y0 = gid.y * 2u;

  // Block 0 (left 2x2)
  let a00 = load_clamped(x0,      y0);
  let a10 = load_clamped(x0 + 1u, y0);
  let a01 = load_clamped(x0,      y0 + 1u);
  let a11 = load_clamped(x0 + 1u, y0 + 1u);

  // Block 1 (right 2x2)
  let b00 = load_clamped(x0 + 2u, y0);
  let b10 = load_clamped(x0 + 3u, y0);
  let b01 = load_clamped(x0 + 2u, y0 + 1u);
  let b11 = load_clamped(x0 + 3u, y0 + 1u);

  let y_row_words = w >> 1u;
  let y_top_base = y0 * y_row_words + (gid.x * 2u);
  let y_bot_base = (y0 + 1u) * y_row_words + (gid.x * 2u);

  out_words[y_top_base]      = y10(a00) | (y10(a10) << 16u);
  out_words[y_top_base + 1u] = y10(b00) | (y10(b10) << 16u);
  out_words[y_bot_base]      = y10(a01) | (y10(a11) << 16u);
  out_words[y_bot_base + 1u] = y10(b01) | (y10(b11) << 16u);

  let cbcr0 = rgb_to_cbcr10((a00 + a10 + a01 + a11) * 0.25);
  let cbcr1 = rgb_to_cbcr10((b00 + b10 + b01 + b11) * 0.25);

  let y_total_words = y_row_words * h;
  let uv_row_words = cw >> 1u; // pair_cols
  let uv_plane_words = uv_row_words * ch;
  let uv_idx = gid.y * uv_row_words + gid.x;

  out_words[y_total_words + uv_idx]                  = cbcr0.x | (cbcr1.x << 16u);
  out_words[y_total_words + uv_plane_words + uv_idx] = cbcr0.y | (cbcr1.y << 16u);
}
"#;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RenderMode {
    Vr180,
    Vr360,
    Spatial,
    Flat2d,
    Portrait,
}

impl RenderMode {
    pub fn parse(s: &str) -> Result<Self, String> {
        match s.trim().to_ascii_lowercase().as_str() {
            "vr180" => Ok(Self::Vr180),
            "vr360" => Ok(Self::Vr360),
            "spatial" => Ok(Self::Spatial),
            "2d" | "flat" | "off" => Ok(Self::Flat2d),
            "portrait" => Ok(Self::Portrait),
            other => Err(format!(
                "Unsupported --mode '{other}' (expected vr180, vr360, spatial, 2d, or portrait)"
            )),
        }
    }

    pub fn vr180_mode_left(self) -> f32 {
        match self {
            Self::Spatial => -3.0,
            Self::Vr360 => -2.0,
            Self::Vr180 => -1.0,
            Self::Flat2d | Self::Portrait => 0.0,
        }
    }

    pub fn vr180_mode_right(self) -> f32 {
        match self {
            Self::Spatial => 3.0,
            Self::Vr360 => 2.0,
            Self::Vr180 => 1.0,
            Self::Flat2d | Self::Portrait => 0.0,
        }
    }

    pub fn is_stereo(self) -> bool {
        matches!(self, Self::Vr180 | Self::Vr360 | Self::Spatial)
    }
}

#[derive(Debug, Clone)]
pub struct RenderConfig {
    pub demo_id: String,
    pub mode: RenderMode,
    pub width: u32,
    pub height: u32,
    pub fps: u32,
    pub start_frame: u32,
    pub frame_count: u32,
    pub hdr: bool,
    pub bit_depth: u32,
    pub ssaa: usize,
    pub shutter: f32,
    pub ipd: f32,
    pub bitrate_mbps: u32,
    pub intra_fast: bool, // lossless/high-bitrate bf=0 g=15 intermediate for Swift MV-HEVC splitter
    pub audio_wav: Option<PathBuf>,
    pub out_path: Option<PathBuf>,
    pub raw_stdout: bool,
    pub tile_bands: u32,
    pub yield_ms: u64,
    pub background_qos: bool,
    pub cam_pos: Option<[f32; 3]>,
    pub card_deck_override: Option<PathBuf>,
    pub param_overrides: HashMap<String, f32>,
}

/// Apply macOS Darwin `QOS_CLASS_UTILITY` & nice(10) so Apple Silicon `IOGPU` / Metal hardware
/// always preempts offline raymarching in favor of `WindowServer` (`QOS_CLASS_USER_INTERACTIVE`)!
pub fn apply_desktop_friendly_qos() {
    #[cfg(target_os = "macos")]
    unsafe {
        let _ = libc::setpriority(libc::PRIO_PROCESS, 0, 10);
        let _ = libc::pthread_set_qos_class_self_np(libc::qos_class_t::QOS_CLASS_UTILITY, 0);
    }
}

pub struct GpuContext {
    pub adapter_name: String,
    pub device: wgpu::Device,
    pub queue: wgpu::Queue,
}

impl GpuContext {
    pub fn init() -> Result<Self, String> {
        let instance = wgpu::Instance::new(&wgpu::InstanceDescriptor::default());
        let adapter = pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
            power_preference: wgpu::PowerPreference::HighPerformance,
            compatible_surface: None,
            force_fallback_adapter: false,
        }))
        .ok_or_else(|| "No compatible WebGPU / Metal GPU adapter found".to_string())?;

        let info = adapter.get_info();
        let adapter_name = format!("{} ({:?})", info.name, info.backend);
        let limits = adapter.limits();

        let (device, queue) = pollster::block_on(adapter.request_device(
            &wgpu::DeviceDescriptor {
                label: Some("lagopus-native-device"),
                required_features: wgpu::Features::empty(),
                required_limits: limits,
                memory_hints: wgpu::MemoryHints::Performance,
            },
            None,
        ))
        .map_err(|e| format!("Failed to request GPU device: {e}"))?;

        Ok(Self {
            adapter_name,
            device,
            queue,
        })
    }
}

struct SharedPipelines {
    mip_layout: wgpu::BindGroupLayout,
    mip_sampler: wgpu::Sampler,
    mip_pipeline: wgpu::RenderPipeline,
    mesh_uniform_layout: wgpu::BindGroupLayout,
    mesh_back_pipeline: wgpu::RenderPipeline,
    mesh_front_pipeline: wgpu::RenderPipeline,
    postfx_layout: wgpu::BindGroupLayout,
    ssaa_accum_pipeline: wgpu::RenderPipeline,
    feedback_pipeline: wgpu::RenderPipeline,
    bloom_prefilter_pipeline: wgpu::RenderPipeline,
    bloom_downsample_pipeline: wgpu::RenderPipeline,
    bloom_upsample_pipeline: wgpu::RenderPipeline,
    postfx_hdr16_pipeline: wgpu::RenderPipeline,
    vol_layout: wgpu::BindGroupLayout,
    vol_splat_pipeline: wgpu::ComputePipeline,
    vol_resolve_pipeline: wgpu::ComputePipeline,
    pack_layout: wgpu::BindGroupLayout,
    pack_pipeline: wgpu::ComputePipeline,
    dummy_tex: wgpu::Texture,
    dummy_card_array_tex: wgpu::Texture,
    dummy_tri_buf: wgpu::Buffer,
    uniform_layout: wgpu::BindGroupLayout,
    compute_particle_layout: wgpu::BindGroupLayout,
    read_particle_layout: wgpu::BindGroupLayout,
    scene_tex_layout: wgpu::BindGroupLayout,
    mesh_tri_layout: wgpu::BindGroupLayout,
    empty_g2_layout: wgpu::BindGroupLayout,
}

impl SharedPipelines {
    fn create(device: &wgpu::Device, catalog: &Catalog) -> Result<Self, String> {
        let hdr_format = wgpu::TextureFormat::Rgba16Float;

        let dummy_tex = device.create_texture(&wgpu::TextureDescriptor {
            label: Some("optics@dummy-1x1"),
            size: wgpu::Extent3d { width: 1, height: 1, depth_or_array_layers: 1 },
            mip_level_count: 1,
            sample_count: 1,
            dimension: wgpu::TextureDimension::D2,
            format: hdr_format,
            usage: wgpu::TextureUsages::TEXTURE_BINDING | wgpu::TextureUsages::RENDER_ATTACHMENT,
            view_formats: &[],
        });
        let dummy_card_array_tex = device.create_texture(&wgpu::TextureDescriptor {
            label: Some("optics@dummy-card-array"),
            size: wgpu::Extent3d { width: 1, height: 1, depth_or_array_layers: 1 },
            mip_level_count: 1,
            sample_count: 1,
            dimension: wgpu::TextureDimension::D2,
            format: wgpu::TextureFormat::Rgba8Unorm,
            usage: wgpu::TextureUsages::TEXTURE_BINDING,
            view_formats: &[],
        });
        let dummy_tri_buf = device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("optics@dummy-tri"),
            size: 64,
            usage: wgpu::BufferUsages::STORAGE,
            mapped_at_creation: false,
        });

        let mip_sampler = device.create_sampler(&wgpu::SamplerDescriptor {
            label: Some("optics@mip-sampler"),
            mag_filter: wgpu::FilterMode::Linear,
            min_filter: wgpu::FilterMode::Linear,
            mipmap_filter: wgpu::FilterMode::Nearest,
            address_mode_u: wgpu::AddressMode::ClampToEdge,
            address_mode_v: wgpu::AddressMode::ClampToEdge,
            ..Default::default()
        });

        let mip_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("optics@mip-layout"),
            entries: &[
                sampler_entry(0, wgpu::ShaderStages::FRAGMENT),
                tex2d_entry(1, wgpu::ShaderStages::FRAGMENT),
            ],
        });
        let mip_mod = compile_wgsl(device, "optics-mipmap", &catalog.shared.optics_mipmap)?;
        let mip_pipe_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("optics@mip-pipe-layout"),
            bind_group_layouts: &[&mip_layout],
            push_constant_ranges: &[],
        });
        let mip_pipeline = fullscreen_pipeline(
            device,
            "optics@mip-pipeline",
            &mip_pipe_layout,
            &mip_mod,
            "mip_vert",
            "mip_frag",
            hdr_format,
            None,
        );

        let mesh_uniform_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("optics@mesh-gbuf-g0"),
            entries: &[uniform_entry(
                0,
                wgpu::ShaderStages::VERTEX | wgpu::ShaderStages::FRAGMENT,
            )],
        });
        let gbuf_wgsl = catalog.expanded_mesh_gbuffer_wgsl();
        let mesh_mod = compile_wgsl(device, "optics-mesh-gbuffer", &gbuf_wgsl)?;
        let mesh_pipe_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("optics@mesh-pipe-layout"),
            bind_group_layouts: &[&mesh_uniform_layout],
            push_constant_ranges: &[],
        });
        let mesh_vbo_attrs = [
            wgpu::VertexAttribute {
                shader_location: 0,
                offset: 0,
                format: wgpu::VertexFormat::Float32x4,
            },
            wgpu::VertexAttribute {
                shader_location: 1,
                offset: 16,
                format: wgpu::VertexFormat::Float32x4,
            },
        ];
        let mesh_vbo_layout = wgpu::VertexBufferLayout {
            array_stride: 32,
            step_mode: wgpu::VertexStepMode::Vertex,
            attributes: &mesh_vbo_attrs,
        };

        let mesh_back_pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("optics@mesh-back-pipeline"),
            layout: Some(&mesh_pipe_layout),
            vertex: wgpu::VertexState {
                module: &mesh_mod,
                entry_point: Some("mesh_vert"),
                compilation_options: wgpu::PipelineCompilationOptions::default(),
                buffers: &[mesh_vbo_layout.clone()],
            },
            fragment: Some(wgpu::FragmentState {
                module: &mesh_mod,
                entry_point: Some("mesh_back_frag"),
                compilation_options: wgpu::PipelineCompilationOptions::default(),
                targets: &[Some(wgpu::ColorTargetState {
                    format: hdr_format,
                    blend: None,
                    write_mask: wgpu::ColorWrites::ALL,
                })],
            }),
            primitive: wgpu::PrimitiveState {
                topology: wgpu::PrimitiveTopology::TriangleList,
                cull_mode: Some(wgpu::Face::Front),
                ..Default::default()
            },
            depth_stencil: Some(wgpu::DepthStencilState {
                format: wgpu::TextureFormat::Depth24Plus,
                depth_write_enabled: true,
                depth_compare: wgpu::CompareFunction::Greater,
                stencil: wgpu::StencilState::default(),
                bias: wgpu::DepthBiasState::default(),
            }),
            multisample: wgpu::MultisampleState::default(),
            multiview: None,
            cache: None,
        });

        let mesh_front_pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("optics@mesh-front-pipeline"),
            layout: Some(&mesh_pipe_layout),
            vertex: wgpu::VertexState {
                module: &mesh_mod,
                entry_point: Some("mesh_vert"),
                compilation_options: wgpu::PipelineCompilationOptions::default(),
                buffers: &[mesh_vbo_layout],
            },
            fragment: Some(wgpu::FragmentState {
                module: &mesh_mod,
                entry_point: Some("mesh_front_frag"),
                compilation_options: wgpu::PipelineCompilationOptions::default(),
                targets: &[
                    Some(wgpu::ColorTargetState {
                        format: hdr_format,
                        blend: None,
                        write_mask: wgpu::ColorWrites::ALL,
                    }),
                    Some(wgpu::ColorTargetState {
                        format: hdr_format,
                        blend: None,
                        write_mask: wgpu::ColorWrites::ALL,
                    }),
                ],
            }),
            primitive: wgpu::PrimitiveState {
                topology: wgpu::PrimitiveTopology::TriangleList,
                cull_mode: Some(wgpu::Face::Back),
                ..Default::default()
            },
            depth_stencil: Some(wgpu::DepthStencilState {
                format: wgpu::TextureFormat::Depth24Plus,
                depth_write_enabled: true,
                depth_compare: wgpu::CompareFunction::Less,
                stencil: wgpu::StencilState::default(),
                bias: wgpu::DepthBiasState::default(),
            }),
            multisample: wgpu::MultisampleState::default(),
            multiview: None,
            cache: None,
        });

        let postfx_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("optics@postfx-layout"),
            entries: &[
                sampler_entry(0, wgpu::ShaderStages::FRAGMENT),
                tex2d_entry(1, wgpu::ShaderStages::FRAGMENT),
                tex2d_entry(2, wgpu::ShaderStages::FRAGMENT),
                uniform_entry(3, wgpu::ShaderStages::FRAGMENT),
            ],
        });
        let post_mod = compile_wgsl(device, "optics-postfx", &catalog.shared.optics_postfx)?;
        let post_pipe_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("optics@postfx-pipe-layout"),
            bind_group_layouts: &[&postfx_layout],
            push_constant_ranges: &[],
        });

        let ssaa_blend = wgpu::BlendState {
            color: wgpu::BlendComponent {
                src_factor: wgpu::BlendFactor::Constant,
                dst_factor: wgpu::BlendFactor::One,
                operation: wgpu::BlendOperation::Add,
            },
            alpha: wgpu::BlendComponent {
                src_factor: wgpu::BlendFactor::Constant,
                dst_factor: wgpu::BlendFactor::One,
                operation: wgpu::BlendOperation::Add,
            },
        };
        let add_blend = wgpu::BlendState {
            color: wgpu::BlendComponent {
                src_factor: wgpu::BlendFactor::One,
                dst_factor: wgpu::BlendFactor::One,
                operation: wgpu::BlendOperation::Add,
            },
            alpha: wgpu::BlendComponent {
                src_factor: wgpu::BlendFactor::One,
                dst_factor: wgpu::BlendFactor::One,
                operation: wgpu::BlendOperation::Add,
            },
        };

        let ssaa_accum_pipeline = fullscreen_pipeline(
            device,
            "optics@ssaa-accum",
            &post_pipe_layout,
            &post_mod,
            "post_vert",
            "ssaa_accum_frag",
            hdr_format,
            Some(ssaa_blend),
        );
        let feedback_pipeline = fullscreen_pipeline(
            device,
            "optics@feedback",
            &post_pipe_layout,
            &post_mod,
            "post_vert",
            "feedback_frag",
            hdr_format,
            None,
        );
        let bloom_prefilter_pipeline = fullscreen_pipeline(
            device,
            "optics@bloom-prefilter",
            &post_pipe_layout,
            &post_mod,
            "post_vert",
            "bloom_prefilter_frag",
            hdr_format,
            None,
        );
        let bloom_downsample_pipeline = fullscreen_pipeline(
            device,
            "optics@bloom-downsample",
            &post_pipe_layout,
            &post_mod,
            "post_vert",
            "bloom_downsample_frag",
            hdr_format,
            None,
        );
        let bloom_upsample_pipeline = fullscreen_pipeline(
            device,
            "optics@bloom-upsample",
            &post_pipe_layout,
            &post_mod,
            "post_vert",
            "bloom_upsample_frag",
            hdr_format,
            Some(add_blend),
        );
        let postfx_hdr16_pipeline = fullscreen_pipeline(
            device,
            "optics@postfx-hdr16",
            &post_pipe_layout,
            &post_mod,
            "post_vert",
            "post_frag",
            hdr_format,
            None,
        );

        let vol_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("optics@vol-layout"),
            entries: &[
                storage_entry(0, wgpu::ShaderStages::COMPUTE, true),
                storage_entry(1, wgpu::ShaderStages::COMPUTE, false),
                wgpu::BindGroupLayoutEntry {
                    binding: 2,
                    visibility: wgpu::ShaderStages::COMPUTE,
                    ty: wgpu::BindingType::StorageTexture {
                        access: wgpu::StorageTextureAccess::WriteOnly,
                        format: hdr_format,
                        view_dimension: wgpu::TextureViewDimension::D3,
                    },
                    count: None,
                },
            ],
        });
        let vol_mod = compile_wgsl(device, "optics-volume", &catalog.shared.optics_volume)?;
        let vol_pipe_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("optics@vol-pipe-layout"),
            bind_group_layouts: &[&vol_layout],
            push_constant_ranges: &[],
        });
        let vol_splat_pipeline = device.create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
            label: Some("optics@vol-splat"),
            layout: Some(&vol_pipe_layout),
            module: &vol_mod,
            entry_point: Some("splat_volume_main"),
            compilation_options: wgpu::PipelineCompilationOptions::default(),
            cache: None,
        });
        let vol_resolve_pipeline =
            device.create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
                label: Some("optics@vol-resolve"),
                layout: Some(&vol_pipe_layout),
                module: &vol_mod,
                entry_point: Some("resolve_volume_main"),
                compilation_options: wgpu::PipelineCompilationOptions::default(),
                cache: None,
            });

        let pack_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("optics@i420p10-pack-layout"),
            entries: &[
                tex2d_entry(0, wgpu::ShaderStages::COMPUTE),
                storage_entry(1, wgpu::ShaderStages::COMPUTE, false),
                uniform_entry(2, wgpu::ShaderStages::COMPUTE),
            ],
        });
        let pack_mod = compile_wgsl(device, "pack-i420p10", PACK_I420P10_WGSL)?;
        let pack_pipe_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("optics@i420p10-pack-pipe-layout"),
            bind_group_layouts: &[&pack_layout],
            push_constant_ranges: &[],
        });
        let pack_pipeline = device.create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
            label: Some("optics@i420p10-pack-pipeline"),
            layout: Some(&pack_pipe_layout),
            module: &pack_mod,
            entry_point: Some("pack_i420p10_main"),
            compilation_options: wgpu::PipelineCompilationOptions::default(),
            cache: None,
        });

        let all_stages =
            wgpu::ShaderStages::COMPUTE | wgpu::ShaderStages::VERTEX | wgpu::ShaderStages::FRAGMENT;
        let uniform_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("optics@g0"),
            entries: &[uniform_entry(0, all_stages), uniform_entry(1, all_stages)],
        });
        let compute_particle_layout =
            device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
                label: Some("optics@g1-compute"),
                entries: &[
                    storage_entry(0, wgpu::ShaderStages::COMPUTE, true),
                    storage_entry(1, wgpu::ShaderStages::COMPUTE, false),
                ],
            });
        let read_particle_layout =
            device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
                label: Some("optics@g1-read"),
                entries: &[storage_entry(
                    0,
                    wgpu::ShaderStages::VERTEX | wgpu::ShaderStages::FRAGMENT,
                    true,
                )],
            });
        let scene_tex_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("optics@g2-textures"),
            entries: &[
                sampler_entry(0, wgpu::ShaderStages::FRAGMENT),
                tex2d_entry(1, wgpu::ShaderStages::FRAGMENT),
                tex2d_entry(2, wgpu::ShaderStages::FRAGMENT),
                tex2d_entry(3, wgpu::ShaderStages::FRAGMENT),
                tex2d_entry(4, wgpu::ShaderStages::FRAGMENT),
                wgpu::BindGroupLayoutEntry {
                    binding: 5,
                    visibility: wgpu::ShaderStages::FRAGMENT,
                    ty: wgpu::BindingType::Texture {
                        sample_type: wgpu::TextureSampleType::Float { filterable: true },
                        view_dimension: wgpu::TextureViewDimension::D3,
                        multisampled: false,
                    },
                    count: None,
                },
                wgpu::BindGroupLayoutEntry {
                    binding: 6,
                    visibility: wgpu::ShaderStages::FRAGMENT,
                    ty: wgpu::BindingType::Texture {
                        sample_type: wgpu::TextureSampleType::Float { filterable: true },
                        view_dimension: wgpu::TextureViewDimension::D2Array,
                        multisampled: false,
                    },
                    count: None,
                },
            ],
        });
        let mesh_tri_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("optics@g3-mesh-tris"),
            entries: &[
                storage_entry(
                    0,
                    wgpu::ShaderStages::COMPUTE | wgpu::ShaderStages::FRAGMENT,
                    true,
                ),
                storage_entry(
                    1,
                    wgpu::ShaderStages::COMPUTE | wgpu::ShaderStages::FRAGMENT,
                    true,
                ),
            ],
        });
        let empty_g2_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("optics@empty-g2"),
            entries: &[],
        });

        Ok(Self {
            mip_layout,
            mip_sampler,
            mip_pipeline,
            mesh_uniform_layout,
            mesh_back_pipeline,
            mesh_front_pipeline,
            postfx_layout,
            ssaa_accum_pipeline,
            feedback_pipeline,
            bloom_prefilter_pipeline,
            bloom_downsample_pipeline,
            bloom_upsample_pipeline,
            postfx_hdr16_pipeline,
            vol_layout,
            vol_splat_pipeline,
            vol_resolve_pipeline,
            pack_layout,
            pack_pipeline,
            dummy_tex,
            dummy_card_array_tex,
            dummy_tri_buf,
            uniform_layout,
            compute_particle_layout,
            read_particle_layout,
            scene_tex_layout,
            mesh_tri_layout,
            empty_g2_layout,
        })
    }
}

struct DemoPipelines {
    init_pipeline: wgpu::ComputePipeline,
    compute_pipeline: wgpu::ComputePipeline,
    particle_pipeline: wgpu::RenderPipeline,
    optics_pipeline: wgpu::RenderPipeline,
    opaque_particles: bool,
}

impl DemoPipelines {
    fn create(
        device: &wgpu::Device,
        shared: &SharedPipelines,
        catalog: &Catalog,
        demo: &DemoSpec,
    ) -> Result<Self, String> {
        let hdr_format = wgpu::TextureFormat::Rgba16Float;
        let wgsl = catalog.expanded_demo_wgsl(demo);
        let shader_mod = compile_wgsl(device, &demo.id, &wgsl)?;
        let opaque_particles = demo.id == "lorenz-attractor";

        let compute_pipe_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("demo@compute-layout"),
            bind_group_layouts: &[
                &shared.uniform_layout,
                &shared.compute_particle_layout,
                &shared.empty_g2_layout,
                &shared.mesh_tri_layout,
            ],
            push_constant_ranges: &[],
        });
        let init_pipeline = device.create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
            label: Some("demo@init-pipeline"),
            layout: Some(&compute_pipe_layout),
            module: &shader_mod,
            entry_point: Some("init_main"),
            compilation_options: wgpu::PipelineCompilationOptions::default(),
            cache: None,
        });
        let compute_pipeline = device.create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
            label: Some("demo@compute-pipeline"),
            layout: Some(&compute_pipe_layout),
            module: &shader_mod,
            entry_point: Some("compute_main"),
            compilation_options: wgpu::PipelineCompilationOptions::default(),
            cache: None,
        });

        let particle_pipe_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("demo@particle-layout"),
            bind_group_layouts: &[&shared.uniform_layout, &shared.read_particle_layout],
            push_constant_ranges: &[],
        });
        let particle_blend = if opaque_particles {
            None
        } else {
            Some(wgpu::BlendState {
                color: wgpu::BlendComponent {
                    src_factor: wgpu::BlendFactor::One,
                    dst_factor: wgpu::BlendFactor::One,
                    operation: wgpu::BlendOperation::Add,
                },
                alpha: wgpu::BlendComponent {
                    src_factor: wgpu::BlendFactor::One,
                    dst_factor: wgpu::BlendFactor::One,
                    operation: wgpu::BlendOperation::Add,
                },
            })
        };
        let particle_pipeline = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("demo@particle-pipeline"),
            layout: Some(&particle_pipe_layout),
            vertex: wgpu::VertexState {
                module: &shader_mod,
                entry_point: Some("particle_vert"),
                compilation_options: wgpu::PipelineCompilationOptions::default(),
                buffers: &[],
            },
            fragment: Some(wgpu::FragmentState {
                module: &shader_mod,
                entry_point: Some("particle_frag"),
                compilation_options: wgpu::PipelineCompilationOptions::default(),
                targets: &[Some(wgpu::ColorTargetState {
                    format: hdr_format,
                    blend: particle_blend,
                    write_mask: wgpu::ColorWrites::ALL,
                })],
            }),
            primitive: wgpu::PrimitiveState {
                topology: wgpu::PrimitiveTopology::TriangleList,
                ..Default::default()
            },
            depth_stencil: if opaque_particles {
                Some(wgpu::DepthStencilState {
                    format: wgpu::TextureFormat::Depth24Plus,
                    depth_write_enabled: true,
                    depth_compare: wgpu::CompareFunction::Less,
                    stencil: wgpu::StencilState::default(),
                    bias: wgpu::DepthBiasState::default(),
                })
            } else {
                None
            },
            multisample: wgpu::MultisampleState {
                count: if opaque_particles { 4 } else { 1 },
                ..Default::default()
            },
            multiview: None,
            cache: None,
        });

        let optics_pipe_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("demo@optics-layout"),
            bind_group_layouts: &[
                &shared.uniform_layout,
                &shared.read_particle_layout,
                &shared.scene_tex_layout,
                &shared.mesh_tri_layout,
            ],
            push_constant_ranges: &[],
        });
        let optics_pipeline = fullscreen_pipeline(
            device,
            "demo@optics-pipeline",
            &optics_pipe_layout,
            &shader_mod,
            "optics_vert",
            "optics_frag",
            hdr_format,
            None,
        );

        Ok(Self {
            init_pipeline,
            compute_pipeline,
            particle_pipeline,
            optics_pipeline,
            opaque_particles,
        })
    }
}

/// Validates that EVERY single demo in `calcit.cirru` compiles all 4 GPU pipelines
/// (`init_main`, `compute_main`, `particle_vert/frag`, `optics_vert/frag`) cleanly on Metal/wgpu!
pub fn validate_all_demos(ctx: &GpuContext, catalog: &Catalog) -> Result<usize, String> {
    let shared = SharedPipelines::create(&ctx.device, catalog)?;
    for demo in &catalog.demos {
        DemoPipelines::create(&ctx.device, &shared, catalog, demo)
            .map_err(|e| format!("Demo '{}' ({}) failed validation: {e}", demo.id, demo.title))?;
        crate::cards::validate_required_demo_cards(&catalog.repo_root, &demo.id)
            .map_err(|e| format!("Demo '{}' ({}) failed card check: {e}", demo.id, demo.title))?;
    }
    Ok(catalog.demos.len())
}

pub fn render_video(
    ctx: &GpuContext,
    catalog: &Catalog,
    cfg: &RenderConfig,
) -> Result<(), String> {
    if cfg.background_qos {
        apply_desktop_friendly_qos();
    }

    let demo = catalog
        .find_demo(&cfg.demo_id)
        .ok_or_else(|| format!("Unknown demo '{}'. Run with --list-demos to view all IDs.", cfg.demo_id))?;

    let width = (cfg.width & !3).max(16);
    let height = (cfg.height & !1).max(16);
    if width != cfg.width || height != cfg.height {
        return Err(format!(
            "Frame size {}x{} must have width divisible by 4 and height divisible by 2",
            cfg.width, cfg.height
        ));
    }

    let device = &ctx.device;
    let queue = &ctx.queue;
    let shared = SharedPipelines::create(device, catalog)?;
    let demo_pipes = DemoPipelines::create(device, &shared, catalog, demo)?;
    let hdr_format = wgpu::TextureFormat::Rgba16Float;

    // FrameUniforms pool (28 x f32 = 112 bytes per SSAA sample)
    let frame_pool: Vec<wgpu::Buffer> = (0..MAX_SSAA_SAMPLES)
        .map(|s| {
            device.create_buffer(&wgpu::BufferDescriptor {
                label: Some(&format!("frame-uniform-{s}")),
                size: 28 * 4,
                usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
                mapped_at_creation: false,
            })
        })
        .collect();
    let frame_right_pool: Vec<wgpu::Buffer> = (0..MAX_SSAA_SAMPLES)
        .map(|s| {
            device.create_buffer(&wgpu::BufferDescriptor {
                label: Some(&format!("frame-uniform-right-{s}")),
                size: 28 * 4,
                usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
                mapped_at_creation: false,
            })
        })
        .collect();

    // DemoParams (32 x f32 = 128 bytes)
    let mut params_arr = [0.0_f32; 32];
    for (i, p) in demo.params.iter().take(32).enumerate() {
        let val = cfg
            .param_overrides
            .get(&p.key)
            .copied()
            .unwrap_or(p.default_val)
            .clamp(p.min_val, p.max_val);
        params_arr[i] = val;
    }
    let params_buf = device.create_buffer_init(&wgpu::util::BufferInitDescriptor {
        label: Some("demo-params"),
        contents: bytemuck::cast_slice(&params_arr),
        usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
    });

    // PostFxUniforms (12 x f32 = 48 bytes) — exact match to `runtime/optics-host.mjs`
    let is_lorenz = demo_pipes.opaque_particles;
    let is_zero_bloom = matches!(
        demo.id.as_str(),
        "xianxia-sword-array-vr"
            | "celestial-star-palace-vr"
            | "oneill-ringworld-dock-vr"
            | "hyper-knot-geodesics-vr"
    );
    let is_crisp_arch_vr = matches!(
        demo.id.as_str(),
        "christmas-plaza-vr"
            | "christmas-plaza-202m-vr"
            | "spatial-cards-showcase-vr"
            | "rubiks-tutor-vr"
            | "alpine-forest-vr"
    );
    let mut postfx_base: [f32; 12] = if is_lorenz || is_zero_bloom {
        [0.0, 0.0, 0.0, 0.08, 0.0, 0.0, 0.0, 0.0, 1.5, 0.90, 0.0, 0.0]
    } else if is_crisp_arch_vr {
        [0.0, 0.0, 0.0, 0.08, 0.0, 0.0, 0.0, 0.26, 1.35, 0.82, 0.0, 0.0]
    } else {
        [0.0, 0.008, 0.06, 0.18, 0.0, 0.0, 0.0, 0.85, 0.72, 1.20, 0.32, 0.0]
    };
    if cfg.mode.is_stereo() {
        postfx_base[2] = 0.0; // lens_ca = 0 -> exact integer textureLoad
        postfx_base[3] = 0.0; // vignette = 0
        postfx_base[10] = 0.0; // bloom_anamorphic = 0
    }
    postfx_base[11] = if cfg.hdr { 1.0 } else { 0.0 };

    let postfx_buf = device.create_buffer_init(&wgpu::util::BufferInitDescriptor {
        label: Some("postfx-uniform"),
        contents: bytemuck::cast_slice(&postfx_base),
        usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
    });

    // Ping-pong particle storage buffers
    let particle_count = demo.particle_count.max(1);
    let particle_bytes = (particle_count as u64) * 32;
    let particle_bufs = [0, 1].map(|i| {
        device.create_buffer(&wgpu::BufferDescriptor {
            label: Some(&format!("particles-{i}")),
            size: particle_bytes,
            usage: wgpu::BufferUsages::STORAGE | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        })
    });

    // 64^3 3D Radiance Volume
    let vol_dim = 64u32;
    let vol_accum_buf = device.create_buffer(&wgpu::BufferDescriptor {
        label: Some("vol-accum"),
        size: (vol_dim as u64) * (vol_dim as u64) * (vol_dim as u64) * 16,
        usage: wgpu::BufferUsages::STORAGE | wgpu::BufferUsages::COPY_DST,
        mapped_at_creation: false,
    });
    let radiance_vol_tex = device.create_texture(&wgpu::TextureDescriptor {
        label: Some("radiance-3d"),
        size: wgpu::Extent3d {
            width: vol_dim,
            height: vol_dim,
            depth_or_array_layers: vol_dim,
        },
        mip_level_count: 1,
        sample_count: 1,
        dimension: wgpu::TextureDimension::D3,
        format: hdr_format,
        usage: wgpu::TextureUsages::STORAGE_BINDING | wgpu::TextureUsages::TEXTURE_BINDING,
        view_formats: &[],
    });
    let radiance_vol_view = radiance_vol_tex.create_view(&wgpu::TextureViewDescriptor::default());
    let vol_bgs = [0usize, 1usize].map(|i| {
        device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("vol-bg"),
            layout: &shared.vol_layout,
            entries: &[
                wgpu::BindGroupEntry {
                    binding: 0,
                    resource: particle_bufs[(i + 1) % 2].as_entire_binding(),
                },
                wgpu::BindGroupEntry {
                    binding: 1,
                    resource: vol_accum_buf.as_entire_binding(),
                },
                wgpu::BindGroupEntry {
                    binding: 2,
                    resource: wgpu::BindingResource::TextureView(&radiance_vol_view),
                },
            ],
        })
    });

    // Optional declarative 3D card deck (`assets/cards/<id>.cards.json`), pinned `--card-deck`, or companion `.lgpa` / `.lgtl`
    let companion = crate::cards::load_demo_card_and_companion_assets(
        device,
        queue,
        &catalog.repo_root,
        &demo.id,
        cfg.card_deck_override.as_deref(),
    )?;
    let timeline_binding_buf = companion
        .timeline_buf
        .as_ref()
        .unwrap_or(&shared.dummy_tri_buf);

    // Optional procedural sculptural mesh
    let mut mesh_vbo: Option<wgpu::Buffer> = None;
    let mut mesh_ibo: Option<wgpu::Buffer> = None;
    let mut mesh_index_count = 0u32;
    let mesh_tri_bg = if demo.has_mesh {
        let asset = build_procedural_torus_knot(3, 5, 160, 26, demo.mesh_scale);
        mesh_vbo = Some(device.create_buffer_init(&wgpu::util::BufferInitDescriptor {
            label: Some("mesh-vbo"),
            contents: bytemuck::cast_slice(&asset.vertex_data),
            usage: wgpu::BufferUsages::VERTEX,
        }));
        mesh_ibo = Some(device.create_buffer_init(&wgpu::util::BufferInitDescriptor {
            label: Some("mesh-ibo"),
            contents: bytemuck::cast_slice(&asset.index_data),
            usage: wgpu::BufferUsages::INDEX,
        }));
        let tri_buf = device.create_buffer_init(&wgpu::util::BufferInitDescriptor {
            label: Some("mesh-tris"),
            contents: bytemuck::cast_slice(&asset.tri_data),
            usage: wgpu::BufferUsages::STORAGE,
        });
        mesh_index_count = asset.index_count;
        device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("mesh-tri-bg"),
            layout: &shared.mesh_tri_layout,
            entries: &[
                wgpu::BindGroupEntry {
                    binding: 0,
                    resource: tri_buf.as_entire_binding(),
                },
                wgpu::BindGroupEntry {
                    binding: 1,
                    resource: timeline_binding_buf.as_entire_binding(),
                },
            ],
        })
    } else {
        device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("dummy-tri-bg"),
            layout: &shared.mesh_tri_layout,
            entries: &[
                wgpu::BindGroupEntry {
                    binding: 0,
                    resource: shared.dummy_tri_buf.as_entire_binding(),
                },
                wgpu::BindGroupEntry {
                    binding: 1,
                    resource: timeline_binding_buf.as_entire_binding(),
                },
            ],
        })
    };

    let uniform_bg_pool: Vec<wgpu::BindGroup> = frame_pool
        .iter()
        .map(|buf| {
            device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("uniform-bg"),
                layout: &shared.uniform_layout,
                entries: &[
                    wgpu::BindGroupEntry { binding: 0, resource: buf.as_entire_binding() },
                    wgpu::BindGroupEntry { binding: 1, resource: params_buf.as_entire_binding() },
                ],
            })
        })
        .collect();
    let uniform_right_bg_pool: Vec<wgpu::BindGroup> = frame_right_pool
        .iter()
        .map(|buf| {
            device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("uniform-right-bg"),
                layout: &shared.uniform_layout,
                entries: &[
                    wgpu::BindGroupEntry { binding: 0, resource: buf.as_entire_binding() },
                    wgpu::BindGroupEntry { binding: 1, resource: params_buf.as_entire_binding() },
                ],
            })
        })
        .collect();
    let mesh_frame_bg_pool: Vec<wgpu::BindGroup> = frame_pool
        .iter()
        .map(|buf| {
            device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("mesh-frame-bg"),
                layout: &shared.mesh_uniform_layout,
                entries: &[wgpu::BindGroupEntry { binding: 0, resource: buf.as_entire_binding() }],
            })
        })
        .collect();

    let compute_particle_bgs = [0usize, 1usize].map(|i| {
        device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("compute-particle-bg"),
            layout: &shared.compute_particle_layout,
            entries: &[
                wgpu::BindGroupEntry { binding: 0, resource: particle_bufs[i].as_entire_binding() },
                wgpu::BindGroupEntry {
                    binding: 1,
                    resource: particle_bufs[(i + 1) % 2].as_entire_binding(),
                },
            ],
        })
    });
    let read_particle_bgs = [0usize, 1usize].map(|i| {
        device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("read-particle-bg"),
            layout: &shared.read_particle_layout,
            entries: &[wgpu::BindGroupEntry {
                binding: 0,
                resource: particle_bufs[(i + 1) % 2].as_entire_binding(),
            }],
        })
    });
    let empty_g2_bg = device.create_bind_group(&wgpu::BindGroupDescriptor {
        label: Some("empty-g2-bg"),
        layout: &shared.empty_g2_layout,
        entries: &[],
    });

    // Offscreen HDR textures (mipmapped sceneTex + opticsOut + feedback + 5-level bloom + hdr16 capture)
    let mip_levels = 4u32;
    let scene_tex = create_2d_tex(
        device,
        "hdr-scene",
        width,
        height,
        mip_levels,
        1,
        hdr_format,
        wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::TEXTURE_BINDING,
    );
    let scene_mip_views: Vec<wgpu::TextureView> = (0..mip_levels)
        .map(|m| {
            scene_tex.create_view(&wgpu::TextureViewDescriptor {
                base_mip_level: m,
                mip_level_count: Some(1),
                ..Default::default()
            })
        })
        .collect();
    let mip_bgs: Vec<wgpu::BindGroup> = (0..(mip_levels - 1) as usize)
        .map(|m| {
            device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("mip-bg"),
                layout: &shared.mip_layout,
                entries: &[
                    wgpu::BindGroupEntry {
                        binding: 0,
                        resource: wgpu::BindingResource::Sampler(&shared.mip_sampler),
                    },
                    wgpu::BindGroupEntry {
                        binding: 1,
                        resource: wgpu::BindingResource::TextureView(&scene_mip_views[m]),
                    },
                ],
            })
        })
        .collect();

    let optics_out_tex = create_2d_tex(
        device,
        "optics-hdr-out",
        width,
        height,
        1,
        1,
        hdr_format,
        wgpu::TextureUsages::RENDER_ATTACHMENT
            | wgpu::TextureUsages::TEXTURE_BINDING
            | wgpu::TextureUsages::COPY_DST,
    );
    let optics_out_view = optics_out_tex.create_view(&wgpu::TextureViewDescriptor::default());

    let dummy_view = shared
        .dummy_tex
        .create_view(&wgpu::TextureViewDescriptor::default());

    let ssaa_count = cfg.ssaa.clamp(1, MAX_SSAA_SAMPLES);
    let ssaa_accum_tex = if ssaa_count > 1 {
        Some(create_2d_tex(
            device,
            "ssaa-accum",
            width,
            height,
            1,
            1,
            hdr_format,
            wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::COPY_SRC,
        ))
    } else {
        None
    };
    let ssaa_accum_view = ssaa_accum_tex
        .as_ref()
        .map(|t| t.create_view(&wgpu::TextureViewDescriptor::default()));
    let ssaa_accum_bg = if ssaa_count > 1 {
        Some(postfx_bg(
            device,
            &shared.postfx_layout,
            &shared.mip_sampler,
            &optics_out_view,
            &dummy_view,
            &postfx_buf,
        ))
    } else {
        None
    };

    let feedback_tex = [0, 1].map(|i| {
        create_2d_tex(
            device,
            &format!("feedback-{i}"),
            width,
            height,
            1,
            1,
            hdr_format,
            wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::TEXTURE_BINDING,
        )
    });
    let feedback_views = [
        feedback_tex[0].create_view(&wgpu::TextureViewDescriptor::default()),
        feedback_tex[1].create_view(&wgpu::TextureViewDescriptor::default()),
    ];
    let feedback_bgs = [
        postfx_bg(
            device,
            &shared.postfx_layout,
            &shared.mip_sampler,
            &optics_out_view,
            &feedback_views[0],
            &postfx_buf,
        ),
        postfx_bg(
            device,
            &shared.postfx_layout,
            &shared.mip_sampler,
            &optics_out_view,
            &feedback_views[1],
            &postfx_buf,
        ),
    ];

    let mut bloom_tex = Vec::with_capacity(5);
    let mut bw = (width >> 1).max(8);
    let mut bh = (height >> 1).max(8);
    for k in 0..5 {
        bloom_tex.push(create_2d_tex(
            device,
            &format!("bloom-{k}"),
            bw,
            bh,
            1,
            1,
            hdr_format,
            wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::TEXTURE_BINDING,
        ));
        bw = (bw >> 1).max(4);
        bh = (bh >> 1).max(4);
    }
    let bloom_views: Vec<wgpu::TextureView> = bloom_tex
        .iter()
        .map(|t| t.create_view(&wgpu::TextureViewDescriptor::default()))
        .collect();
    let bloom_prefilter_bgs = [
        postfx_bg(
            device,
            &shared.postfx_layout,
            &shared.mip_sampler,
            &feedback_views[1],
            &dummy_view,
            &postfx_buf,
        ),
        postfx_bg(
            device,
            &shared.postfx_layout,
            &shared.mip_sampler,
            &feedback_views[0],
            &dummy_view,
            &postfx_buf,
        ),
    ];
    let bloom_down_bgs: Vec<wgpu::BindGroup> = (0..4)
        .map(|k| {
            postfx_bg(
                device,
                &shared.postfx_layout,
                &shared.mip_sampler,
                &bloom_views[k],
                &dummy_view,
                &postfx_buf,
            )
        })
        .collect();
    let bloom_up_bgs: Vec<wgpu::BindGroup> = (1..=4)
        .rev()
        .map(|k| {
            postfx_bg(
                device,
                &shared.postfx_layout,
                &shared.mip_sampler,
                &bloom_views[k],
                &dummy_view,
                &postfx_buf,
            )
        })
        .collect();
    let postfx_bgs = [
        postfx_bg(
            device,
            &shared.postfx_layout,
            &shared.mip_sampler,
            &feedback_views[1],
            &bloom_views[0],
            &postfx_buf,
        ),
        postfx_bg(
            device,
            &shared.postfx_layout,
            &shared.mip_sampler,
            &feedback_views[0],
            &bloom_views[0],
            &postfx_buf,
        ),
    ];

    let mesh_front_tex = demo.has_mesh.then(|| {
        create_2d_tex(
            device,
            "mesh-front",
            width,
            height,
            1,
            1,
            hdr_format,
            wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::TEXTURE_BINDING,
        )
    });
    let mesh_back_tex = demo.has_mesh.then(|| {
        create_2d_tex(
            device,
            "mesh-back",
            width,
            height,
            1,
            1,
            hdr_format,
            wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::TEXTURE_BINDING,
        )
    });
    let mesh_id_tex = demo.has_mesh.then(|| {
        create_2d_tex(
            device,
            "mesh-id",
            width,
            height,
            1,
            1,
            hdr_format,
            wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::TEXTURE_BINDING,
        )
    });
    let mesh_depth_tex = demo.has_mesh.then(|| {
        create_2d_tex(
            device,
            "mesh-depth",
            width,
            height,
            1,
            1,
            wgpu::TextureFormat::Depth24Plus,
            wgpu::TextureUsages::RENDER_ATTACHMENT,
        )
    });
    let mesh_front_view = mesh_front_tex
        .as_ref()
        .map(|t| t.create_view(&wgpu::TextureViewDescriptor::default()));
    let mesh_back_view = mesh_back_tex
        .as_ref()
        .map(|t| t.create_view(&wgpu::TextureViewDescriptor::default()));
    let mesh_id_view = mesh_id_tex
        .as_ref()
        .map(|t| t.create_view(&wgpu::TextureViewDescriptor::default()));
    let mesh_depth_view = mesh_depth_tex
        .as_ref()
        .map(|t| t.create_view(&wgpu::TextureViewDescriptor::default()));

    let particle_msaa_view = demo_pipes.opaque_particles.then(|| {
        create_2d_tex(
            device,
            "particle-msaa",
            width,
            height,
            1,
            4,
            hdr_format,
            wgpu::TextureUsages::RENDER_ATTACHMENT,
        )
        .create_view(&wgpu::TextureViewDescriptor::default())
    });
    let particle_depth_view = demo_pipes.opaque_particles.then(|| {
        create_2d_tex(
            device,
            "particle-depth",
            width,
            height,
            1,
            4,
            wgpu::TextureFormat::Depth24Plus,
            wgpu::TextureUsages::RENDER_ATTACHMENT,
        )
        .create_view(&wgpu::TextureViewDescriptor::default())
    });

    let scene_sampler = device.create_sampler(&wgpu::SamplerDescriptor {
        label: Some("optics@scene-sampler"),
        mag_filter: wgpu::FilterMode::Linear,
        min_filter: wgpu::FilterMode::Linear,
        mipmap_filter: wgpu::FilterMode::Linear,
        anisotropy_clamp: 8,
        address_mode_u: wgpu::AddressMode::ClampToEdge,
        address_mode_v: wgpu::AddressMode::ClampToEdge,
        ..Default::default()
    });
    let scene_full_view = scene_tex.create_view(&wgpu::TextureViewDescriptor::default());
    let card_array_view = companion
        .card_tex
        .as_ref()
        .unwrap_or(&shared.dummy_card_array_tex)
        .create_view(&wgpu::TextureViewDescriptor {
            dimension: Some(wgpu::TextureViewDimension::D2Array),
            ..Default::default()
        });
    let scene_tex_bg = device.create_bind_group(&wgpu::BindGroupDescriptor {
        label: Some("scene-tex-bg"),
        layout: &shared.scene_tex_layout,
        entries: &[
            wgpu::BindGroupEntry {
                binding: 0,
                resource: wgpu::BindingResource::Sampler(&scene_sampler),
            },
            wgpu::BindGroupEntry {
                binding: 1,
                resource: wgpu::BindingResource::TextureView(&scene_full_view),
            },
            wgpu::BindGroupEntry {
                binding: 2,
                resource: wgpu::BindingResource::TextureView(
                    mesh_front_view.as_ref().unwrap_or(&dummy_view),
                ),
            },
            wgpu::BindGroupEntry {
                binding: 3,
                resource: wgpu::BindingResource::TextureView(
                    mesh_back_view.as_ref().unwrap_or(&dummy_view),
                ),
            },
            wgpu::BindGroupEntry {
                binding: 4,
                resource: wgpu::BindingResource::TextureView(
                    mesh_id_view.as_ref().unwrap_or(&dummy_view),
                ),
            },
            wgpu::BindGroupEntry {
                binding: 5,
                resource: wgpu::BindingResource::TextureView(&radiance_vol_view),
            },
            wgpu::BindGroupEntry {
                binding: 6,
                resource: wgpu::BindingResource::TextureView(&card_array_view),
            },
        ],
    });

    // Final 16-bit float postfx target + direct 10-bit I420P10 (`yuv420p10le`) storage & double staging buffers
    let hdr_capture_tex = create_2d_tex(
        device,
        "postfx-hdr16-out",
        width,
        height,
        1,
        1,
        hdr_format,
        wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::TEXTURE_BINDING,
    );
    let hdr_capture_view = hdr_capture_tex.create_view(&wgpu::TextureViewDescriptor::default());
    let i420p10_bytes = ((width as u64) * (height as u64) * 3).div_ceil(1); // Y (2B) + U (0.5B) + V (0.5B) = 3 bytes/pixel!
    let pack_cfg_words: [u32; 4] = [width, height, u32::from(cfg.hdr), 0];
    let pack_cfg_buf = device.create_buffer_init(&wgpu::util::BufferInitDescriptor {
        label: Some("pack-i420p10-cfg"),
        contents: bytemuck::cast_slice(&pack_cfg_words),
        usage: wgpu::BufferUsages::UNIFORM,
    });
    let i420_storage_buf = device.create_buffer(&wgpu::BufferDescriptor {
        label: Some("i420p10-storage"),
        size: i420p10_bytes,
        usage: wgpu::BufferUsages::STORAGE | wgpu::BufferUsages::COPY_SRC,
        mapped_at_creation: false,
    });
    let staging_bufs = [0, 1].map(|i| {
        device.create_buffer(&wgpu::BufferDescriptor {
            label: Some(&format!("i420p10-staging-{i}")),
            size: i420p10_bytes,
            usage: wgpu::BufferUsages::MAP_READ | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        })
    });
    let pack_bg = device.create_bind_group(&wgpu::BindGroupDescriptor {
        label: Some("pack-i420p10-bg"),
        layout: &shared.pack_layout,
        entries: &[
            wgpu::BindGroupEntry {
                binding: 0,
                resource: wgpu::BindingResource::TextureView(&hdr_capture_view),
            },
            wgpu::BindGroupEntry {
                binding: 1,
                resource: i420_storage_buf.as_entire_binding(),
            },
            wgpu::BindGroupEntry {
                binding: 2,
                resource: pack_cfg_buf.as_entire_binding(),
            },
        ],
    });

    // Spawn concurrent encoder / raw-pipe writer thread with recycled 3-buffer pool (zero per-frame heap alloc!)
    let mut writer = FrameOutputSink::spawn(cfg, width, height, i420p10_bytes as usize)?;

    let dt_sec = 1.0_f32 / (cfg.fps.max(1) as f32);
    let workgroups = particle_count.div_ceil(64);
    let mut camera = CameraRig::new(is_lorenz);
    if let Some(pos) = cfg.cam_pos {
        camera.position = pos;
    }

    // Helper closure to build a 28-float FrameUniforms array
    let build_frame_uniforms = |cam: &CameraRig,
                                time_sec: f32,
                                step_idx: u32,
                                vr_mode_val: f32,
                                jx_ndc: f32,
                                jy_ndc: f32,
                                sub_idx: usize|
     -> [f32; 28] {
        let right = cam.rightward();
        [
            cam.cone_back_scale,
            (height as f32) / (width as f32),
            cam.look_distance,
            cam.scale,
            cam.forward[0],
            cam.forward[1],
            cam.forward[2],
            time_sec,
            cam.upward[0],
            cam.upward[1],
            cam.upward[2],
            dt_sec,
            right[0],
            right[1],
            right[2],
            step_idx as f32,
            cam.position[0],
            cam.position[1],
            cam.position[2],
            1.0, // dpr
            width as f32,
            height as f32,
            vr_mode_val,
            if cfg.mode.is_stereo() { cfg.ipd } else { 0.0 },
            jx_ndc,
            jy_ndc,
            1.0,
            sub_idx as f32,
        ]
    };

    // STAGE 0: Deterministic Particle Initialization + fast compute-only warm-up up to `start_frame`
    {
        let f0 = build_frame_uniforms(
            &camera,
            0.0,
            0,
            cfg.mode.vr180_mode_left(),
            0.0,
            0.0,
            0,
        );
        queue.write_buffer(&frame_pool[0], 0, bytemuck::cast_slice(&f0));
        let mut init_enc = device.create_command_encoder(&wgpu::CommandEncoderDescriptor {
            label: Some("stage0-init"),
        });
        {
            let mut pass = init_enc.begin_compute_pass(&wgpu::ComputePassDescriptor {
                label: Some("init-particles"),
                timestamp_writes: None,
            });
            pass.set_pipeline(&demo_pipes.init_pipeline);
            pass.set_bind_group(0, &uniform_bg_pool[0], &[]);
            pass.set_bind_group(1, &compute_particle_bgs[0], &[]);
            pass.set_bind_group(2, &empty_g2_bg, &[]);
            pass.set_bind_group(3, &mesh_tri_bg, &[]);
            pass.dispatch_workgroups(workgroups, 1, 1);
            pass.set_bind_group(1, &compute_particle_bgs[1], &[]);
            pass.dispatch_workgroups(workgroups, 1, 1);
        }
        let sub = queue.submit([init_enc.finish()]);
        device.poll(wgpu::Maintain::WaitForSubmissionIndex(sub));
    }

    // Shared subframe uniform builder so warm-up (`s = 0`) and normal rendering (`s in 0..ssaa_count`)
    // supply bit-identical timestamps and Halton jitter to `frame_pool[0]`!
    let prepare_subframe_left = |cam: &CameraRig, step_idx: u32, s: usize| -> [f32; 28] {
        let base_time = (step_idx as f32) * dt_sec;
        let sub_time = if ssaa_count > 1 {
            (base_time + (((s as f32 + 0.5) / (ssaa_count as f32)) - 0.5) * dt_sec * cfg.shutter)
                .max(0.0)
        } else {
            base_time
        };
        let halton_idx = ((step_idx as usize) % 16) * ssaa_count + s + 1;
        let jx = if ssaa_count > 1 { halton(halton_idx, 2) - 0.5 } else { 0.0 };
        let jy = if ssaa_count > 1 { halton(halton_idx, 3) - 0.5 } else { 0.0 };
        let jx_ndc = (jx * 2.0) / (width as f32);
        let jy_ndc = (jy * 2.0) / (height as f32);
        build_frame_uniforms(
            cam,
            sub_time,
            step_idx,
            cfg.mode.vr180_mode_left(),
            jx_ndc,
            jy_ndc,
            s,
        )
    };

    // Fast compute-only warm-up for `--start-frame > 0` (shards have bit-exact particle & spline continuity!)
    if cfg.start_frame > 0 {
        for step in 0..cfg.start_frame {
            camera.tick(dt_sec);
            let fu = prepare_subframe_left(&camera, step, 0);
            queue.write_buffer(&frame_pool[0], 0, bytemuck::cast_slice(&fu));
            let ping = (step as usize) % 2;
            let mut enc = device.create_command_encoder(&wgpu::CommandEncoderDescriptor {
                label: Some("warmup-compute"),
            });
            {
                let mut cpass = enc.begin_compute_pass(&wgpu::ComputePassDescriptor {
                    label: Some("warmup-step"),
                    timestamp_writes: None,
                });
                cpass.set_pipeline(&demo_pipes.compute_pipeline);
                cpass.set_bind_group(0, &uniform_bg_pool[0], &[]);
                cpass.set_bind_group(1, &compute_particle_bgs[ping], &[]);
                cpass.set_bind_group(2, &empty_g2_bg, &[]);
                cpass.set_bind_group(3, &mesh_tri_bg, &[]);
                cpass.dispatch_workgroups(workgroups, 1, 1);
            }
            let sub = queue.submit([enc.finish()]);
            if step % 32 == 31 || step + 1 == cfg.start_frame {
                device.poll(wgpu::Maintain::WaitForSubmissionIndex(sub));
            }
        }
    }

    let total_pixels = (width as u64) * (height as u64);
    // Keep band count in the Apple Silicon TBDR sweet spot (16 at 8K, 10 at 4K):
    // short enough (~20-40ms/band) for silky WindowServer preemption without excessive full-frame LoadOp::Load traffic.
    let tile_bands = if cfg.tile_bands == 0 {
        if total_pixels >= 7680 * 3840 {
            16
        } else if total_pixels >= 3840 * 2160 {
            10
        } else if total_pixels >= 1920 * 1080 {
            6
        } else {
            4
        }
    } else {
        cfg.tile_bands.clamp(1, 64)
    };
    let start_instant = Instant::now();
    let mut pending_staging: Option<(usize, wgpu::SubmissionIndex)> = None;

    for local_idx in 0..cfg.frame_count {
        let step_index = cfg.start_frame + local_idx;
        let time_sec = (step_index as f32) * dt_sec;
        camera.tick(dt_sec);

        for s in 0..ssaa_count {
            let fl = prepare_subframe_left(&camera, step_index, s);
            queue.write_buffer(&frame_pool[s], 0, bytemuck::cast_slice(&fl));

            if cfg.mode.is_stereo() {
                let mut fr = fl;
                fr[22] = cfg.mode.vr180_mode_right();
                queue.write_buffer(&frame_right_pool[s], 0, bytemuck::cast_slice(&fr));
            }
        }

        let mut pfx = postfx_base;
        pfx[5] = time_sec;
        pfx[6] = step_index as f32;
        queue.write_buffer(&postfx_buf, 0, bytemuck::cast_slice(&pfx));

        let ping = (step_index as usize) % 2;

        // STAGE 1 + 1B: Particle Sim + 64^3 3D Radiance Volume
        {
            let mut pre_enc = device.create_command_encoder(&wgpu::CommandEncoderDescriptor {
                label: Some("stage1-sim-vol"),
            });
            {
                let mut cpass = pre_enc.begin_compute_pass(&wgpu::ComputePassDescriptor {
                    label: Some("compute-sim"),
                    timestamp_writes: None,
                });
                cpass.set_pipeline(&demo_pipes.compute_pipeline);
                cpass.set_bind_group(0, &uniform_bg_pool[0], &[]);
                cpass.set_bind_group(1, &compute_particle_bgs[ping], &[]);
                cpass.set_bind_group(2, &empty_g2_bg, &[]);
                cpass.set_bind_group(3, &mesh_tri_bg, &[]);
                cpass.dispatch_workgroups(workgroups, 1, 1);
            }
            pre_enc.clear_buffer(&vol_accum_buf, 0, None);
            {
                let mut vpass = pre_enc.begin_compute_pass(&wgpu::ComputePassDescriptor {
                    label: Some("volume-3d"),
                    timestamp_writes: None,
                });
                vpass.set_bind_group(0, &vol_bgs[ping], &[]);
                vpass.set_pipeline(&shared.vol_splat_pipeline);
                vpass.dispatch_workgroups(workgroups, 1, 1);
                vpass.set_pipeline(&shared.vol_resolve_pipeline);
                vpass.dispatch_workgroups(vol_dim / 4, vol_dim / 4, vol_dim / 4);
            }
            queue.submit([pre_enc.finish()]);
        }

        let ssaa_weight = 1.0_f64 / (ssaa_count as f64);

        for s in 0..ssaa_count {
            // STAGE 2 (Optional Mesh G-Buffer) + STAGE 3 (HDR Particles + 4-Level Mipmap)
            {
                let mut prep_enc = device.create_command_encoder(&wgpu::CommandEncoderDescriptor {
                    label: Some("stage2-3-prep"),
                });
                if demo.has_mesh {
                    if let (
                        Some(vbo),
                        Some(ibo),
                        Some(back_v),
                        Some(front_v),
                        Some(id_v),
                        Some(depth_v),
                    ) = (
                        &mesh_vbo,
                        &mesh_ibo,
                        &mesh_back_view,
                        &mesh_front_view,
                        &mesh_id_view,
                        &mesh_depth_view,
                    ) {
                        {
                            let mut bpass =
                                prep_enc.begin_render_pass(&wgpu::RenderPassDescriptor {
                                    label: Some("mesh-back"),
                                    color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                                        view: back_v,
                                        resolve_target: None,
                                        ops: wgpu::Operations {
                                            load: wgpu::LoadOp::Clear(wgpu::Color::TRANSPARENT),
                                            store: wgpu::StoreOp::Store,
                                        },
                                    })],
                                    depth_stencil_attachment: Some(
                                        wgpu::RenderPassDepthStencilAttachment {
                                            view: depth_v,
                                            depth_ops: Some(wgpu::Operations {
                                                load: wgpu::LoadOp::Clear(0.0),
                                                store: wgpu::StoreOp::Store,
                                            }),
                                            stencil_ops: None,
                                        },
                                    ),
                                    timestamp_writes: None,
                                    occlusion_query_set: None,
                                });
                            bpass.set_pipeline(&shared.mesh_back_pipeline);
                            bpass.set_bind_group(0, &mesh_frame_bg_pool[s], &[]);
                            bpass.set_vertex_buffer(0, vbo.slice(..));
                            bpass.set_index_buffer(ibo.slice(..), wgpu::IndexFormat::Uint32);
                            bpass.draw_indexed(0..mesh_index_count, 0, 0..1);
                        }
                        {
                            let mut fpass =
                                prep_enc.begin_render_pass(&wgpu::RenderPassDescriptor {
                                    label: Some("mesh-front"),
                                    color_attachments: &[
                                        Some(wgpu::RenderPassColorAttachment {
                                            view: front_v,
                                            resolve_target: None,
                                            ops: wgpu::Operations {
                                                load: wgpu::LoadOp::Clear(wgpu::Color::TRANSPARENT),
                                                store: wgpu::StoreOp::Store,
                                            },
                                        }),
                                        Some(wgpu::RenderPassColorAttachment {
                                            view: id_v,
                                            resolve_target: None,
                                            ops: wgpu::Operations {
                                                load: wgpu::LoadOp::Clear(wgpu::Color::TRANSPARENT),
                                                store: wgpu::StoreOp::Store,
                                            },
                                        }),
                                    ],
                                    depth_stencil_attachment: Some(
                                        wgpu::RenderPassDepthStencilAttachment {
                                            view: depth_v,
                                            depth_ops: Some(wgpu::Operations {
                                                load: wgpu::LoadOp::Clear(1.0),
                                                store: wgpu::StoreOp::Store,
                                            }),
                                            stencil_ops: None,
                                        },
                                    ),
                                    timestamp_writes: None,
                                    occlusion_query_set: None,
                                });
                            fpass.set_pipeline(&shared.mesh_front_pipeline);
                            fpass.set_bind_group(0, &mesh_frame_bg_pool[s], &[]);
                            fpass.set_vertex_buffer(0, vbo.slice(..));
                            fpass.set_index_buffer(ibo.slice(..), wgpu::IndexFormat::Uint32);
                            fpass.draw_indexed(0..mesh_index_count, 0, 0..1);
                        }
                    }
                }

                // STAGE 3: HDR Particles
                {
                    let color_att = if let Some(msaa_v) = &particle_msaa_view {
                        wgpu::RenderPassColorAttachment {
                            view: msaa_v,
                            resolve_target: Some(&scene_mip_views[0]),
                            ops: wgpu::Operations {
                                load: wgpu::LoadOp::Clear(wgpu::Color::TRANSPARENT),
                                store: wgpu::StoreOp::Discard,
                            },
                        }
                    } else {
                        wgpu::RenderPassColorAttachment {
                            view: &scene_mip_views[0],
                            resolve_target: None,
                            ops: wgpu::Operations {
                                load: wgpu::LoadOp::Clear(wgpu::Color::TRANSPARENT),
                                store: wgpu::StoreOp::Store,
                            },
                        }
                    };
                    let depth_att = particle_depth_view.as_ref().map(|dv| {
                        wgpu::RenderPassDepthStencilAttachment {
                            view: dv,
                            depth_ops: Some(wgpu::Operations {
                                load: wgpu::LoadOp::Clear(1.0),
                                store: wgpu::StoreOp::Discard,
                            }),
                            stencil_ops: None,
                        }
                    });
                    let mut ppass = prep_enc.begin_render_pass(&wgpu::RenderPassDescriptor {
                        label: Some("particles-hdr"),
                        color_attachments: &[Some(color_att)],
                        depth_stencil_attachment: depth_att,
                        timestamp_writes: None,
                        occlusion_query_set: None,
                    });
                    ppass.set_pipeline(&demo_pipes.particle_pipeline);
                    ppass.set_bind_group(1, &read_particle_bgs[ping], &[]);
                    match cfg.mode {
                        RenderMode::Vr180 | RenderMode::Spatial => {
                            let half_w = width / 2;
                            ppass.set_viewport(0.0, 0.0, half_w as f32, height as f32, 0.0, 1.0);
                            ppass.set_scissor_rect(0, 0, half_w, height);
                            ppass.set_bind_group(0, &uniform_bg_pool[s], &[]);
                            ppass.draw(0..6, 0..particle_count);

                            let right_w = width - half_w;
                            ppass.set_viewport(
                                half_w as f32,
                                0.0,
                                right_w as f32,
                                height as f32,
                                0.0,
                                1.0,
                            );
                            ppass.set_scissor_rect(half_w, 0, right_w, height);
                            ppass.set_bind_group(0, &uniform_right_bg_pool[s], &[]);
                            ppass.draw(0..6, 0..particle_count);
                        }
                        RenderMode::Vr360 => {
                            let half_h = height / 2;
                            ppass.set_viewport(0.0, 0.0, width as f32, half_h as f32, 0.0, 1.0);
                            ppass.set_scissor_rect(0, 0, width, half_h);
                            ppass.set_bind_group(0, &uniform_bg_pool[s], &[]);
                            ppass.draw(0..6, 0..particle_count);

                            let bot_h = height - half_h;
                            ppass.set_viewport(
                                0.0,
                                half_h as f32,
                                width as f32,
                                bot_h as f32,
                                0.0,
                                1.0,
                            );
                            ppass.set_scissor_rect(0, half_h, width, bot_h);
                            ppass.set_bind_group(0, &uniform_right_bg_pool[s], &[]);
                            ppass.draw(0..6, 0..particle_count);
                        }
                        RenderMode::Flat2d | RenderMode::Portrait => {
                            ppass.set_bind_group(0, &uniform_bg_pool[s], &[]);
                            ppass.draw(0..6, 0..particle_count);
                        }
                    }
                }

                for (m, mip_bg) in mip_bgs.iter().enumerate() {
                    let mut mpass = prep_enc.begin_render_pass(&wgpu::RenderPassDescriptor {
                        label: Some("scene-mip"),
                        color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                            view: &scene_mip_views[m + 1],
                            resolve_target: None,
                            ops: wgpu::Operations {
                                load: wgpu::LoadOp::Clear(wgpu::Color::TRANSPARENT),
                                store: wgpu::StoreOp::Store,
                            },
                        })],
                        depth_stencil_attachment: None,
                        timestamp_writes: None,
                        occlusion_query_set: None,
                    });
                    mpass.set_pipeline(&shared.mip_pipeline);
                    mpass.set_bind_group(0, mip_bg, &[]);
                    mpass.draw(0..3, 0..1);
                }

                queue.submit([prep_enc.finish()]);
            }

            // STAGE 4: Fullscreen Optics Raymarching — sliced into `tile_bands` with synchronous
            // Metal fence pacing so at most 1 thin band (~3-10ms) is ever in flight on the GPU!
            for band in 0..tile_bands {
                let y0 = (band * height) / tile_bands;
                let y1 = ((band + 1) * height) / tile_bands;
                let bh = y1.saturating_sub(y0);
                if bh == 0 {
                    continue;
                }
                let mut band_enc = device.create_command_encoder(&wgpu::CommandEncoderDescriptor {
                    label: Some("stage4-optics-band"),
                });
                {
                    let load_op = if band == 0 {
                        wgpu::LoadOp::Clear(wgpu::Color {
                            r: 0.01,
                            g: 0.015,
                            b: 0.03,
                            a: 1.0,
                        })
                    } else {
                        wgpu::LoadOp::Load
                    };
                    let mut opass = band_enc.begin_render_pass(&wgpu::RenderPassDescriptor {
                        label: Some("optics-band-pass"),
                        color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                            view: &optics_out_view,
                            resolve_target: None,
                            ops: wgpu::Operations {
                                load: load_op,
                                store: wgpu::StoreOp::Store,
                            },
                        })],
                        depth_stencil_attachment: None,
                        timestamp_writes: None,
                        occlusion_query_set: None,
                    });
                    opass.set_pipeline(&demo_pipes.optics_pipeline);
                    opass.set_bind_group(0, &uniform_bg_pool[s], &[]);
                    opass.set_bind_group(1, &read_particle_bgs[ping], &[]);
                    opass.set_bind_group(2, &scene_tex_bg, &[]);
                    opass.set_bind_group(3, &mesh_tri_bg, &[]);
                    opass.set_scissor_rect(0, y0, width, bh);
                    opass.draw(0..3, 0..1);
                }
                let band_t0 = Instant::now();
                let band_sub = queue.submit([band_enc.finish()]);
                if tile_bands > 1 {
                    device.poll(wgpu::Maintain::WaitForSubmissionIndex(band_sub));
                    let band_ms = band_t0.elapsed().as_secs_f64() * 1000.0;
                    let sleep_ms = if cfg.yield_ms > 0 {
                        cfg.yield_ms
                    } else if cfg.background_qos && band_ms >= 6.0 {
                        // Adaptive WindowServer breathing room: yield 3..6ms after heavy bands so
                        // 60Hz/120Hz ProMotion UI compositing always gets an uncontested GPU slot.
                        ((band_ms * 0.14).round() as u64).clamp(3, 6)
                    } else {
                        0
                    };
                    if sleep_ms > 0 {
                        thread::sleep(Duration::from_millis(sleep_ms));
                    }
                }
            }

            if ssaa_count > 1 {
                if let (Some(acc_v), Some(acc_bg)) = (&ssaa_accum_view, &ssaa_accum_bg) {
                    let mut acc_enc =
                        device.create_command_encoder(&wgpu::CommandEncoderDescriptor {
                            label: Some("ssaa-accum"),
                        });
                    {
                        let mut apass = acc_enc.begin_render_pass(&wgpu::RenderPassDescriptor {
                            label: Some("ssaa-accum-pass"),
                            color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                                view: acc_v,
                                resolve_target: None,
                                ops: wgpu::Operations {
                                    load: if s == 0 {
                                        wgpu::LoadOp::Clear(wgpu::Color::TRANSPARENT)
                                    } else {
                                        wgpu::LoadOp::Load
                                    },
                                    store: wgpu::StoreOp::Store,
                                },
                            })],
                            depth_stencil_attachment: None,
                            timestamp_writes: None,
                            occlusion_query_set: None,
                        });
                        apass.set_pipeline(&shared.ssaa_accum_pipeline);
                        apass.set_blend_constant(wgpu::Color {
                            r: ssaa_weight,
                            g: ssaa_weight,
                            b: ssaa_weight,
                            a: ssaa_weight,
                        });
                        apass.set_bind_group(0, acc_bg, &[]);
                        apass.draw(0..3, 0..1);
                    }
                    queue.submit([acc_enc.finish()]);
                }
            }
        }

        let prev_pending = pending_staging.take();

        // STAGE 5 (Feedback + 5-Level HDR Bloom + PostFX -> Rgba16Float) + Non-Atomic I420P10 Pack + Copy to Staging
        // Submitted into `cur_slot` BEFORE harvesting `prev_slot` (`cur_slot ^ 1`) so GPU bloom + I420P10
        // packing overlaps 100% with the CPU copying the previous frame into FFmpeg's ring buffer!
        let cur_slot = (local_idx as usize) % 2;
        let mut post_enc = device.create_command_encoder(&wgpu::CommandEncoderDescriptor {
            label: Some("stage5-postfx-pack"),
        });
        if ssaa_count > 1 {
            if let Some(acc_tex) = &ssaa_accum_tex {
                post_enc.copy_texture_to_texture(
                    wgpu::TexelCopyTextureInfo {
                        texture: acc_tex,
                        mip_level: 0,
                        origin: wgpu::Origin3d::ZERO,
                        aspect: wgpu::TextureAspect::All,
                    },
                    wgpu::TexelCopyTextureInfo {
                        texture: &optics_out_tex,
                        mip_level: 0,
                        origin: wgpu::Origin3d::ZERO,
                        aspect: wgpu::TextureAspect::All,
                    },
                    wgpu::Extent3d {
                        width,
                        height,
                        depth_or_array_layers: 1,
                    },
                );
            }
        }

        // Stage 5A: Temporal Feedback
        {
            let mut fb_pass = post_enc.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: Some("feedback-pass"),
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: &feedback_views[(ping + 1) % 2],
                    resolve_target: None,
                    ops: wgpu::Operations {
                        load: wgpu::LoadOp::Clear(wgpu::Color::BLACK),
                        store: wgpu::StoreOp::Store,
                    },
                })],
                depth_stencil_attachment: None,
                timestamp_writes: None,
                occlusion_query_set: None,
            });
            fb_pass.set_pipeline(&shared.feedback_pipeline);
            fb_pass.set_bind_group(0, &feedback_bgs[ping], &[]);
            fb_pass.draw(0..3, 0..1);
        }

        // Stage 5B: 5-Level HDR Bloom Pyramid
        if postfx_base[7] > 0.005 {
            {
                let mut pre_pass = post_enc.begin_render_pass(&wgpu::RenderPassDescriptor {
                    label: Some("bloom-prefilter"),
                    color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                        view: &bloom_views[0],
                        resolve_target: None,
                        ops: wgpu::Operations {
                            load: wgpu::LoadOp::Clear(wgpu::Color::BLACK),
                            store: wgpu::StoreOp::Store,
                        },
                    })],
                    depth_stencil_attachment: None,
                    timestamp_writes: None,
                    occlusion_query_set: None,
                });
                pre_pass.set_pipeline(&shared.bloom_prefilter_pipeline);
                pre_pass.set_bind_group(0, &bloom_prefilter_bgs[ping], &[]);
                pre_pass.draw(0..3, 0..1);
            }
            for k in 0..4 {
                let mut dpass = post_enc.begin_render_pass(&wgpu::RenderPassDescriptor {
                    label: Some("bloom-down"),
                    color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                        view: &bloom_views[k + 1],
                        resolve_target: None,
                        ops: wgpu::Operations {
                            load: wgpu::LoadOp::Clear(wgpu::Color::BLACK),
                            store: wgpu::StoreOp::Store,
                        },
                    })],
                    depth_stencil_attachment: None,
                    timestamp_writes: None,
                    occlusion_query_set: None,
                });
                dpass.set_pipeline(&shared.bloom_downsample_pipeline);
                dpass.set_bind_group(0, &bloom_down_bgs[k], &[]);
                dpass.draw(0..3, 0..1);
            }
            for u in 0..4 {
                let dst_idx = 3 - u;
                let mut upass = post_enc.begin_render_pass(&wgpu::RenderPassDescriptor {
                    label: Some("bloom-up"),
                    color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                        view: &bloom_views[dst_idx],
                        resolve_target: None,
                        ops: wgpu::Operations {
                            load: wgpu::LoadOp::Load,
                            store: wgpu::StoreOp::Store,
                        },
                    })],
                    depth_stencil_attachment: None,
                    timestamp_writes: None,
                    occlusion_query_set: None,
                });
                upass.set_pipeline(&shared.bloom_upsample_pipeline);
                upass.set_bind_group(0, &bloom_up_bgs[u], &[]);
                upass.draw(0..3, 0..1);
            }
        }

        // Stage 5C: Post-FX into 16-bit float `hdr_capture_view`
        {
            let mut ppass = post_enc.begin_render_pass(&wgpu::RenderPassDescriptor {
                label: Some("postfx-hdr16"),
                color_attachments: &[Some(wgpu::RenderPassColorAttachment {
                    view: &hdr_capture_view,
                    resolve_target: None,
                    ops: wgpu::Operations {
                        load: wgpu::LoadOp::Clear(wgpu::Color::BLACK),
                        store: wgpu::StoreOp::Store,
                    },
                })],
                depth_stencil_attachment: None,
                timestamp_writes: None,
                occlusion_query_set: None,
            });
            ppass.set_pipeline(&shared.postfx_hdr16_pipeline);
            ppass.set_bind_group(0, &postfx_bgs[ping], &[]);
            ppass.draw(0..3, 0..1);
        }

        // Stage 5D: Non-atomic `u32`-pair `I420P10` (`yuv420p10le`) compute pack + DMA to staging
        {
            let pair_cols = width / 4;
            let ch = height / 2;
            let mut pack_pass = post_enc.begin_compute_pass(&wgpu::ComputePassDescriptor {
                label: Some("pack-i420p10"),
                timestamp_writes: None,
            });
            pack_pass.set_pipeline(&shared.pack_pipeline);
            pack_pass.set_bind_group(0, &pack_bg, &[]);
            pack_pass.dispatch_workgroups(pair_cols.div_ceil(8), ch.div_ceil(8), 1);
        }
        post_enc.copy_buffer_to_buffer(
            &i420_storage_buf,
            0,
            &staging_bufs[cur_slot],
            0,
            i420p10_bytes,
        );
        let post_sub = queue.submit([post_enc.finish()]);
        if let Some((prev_slot, prev_sub)) = prev_pending {
            harvest_staging_frame(
                device,
                &staging_bufs[prev_slot],
                prev_sub,
                i420p10_bytes,
                &mut writer,
            )?;
        }
        pending_staging = Some((cur_slot, post_sub));

        let done = local_idx + 1;
        if done == 1 || done % 30 == 0 || done == cfg.frame_count {
            let elapsed = start_instant.elapsed().as_secs_f64().max(1e-3);
            let render_fps = (done as f64) / elapsed;
            let eta = ((cfg.frame_count - done) as f64) / render_fps.max(1e-3);
            eprintln!(
                "  [rust-wgpu] frame {}/{} (global #{}) — {:.2} fps, elapsed {:.1}s, ETA {:.1}s",
                done, cfg.frame_count, step_index, render_fps, elapsed, eta
            );
        }
    }

    if let Some((last_slot, last_sub)) = pending_staging.take() {
        harvest_staging_frame(
            device,
            &staging_bufs[last_slot],
            last_sub,
            i420p10_bytes,
            &mut writer,
        )?;
    }

    writer.finish()?;
    let total_sec = start_instant.elapsed().as_secs_f64();
    eprintln!(
        "✓ Native Rust GPU render finished: {} frames ({}x{} @ {}fps) in {:.2}s ({:.2} fps avg)",
        cfg.frame_count,
        width,
        height,
        cfg.fps,
        total_sec,
        (cfg.frame_count as f64) / total_sec.max(1e-3)
    );
    Ok(())
}

fn harvest_staging_frame(
    device: &wgpu::Device,
    staging_buf: &wgpu::Buffer,
    sub_idx: wgpu::SubmissionIndex,
    byte_len: u64,
    writer: &mut FrameOutputSink,
) -> Result<(), String> {
    device.poll(wgpu::Maintain::WaitForSubmissionIndex(sub_idx));
    let slice = staging_buf.slice(0..byte_len);
    let (tx, rx) = mpsc::channel();
    slice.map_async(wgpu::MapMode::Read, move |res| {
        let _ = tx.send(res);
    });
    device.poll(wgpu::Maintain::Wait);
    rx.recv()
        .map_err(|e| format!("GPU staging map channel closed: {e}"))?
        .map_err(|e| format!("GPU staging buffer map_async failed: {e}"))?;

    let mut frame_vec = writer.checkout_buffer(byte_len as usize);
    {
        let mapped = slice.get_mapped_range();
        frame_vec.copy_from_slice(&mapped);
    }
    staging_buf.unmap();
    writer.send_frame(frame_vec)
}

/// Concurrent frame writer feeding either `ffmpeg hevc_videotoolbox` or `--raw-stdout`
/// using a bounded recycled 3-buffer pool (zero per-frame 90 MB heap allocations!).
struct FrameOutputSink {
    frame_tx: Option<SyncSender<Vec<u8>>>,
    recycle_rx: mpsc::Receiver<Vec<u8>>,
    join_handle: Option<JoinHandle<Result<(), String>>>,
    ffmpeg_child: Option<Child>,
}

impl FrameOutputSink {
    fn spawn(
        cfg: &RenderConfig,
        width: u32,
        height: u32,
        frame_bytes: usize,
    ) -> Result<Self, String> {
        let (frame_tx, frame_rx) = mpsc::sync_channel::<Vec<u8>>(2);
        let (recycle_tx, recycle_rx) = mpsc::channel::<Vec<u8>>();
        for _ in 0..3 {
            let _ = recycle_tx.send(vec![0u8; frame_bytes]);
        }

        if cfg.raw_stdout {
            let handle = thread::spawn(move || -> Result<(), String> {
                let stdout = std::io::stdout();
                let mut out = stdout.lock();
                while let Ok(buf) = frame_rx.recv() {
                    out.write_all(&buf)
                        .map_err(|e| format!("Failed writing raw yuv420p10le to stdout: {e}"))?;
                    let _ = recycle_tx.send(buf);
                }
                out.flush()
                    .map_err(|e| format!("Failed flushing stdout: {e}"))?;
                Ok(())
            });
            return Ok(Self {
                frame_tx: Some(frame_tx),
                recycle_rx,
                join_handle: Some(handle),
                ffmpeg_child: None,
            });
        }

        let out_path = cfg
            .out_path
            .as_ref()
            .ok_or_else(|| "Either --out <file> or --raw-stdout must be provided".to_string())?;
        if let Some(parent) = out_path.parent() {
            if !parent.as_os_str().is_empty() {
                std::fs::create_dir_all(parent)
                    .map_err(|e| format!("Failed creating output dir {}: {e}", parent.display()))?;
            }
        }

        let ff_args = build_ffmpeg_pipe_args(cfg, width, height, out_path);
        let mut child = Command::new("ffmpeg")
            .args(&ff_args)
            .stdin(Stdio::piped())
            .stdout(Stdio::null())
            .stderr(Stdio::inherit())
            .spawn()
            .map_err(|e| format!("Failed to spawn ffmpeg: {e}"))?;

        let mut ff_stdin = child
            .stdin
            .take()
            .ok_or_else(|| "Failed to open ffmpeg stdin pipe".to_string())?;

        let handle = thread::spawn(move || -> Result<(), String> {
            while let Ok(buf) = frame_rx.recv() {
                ff_stdin
                    .write_all(&buf)
                    .map_err(|e| format!("Failed writing frame to ffmpeg stdin: {e}"))?;
                let _ = recycle_tx.send(buf);
            }
            ff_stdin
                .flush()
                .map_err(|e| format!("Failed flushing ffmpeg stdin: {e}"))?;
            drop(ff_stdin);
            Ok(())
        });

        Ok(Self {
            frame_tx: Some(frame_tx),
            recycle_rx,
            join_handle: Some(handle),
            ffmpeg_child: Some(child),
        })
    }

    fn checkout_buffer(&self, byte_len: usize) -> Vec<u8> {
        self.recycle_rx
            .try_recv()
            .unwrap_or_else(|_| vec![0u8; byte_len])
    }

    fn send_frame(&mut self, buf: Vec<u8>) -> Result<(), String> {
        self.frame_tx
            .as_ref()
            .ok_or_else(|| "Frame sink already closed".to_string())?
            .send(buf)
            .map_err(|_| "Encoder writer thread terminated early (check ffmpeg output)".to_string())
    }

    fn finish(mut self) -> Result<(), String> {
        drop(self.frame_tx.take());
        if let Some(h) = self.join_handle.take() {
            h.join()
                .map_err(|_| "Encoder writer thread panicked".to_string())??;
        }
        if let Some(mut child) = self.ffmpeg_child.take() {
            let status = child
                .wait()
                .map_err(|e| format!("Failed waiting for ffmpeg: {e}"))?;
            if !status.success() {
                return Err(format!("ffmpeg exited with status {status}"));
            }
        }
        Ok(())
    }
}

fn build_ffmpeg_pipe_args(
    cfg: &RenderConfig,
    width: u32,
    height: u32,
    out_path: &PathBuf,
) -> Vec<String> {
    let fps_str = cfg.fps.to_string();
    let size_str = format!("{width}x{height}");
    let use_10bit = cfg.hdr || cfg.bit_depth >= 10;
    let max_rate = (cfg.bitrate_mbps + 8).max(((cfg.bitrate_mbps as f64) * 1.22).round() as u32);
    let buf_size = (cfg.bitrate_mbps + 16).max(((cfg.bitrate_mbps as f64) * 1.65).round() as u32);
    let gop_frames = if cfg.intra_fast {
        15
    } else {
        (cfg.fps * 5).max(60)
    };

    let (primaries, trc, space) = if cfg.hdr {
        ("bt2020", "arib-std-b67", "bt2020nc")
    } else {
        ("bt709", "bt709", "bt709")
    };

    let mut args = vec![
        "-y".into(),
        "-loglevel".into(),
        "warning".into(),
        "-f".into(),
        "rawvideo".into(),
        "-pix_fmt".into(),
        "yuv420p10le".into(),
        "-color_range".into(),
        "tv".into(),
        "-color_primaries".into(),
        primaries.into(),
        "-color_trc".into(),
        trc.into(),
        "-colorspace".into(),
        space.into(),
        "-s".into(),
        size_str,
        "-r".into(),
        fps_str.clone(),
        "-i".into(),
        "pipe:0".into(),
    ];

    if let Some(wav) = &cfg.audio_wav {
        args.extend([
            "-stream_loop".into(),
            "-1".into(),
            "-i".into(),
            wav.to_string_lossy().into_owned(),
            "-map".into(),
            "0:v:0".into(),
            "-map".into(),
            "1:a:0".into(),
        ]);
    }

    // Exact rational frame PTS + hardware VideoToolbox Main10 / Main HEVC encode
    let out_fmt = if use_10bit && !cfg.intra_fast {
        "p010le"
    } else {
        "yuv420p"
    };
    let vf = format!(
        "settb=1/{},setpts=N,format={},setparams=range=tv:color_primaries={}:color_trc={}:colorspace={}",
        cfg.fps, out_fmt, primaries, trc, space
    );
    args.extend([
        "-vf".into(),
        vf,
        "-fps_mode".into(),
        "cfr".into(),
        "-r".into(),
        fps_str,
        "-c:v".into(),
        "hevc_videotoolbox".into(),
    ]);

    if use_10bit && !cfg.intra_fast {
        args.extend(["-profile:v".into(), "main10".into()]);
    }
    args.extend([
        "-bf".into(),
        if cfg.intra_fast { "0".into() } else { "2".into() },
        "-b:v".into(),
        format!("{}M", cfg.bitrate_mbps),
        "-maxrate".into(),
        format!("{max_rate}M"),
        "-bufsize".into(),
        format!("{buf_size}M"),
        "-g".into(),
        gop_frames.to_string(),
        "-tag:v".into(),
        "hvc1".into(),
        "-color_range".into(),
        "tv".into(),
        "-color_primaries".into(),
        primaries.into(),
        "-color_trc".into(),
        trc.into(),
        "-colorspace".into(),
        space.into(),
    ]);

    if cfg.audio_wav.is_some() {
        let dur_sec = (cfg.frame_count as f64) / (cfg.fps.max(1) as f64);
        args.extend([
            "-c:a".into(),
            "aac".into(),
            "-b:a".into(),
            "192k".into(),
            "-t".into(),
            format!("{dur_sec:.6}"),
        ]);
    }

    args.extend([
        "-movflags".into(),
        "+faststart".into(),
        out_path.to_string_lossy().into_owned(),
    ]);
    args
}

fn compile_wgsl(
    device: &wgpu::Device,
    label: &str,
    code: &str,
) -> Result<wgpu::ShaderModule, String> {
    device.push_error_scope(wgpu::ErrorFilter::Validation);
    let module = device.create_shader_module(wgpu::ShaderModuleDescriptor {
        label: Some(label),
        source: wgpu::ShaderSource::Wgsl(code.into()),
    });
    if let Some(err) = pollster::block_on(device.pop_error_scope()) {
        return Err(format!("WGSL compilation error in '{label}':\n{err}"));
    }
    Ok(module)
}

fn create_2d_tex(
    device: &wgpu::Device,
    label: &str,
    width: u32,
    height: u32,
    mip_level_count: u32,
    sample_count: u32,
    format: wgpu::TextureFormat,
    usage: wgpu::TextureUsages,
) -> wgpu::Texture {
    device.create_texture(&wgpu::TextureDescriptor {
        label: Some(label),
        size: wgpu::Extent3d {
            width,
            height,
            depth_or_array_layers: 1,
        },
        mip_level_count,
        sample_count,
        dimension: wgpu::TextureDimension::D2,
        format,
        usage,
        view_formats: &[],
    })
}

fn postfx_bg(
    device: &wgpu::Device,
    layout: &wgpu::BindGroupLayout,
    sampler: &wgpu::Sampler,
    tex1: &wgpu::TextureView,
    tex2: &wgpu::TextureView,
    uniform_buf: &wgpu::Buffer,
) -> wgpu::BindGroup {
    device.create_bind_group(&wgpu::BindGroupDescriptor {
        label: Some("postfx-bg"),
        layout,
        entries: &[
            wgpu::BindGroupEntry {
                binding: 0,
                resource: wgpu::BindingResource::Sampler(sampler),
            },
            wgpu::BindGroupEntry {
                binding: 1,
                resource: wgpu::BindingResource::TextureView(tex1),
            },
            wgpu::BindGroupEntry {
                binding: 2,
                resource: wgpu::BindingResource::TextureView(tex2),
            },
            wgpu::BindGroupEntry {
                binding: 3,
                resource: uniform_buf.as_entire_binding(),
            },
        ],
    })
}

#[allow(clippy::too_many_arguments)]
fn fullscreen_pipeline(
    device: &wgpu::Device,
    label: &str,
    layout: &wgpu::PipelineLayout,
    module: &wgpu::ShaderModule,
    vs_entry: &str,
    fs_entry: &str,
    format: wgpu::TextureFormat,
    blend: Option<wgpu::BlendState>,
) -> wgpu::RenderPipeline {
    device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
        label: Some(label),
        layout: Some(layout),
        vertex: wgpu::VertexState {
            module,
            entry_point: Some(vs_entry),
            compilation_options: wgpu::PipelineCompilationOptions::default(),
            buffers: &[],
        },
        fragment: Some(wgpu::FragmentState {
            module,
            entry_point: Some(fs_entry),
            compilation_options: wgpu::PipelineCompilationOptions::default(),
            targets: &[Some(wgpu::ColorTargetState {
                format,
                blend,
                write_mask: wgpu::ColorWrites::ALL,
            })],
        }),
        primitive: wgpu::PrimitiveState {
            topology: wgpu::PrimitiveTopology::TriangleList,
            ..Default::default()
        },
        depth_stencil: None,
        multisample: wgpu::MultisampleState::default(),
        multiview: None,
        cache: None,
    })
}

fn uniform_entry(binding: u32, visibility: wgpu::ShaderStages) -> wgpu::BindGroupLayoutEntry {
    wgpu::BindGroupLayoutEntry {
        binding,
        visibility,
        ty: wgpu::BindingType::Buffer {
            ty: wgpu::BufferBindingType::Uniform,
            has_dynamic_offset: false,
            min_binding_size: None,
        },
        count: None,
    }
}

fn storage_entry(
    binding: u32,
    visibility: wgpu::ShaderStages,
    read_only: bool,
) -> wgpu::BindGroupLayoutEntry {
    wgpu::BindGroupLayoutEntry {
        binding,
        visibility,
        ty: wgpu::BindingType::Buffer {
            ty: wgpu::BufferBindingType::Storage { read_only },
            has_dynamic_offset: false,
            min_binding_size: None,
        },
        count: None,
    }
}

fn sampler_entry(binding: u32, visibility: wgpu::ShaderStages) -> wgpu::BindGroupLayoutEntry {
    wgpu::BindGroupLayoutEntry {
        binding,
        visibility,
        ty: wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering),
        count: None,
    }
}

fn tex2d_entry(binding: u32, visibility: wgpu::ShaderStages) -> wgpu::BindGroupLayoutEntry {
    wgpu::BindGroupLayoutEntry {
        binding,
        visibility,
        ty: wgpu::BindingType::Texture {
            sample_type: wgpu::TextureSampleType::Float { filterable: true },
            view_dimension: wgpu::TextureViewDimension::D2,
            multisampled: false,
        },
        count: None,
    }
}

fn halton(index: usize, base: usize) -> f32 {
    let mut result = 0.0_f32;
    let mut f = 1.0_f32 / (base as f32);
    let mut i = index;
    while i > 0 {
        result += f * ((i % base) as f32);
        i /= base;
        f /= base as f32;
    }
    result
}
