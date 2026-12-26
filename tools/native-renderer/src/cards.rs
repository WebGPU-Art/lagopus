use std::fs;
use std::path::Path;
use std::sync::OnceLock;

use ab_glyph::{Font, FontVec, PxScale, ScaleFont};
use serde::Deserialize;
use wgpu::util::DeviceExt;

pub const LGPA_MAGIC: u32 = 0x4150_474c; // "LGPA" little-endian

#[derive(Debug, Clone)]
pub struct DecodedCardAtlas {
    pub width: u32,
    pub height: u32,
    pub layers: u32,
    pub rgba_data: Vec<u8>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CardDeckSpec {
    pub width: Option<u32>,
    pub height: Option<u32>,
    pub cards: Vec<CardSpec>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct CardSpec {
    pub theme: Option<String>,
    pub accent: Option<String>,
    pub eyebrow: Option<String>,
    pub act: Option<String>,
    pub tag_right: Option<String>,
    pub title: Option<String>,
    pub subtitle: Option<String>,
    pub tokens: Option<Vec<TokenEntry>>,
    pub formula_text: Option<String>,
    pub formula_caption: Option<String>,
    pub eq_cn: Option<String>,
    pub rows: Option<Vec<RowEntry>>,
    pub footer_left: Option<String>,
    pub footer_right: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(untagged)]
pub enum TokenEntry {
    Text(String),
    Detailed(TokenSpec),
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct TokenSpec {
    pub text: String,
    pub sub: Option<String>,
    pub color: Option<String>,
}

#[derive(Debug, Clone, Deserialize)]
#[serde(untagged)]
pub enum RowEntry {
    Pair(Vec<String>),
    Detailed(RowSpec),
}

#[derive(Debug, Clone, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct RowSpec {
    pub badge: Option<String>,
    pub heading: Option<String>,
    pub body: Option<String>,
    pub meta: Option<String>,
    pub accent: Option<String>,
}

#[derive(Clone, Copy)]
struct CardTheme {
    bg_top: [u8; 4],
    bg_bottom: [u8; 4],
    border: [u8; 4],
    header_alpha: u8,
    panel_bg: [u8; 4],
    panel_border: [u8; 4],
    row_bg: [u8; 4],
    row_border: [u8; 4],
    text_primary: [u8; 4],
    text_secondary: [u8; 4],
    text_muted: [u8; 4],
    accent_default: [u8; 4],
    ruling_alpha: u8,
    is_blueprint: bool,
    is_dark: bool,
}

fn resolve_theme(name: Option<&str>) -> CardTheme {
    match name.unwrap_or("light-card") {
        "paper" => CardTheme {
            bg_top: [250, 247, 239, 255],
            bg_bottom: [244, 239, 228, 255],
            border: [198, 190, 173, 255],
            header_alpha: 22,
            panel_bg: [255, 253, 248, 255],
            panel_border: [188, 196, 209, 255],
            row_bg: [243, 239, 229, 255],
            row_border: [214, 208, 194, 255],
            text_primary: [18, 24, 38, 255],
            text_secondary: [55, 65, 81, 255],
            text_muted: [107, 114, 128, 255],
            accent_default: [37, 99, 235, 255],
            ruling_alpha: 18,
            is_blueprint: false,
            is_dark: false,
        },
        "glass-dark" => CardTheme {
            bg_top: [17, 25, 40, 214],
            bg_bottom: [11, 17, 30, 226],
            border: [148, 163, 184, 115],
            header_alpha: 34,
            panel_bg: [30, 41, 59, 196],
            panel_border: [100, 116, 139, 120],
            row_bg: [23, 33, 50, 186],
            row_border: [71, 85, 105, 115],
            text_primary: [241, 245, 249, 255],
            text_secondary: [203, 213, 225, 255],
            text_muted: [148, 163, 184, 255],
            accent_default: [56, 189, 248, 255],
            ruling_alpha: 0,
            is_blueprint: false,
            is_dark: true,
        },
        "blueprint" => CardTheme {
            bg_top: [12, 31, 58, 248],
            bg_bottom: [9, 23, 44, 252],
            border: [56, 189, 248, 180],
            header_alpha: 42,
            panel_bg: [15, 39, 71, 235],
            panel_border: [56, 189, 248, 120],
            row_bg: [14, 35, 64, 228],
            row_border: [30, 64, 110, 190],
            text_primary: [236, 254, 255, 255],
            text_secondary: [186, 230, 253, 255],
            text_muted: [125, 211, 252, 210],
            accent_default: [56, 189, 248, 255],
            ruling_alpha: 22,
            is_blueprint: true,
            is_dark: true,
        },
        _ => CardTheme {
            bg_top: [252, 253, 255, 255],
            bg_bottom: [241, 245, 251, 255],
            border: [203, 213, 225, 255],
            header_alpha: 22,
            panel_bg: [255, 255, 255, 255],
            panel_border: [214, 222, 235, 255],
            row_bg: [246, 248, 252, 255],
            row_border: [220, 227, 238, 255],
            text_primary: [15, 23, 42, 255],
            text_secondary: [71, 85, 105, 255],
            text_muted: [100, 116, 139, 255],
            accent_default: [37, 99, 235, 255],
            ruling_alpha: 0,
            is_blueprint: false,
            is_dark: false,
        },
    }
}

pub fn parse_hex_color_rgba(hex: Option<&str>, fallback: [u8; 4]) -> [u8; 4] {
    let Some(raw) = hex else {
        return fallback;
    };
    let s = raw.trim().trim_start_matches('#');
    if s.len() == 6 {
        if let Ok(v) = u32::from_str_radix(s, 16) {
            return [
                ((v >> 16) & 0xff) as u8,
                ((v >> 8) & 0xff) as u8,
                (v & 0xff) as u8,
                255,
            ];
        }
    } else if s.len() == 8 {
        if let Ok(v) = u32::from_str_radix(s, 16) {
            return [
                ((v >> 24) & 0xff) as u8,
                ((v >> 16) & 0xff) as u8,
                ((v >> 8) & 0xff) as u8,
                (v & 0xff) as u8,
            ];
        }
    }
    fallback
}

pub fn infer_token_accent_rgba(token_text: &str, fallback: [u8; 4]) -> [u8; 4] {
    match token_text.trim().chars().next().unwrap_or(' ') {
        'R' | 'r' => [225, 29, 72, 255],
        'L' | 'l' => [234, 88, 12, 255],
        'U' | 'u' => [202, 138, 4, 255],
        'D' | 'd' => [100, 116, 139, 255],
        'F' | 'f' => [22, 163, 74, 255],
        'B' | 'b' => [37, 99, 235, 255],
        'M' | 'E' | 'S' => [147, 51, 234, 255],
        _ => fallback,
    }
}

pub fn compute_card_token_uv_rect(index: usize, count: usize, has_caption: bool) -> [f32; 4] {
    let n = (count.max(1)) as f32;
    let pad_u = 60.0 / 1408.0;
    let gap_u = (18.0 / 1408.0_f32).min(0.22 / n);
    let avail_u = 1.0 - 2.0 * pad_u - gap_u * (n - 1.0);
    let pill_w = (136.0 / 1408.0_f32).min(avail_u / n);
    let total_w = pill_w * n + gap_u * (n - 1.0);
    let start_u = 0.5 - total_w * 0.5;
    let u0 = start_u + (index as f32) * (pill_w + gap_u);
    let v0 = if has_caption { 194.0 / 896.0 } else { 208.0 / 896.0 };
    let v1 = if has_caption { 302.0 / 896.0 } else { 326.0 / 896.0 };
    [u0, v0, u0 + pill_w, v1]
}

pub fn compute_card_row_uv_rect(index: usize, count: usize) -> [f32; 4] {
    let n = (count.max(1)) as f32;
    let top_v = 374.0 / 896.0;
    let bot_v = 846.0 / 896.0;
    let gap_v = 14.0 / 896.0;
    let row_h = (bot_v - top_v - gap_v * (n - 1.0)) / n;
    let v0 = top_v + (index as f32) * (row_h + gap_v);
    [36.0 / 1408.0, v0, 1.0 - 36.0 / 1408.0, v0 + row_h]
}

#[derive(Clone, Copy)]
enum FontRole {
    CjkSansBold,
    CjkSansRegular,
    MonoBold,
    SerifMath,
}

struct FontStack {
    cjk_bold: Vec<FontVec>,
    cjk_reg: Vec<FontVec>,
    mono: Vec<FontVec>,
    serif: Vec<FontVec>,
}

impl FontStack {
    fn load_system() -> Self {
        fn try_load_candidates(candidates: &[(&str, u32)]) -> Vec<FontVec> {
            let mut out = Vec::new();
            for &(path, face_idx) in candidates {
                let p = Path::new(path);
                if !p.is_file() {
                    continue;
                }
                if let Ok(bytes) = fs::read(p) {
                    if let Ok(font) = FontVec::try_from_vec_and_index(bytes.clone(), face_idx) {
                        out.push(font);
                    } else if face_idx != 0 {
                        if let Ok(font0) = FontVec::try_from_vec_and_index(bytes, 0) {
                            out.push(font0);
                        }
                    }
                }
            }
            out
        }

        let cjk_bold = try_load_candidates(&[
            ("/System/Library/Fonts/Hiragino Sans GB.ttc", 1),
            ("/System/Library/Fonts/Hiragino Sans GB.ttc", 0),
            ("/System/Library/Fonts/STHeiti Medium.ttc", 0),
            ("/System/Library/Fonts/SFNS.ttf", 0),
            ("/System/Library/Fonts/HelveticaNeue.ttc", 1),
            ("/usr/share/fonts/opentype/noto/NotoSansCJK-Bold.ttc", 0),
            ("/usr/share/fonts/truetype/noto/NotoSansCJK-Bold.ttc", 0),
            ("/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc", 0),
            ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 0),
            ("/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf", 0),
            ("C:\\Windows\\Fonts\\msyhbd.ttc", 0),
            ("C:\\Windows\\Fonts\\segoeui.ttf", 0),
        ]);

        let cjk_reg = try_load_candidates(&[
            ("/System/Library/Fonts/Hiragino Sans GB.ttc", 0),
            ("/System/Library/Fonts/STHeiti Light.ttc", 0),
            ("/System/Library/Fonts/SFNS.ttf", 0),
            ("/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc", 0),
            ("/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc", 0),
            ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 0),
            ("/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf", 0),
            ("C:\\Windows\\Fonts\\msyh.ttc", 0),
        ]);

        let mono = try_load_candidates(&[
            ("/System/Library/Fonts/Menlo.ttc", 1),
            ("/System/Library/Fonts/SFNSMono.ttf", 0),
            ("/System/Library/Fonts/Menlo.ttc", 0),
            ("/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf", 0),
            ("/usr/share/fonts/truetype/liberation/LiberationMono-Bold.ttf", 0),
            ("C:\\Windows\\Fonts\\consolab.ttf", 0),
        ]);

        let serif = try_load_candidates(&[
            ("/System/Library/Fonts/Supplemental/Times New Roman Bold.ttf", 0),
            ("/System/Library/Fonts/Times.ttc", 1),
            ("/System/Library/Fonts/Times.ttc", 0),
            ("/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf", 0),
            ("C:\\Windows\\Fonts\\timesbd.ttf", 0),
        ]);

        Self {
            cjk_bold,
            cjk_reg,
            mono,
            serif,
        }
    }

    fn resolve_font_for_char(&self, role: FontRole, ch: char) -> Option<&FontVec> {
        let groups: [&[FontVec]; 4] = match role {
            FontRole::CjkSansBold => [&self.cjk_bold, &self.cjk_reg, &self.mono, &self.serif],
            FontRole::CjkSansRegular => [&self.cjk_reg, &self.cjk_bold, &self.mono, &self.serif],
            FontRole::MonoBold => [&self.mono, &self.cjk_bold, &self.cjk_reg, &self.serif],
            FontRole::SerifMath => [&self.serif, &self.cjk_bold, &self.mono, &self.cjk_reg],
        };
        for grp in groups {
            for font in grp {
                if font.glyph_id(ch).0 != 0 {
                    return Some(font);
                }
            }
        }
        None
    }
}

fn global_font_stack() -> &'static FontStack {
    static STACK: OnceLock<FontStack> = OnceLock::new();
    STACK.get_or_init(FontStack::load_system)
}

struct RgbaCanvas {
    width: u32,
    height: u32,
    pixels: Vec<u8>,
}

impl RgbaCanvas {
    fn new(width: u32, height: u32) -> Self {
        Self {
            width,
            height,
            pixels: vec![0u8; (width as usize) * (height as usize) * 4],
        }
    }

    #[inline]
    fn blend_pixel(&mut self, x: i32, y: i32, src: [u8; 4], cov: f32) {
        if x < 0 || y < 0 || x >= self.width as i32 || y >= self.height as i32 {
            return;
        }
        let sa = (src[3] as f32 / 255.0) * cov.clamp(0.0, 1.0);
        if sa <= 1.0 / 512.0 {
            return;
        }
        let idx = ((y as usize) * (self.width as usize) + (x as usize)) * 4;
        let da = self.pixels[idx + 3] as f32 / 255.0;
        let out_a = sa + da * (1.0 - sa);
        if out_a <= 1e-5 {
            return;
        }
        let sr = src[0] as f32;
        let sg = src[1] as f32;
        let sb = src[2] as f32;
        let dr = self.pixels[idx] as f32;
        let dg = self.pixels[idx + 1] as f32;
        let db = self.pixels[idx + 2] as f32;

        let inv_out = 1.0 / out_a;
        self.pixels[idx] = ((sr * sa + dr * da * (1.0 - sa)) * inv_out)
            .round()
            .clamp(0.0, 255.0) as u8;
        self.pixels[idx + 1] = ((sg * sa + dg * da * (1.0 - sa)) * inv_out)
            .round()
            .clamp(0.0, 255.0) as u8;
        self.pixels[idx + 2] = ((sb * sa + db * da * (1.0 - sa)) * inv_out)
            .round()
            .clamp(0.0, 255.0) as u8;
        self.pixels[idx + 3] = (out_a * 255.0).round().clamp(0.0, 255.0) as u8;
    }

    fn fill_vertical_gradient(&mut self, top: [u8; 4], bottom: [u8; 4]) {
        let h_denom = (self.height.saturating_sub(1)).max(1) as f32;
        for y in 0..self.height {
            let t = (y as f32) / h_denom;
            let c = [
                (top[0] as f32 + (bottom[0] as f32 - top[0] as f32) * t).round() as u8,
                (top[1] as f32 + (bottom[1] as f32 - top[1] as f32) * t).round() as u8,
                (top[2] as f32 + (bottom[2] as f32 - top[2] as f32) * t).round() as u8,
                (top[3] as f32 + (bottom[3] as f32 - top[3] as f32) * t).round() as u8,
            ];
            let row_off = (y as usize) * (self.width as usize) * 4;
            for x in 0..(self.width as usize) {
                let p = row_off + x * 4;
                self.pixels[p..p + 4].copy_from_slice(&c);
            }
        }
    }

    fn fill_round_rect(&mut self, x: f32, y: f32, w: f32, h: f32, radius: f32, color: [u8; 4]) {
        if w <= 0.0 || h <= 0.0 || color[3] == 0 {
            return;
        }
        let r = radius.clamp(0.0, 0.5 * w.min(h));
        let cx = x + w * 0.5;
        let cy = y + h * 0.5;
        let hx = w * 0.5 - r;
        let hy = h * 0.5 - r;

        let min_x = (x.floor() as i32 - 1).max(0);
        let max_x = ((x + w).ceil() as i32 + 1).min(self.width as i32 - 1);
        let min_y = (y.floor() as i32 - 1).max(0);
        let max_y = ((y + h).ceil() as i32 + 1).min(self.height as i32 - 1);

        for py in min_y..=max_y {
            let dy = ((py as f32 + 0.5) - cy).abs() - hy;
            for px in min_x..=max_x {
                let dx = ((px as f32 + 0.5) - cx).abs() - hx;
                let outside = (dx.max(0.0).hypot(dy.max(0.0))) + dx.max(dy).min(0.0) - r;
                let cov = (0.5 - outside).clamp(0.0, 1.0);
                if cov > 0.0 {
                    self.blend_pixel(px, py, color, cov);
                }
            }
        }
    }

    fn stroke_round_rect(
        &mut self,
        x: f32,
        y: f32,
        w: f32,
        h: f32,
        radius: f32,
        line_width: f32,
        color: [u8; 4],
    ) {
        if w <= 0.0 || h <= 0.0 || line_width <= 0.0 || color[3] == 0 {
            return;
        }
        let r = radius.clamp(0.0, 0.5 * w.min(h));
        let cx = x + w * 0.5;
        let cy = y + h * 0.5;
        let hx = w * 0.5 - r;
        let hy = h * 0.5 - r;
        let half_lw = line_width * 0.5;

        let pad = (half_lw.ceil() as i32) + 2;
        let min_x = (x.floor() as i32 - pad).max(0);
        let max_x = ((x + w).ceil() as i32 + pad).min(self.width as i32 - 1);
        let min_y = (y.floor() as i32 - pad).max(0);
        let max_y = ((y + h).ceil() as i32 + pad).min(self.height as i32 - 1);

        for py in min_y..=max_y {
            let dy = ((py as f32 + 0.5) - cy).abs() - hy;
            for px in min_x..=max_x {
                let dx = ((px as f32 + 0.5) - cx).abs() - hx;
                let sd = (dx.max(0.0).hypot(dy.max(0.0))) + dx.max(dy).min(0.0) - r;
                let stroke_d = sd.abs() - half_lw;
                let cov = (0.5 - stroke_d).clamp(0.0, 1.0);
                if cov > 0.0 {
                    self.blend_pixel(px, py, color, cov);
                }
            }
        }
    }

    fn fill_circle(&mut self, cx: f32, cy: f32, r: f32, color: [u8; 4]) {
        let min_x = ((cx - r).floor() as i32 - 1).max(0);
        let max_x = ((cx + r).ceil() as i32 + 1).min(self.width as i32 - 1);
        let min_y = ((cy - r).floor() as i32 - 1).max(0);
        let max_y = ((cy + r).ceil() as i32 + 1).min(self.height as i32 - 1);
        for py in min_y..=max_y {
            let dy = (py as f32 + 0.5) - cy;
            for px in min_x..=max_x {
                let dx = (px as f32 + 0.5) - cx;
                let d = dx.hypot(dy) - r;
                let cov = (0.5 - d).clamp(0.0, 1.0);
                if cov > 0.0 {
                    self.blend_pixel(px, py, color, cov);
                }
            }
        }
    }

    fn measure_text(&self, fonts: &FontStack, role: FontRole, px_size: f32, text: &str) -> f32 {
        let scale = PxScale::from(px_size);
        let mut width = 0.0_f32;
        for ch in text.chars() {
            if ch == ' ' {
                width += px_size * 0.34;
                continue;
            }
            if let Some(font) = fonts.resolve_font_for_char(role, ch) {
                let scaled = font.as_scaled(scale);
                let gid = scaled.glyph_id(ch);
                width += scaled.h_advance(gid);
            } else {
                width += if ch.is_ascii() {
                    px_size * 0.58
                } else {
                    px_size * 0.96
                };
            }
        }
        width
    }

    /// Fallback geometric glyph stamp used only on minimal headless CI runners with zero `.ttf` fonts.
    fn stamp_fallback_glyph(&mut self, x: f32, baseline_y: f32, px_size: f32, ch: char, color: [u8; 4]) {
        if ch.is_whitespace() {
            return;
        }
        let gw = if ch.is_ascii() { px_size * 0.48 } else { px_size * 0.82 };
        let gh = px_size * 0.72;
        let gx = x + px_size * 0.05;
        let gy = baseline_y - gh;
        let stroke = (px_size * 0.09).max(1.5);
        self.stroke_round_rect(gx, gy, gw, gh, stroke * 0.8, stroke, color);
        let code = ch as u32;
        if (code & 1) != 0 {
            self.fill_round_rect(gx + stroke, gy + gh * 0.45, gw - 2.0 * stroke, stroke, 1.0, color);
        }
        if (code & 2) != 0 {
            self.fill_round_rect(gx + gw * 0.45, gy + stroke, stroke, gh - 2.0 * stroke, 1.0, color);
        }
    }

    fn draw_text(
        &mut self,
        fonts: &FontStack,
        role: FontRole,
        px_size: f32,
        x: f32,
        baseline_y: f32,
        align: TextAlign,
        color: [u8; 4],
        text: &str,
    ) {
        if text.is_empty() || color[3] == 0 {
            return;
        }
        let total_w = self.measure_text(fonts, role, px_size, text);
        let mut pen_x = match align {
            TextAlign::Left => x,
            TextAlign::Center => x - total_w * 0.5,
            TextAlign::Right => x - total_w,
        };
        let scale = PxScale::from(px_size);

        for ch in text.chars() {
            if ch == ' ' {
                pen_x += px_size * 0.34;
                continue;
            }
            if let Some(font) = fonts.resolve_font_for_char(role, ch) {
                let scaled = font.as_scaled(scale);
                let gid = scaled.glyph_id(ch);
                let glyph = gid.with_scale_and_position(scale, ab_glyph::point(pen_x, baseline_y));
                if let Some(outlined) = font.outline_glyph(glyph) {
                    let bounds = outlined.px_bounds();
                    let bx = bounds.min.x as i32;
                    let by = bounds.min.y as i32;
                    outlined.draw(|gx, gy, cov| {
                        self.blend_pixel(bx + gx as i32, by + gy as i32, color, cov);
                    });
                }
                pen_x += scaled.h_advance(gid);
            } else {
                self.stamp_fallback_glyph(pen_x, baseline_y, px_size, ch, color);
                pen_x += if ch.is_ascii() {
                    px_size * 0.58
                } else {
                    px_size * 0.96
                };
            }
        }
    }
}

#[derive(Clone, Copy)]
enum TextAlign {
    Left,
    Center,
    Right,
}

fn with_alpha(rgb: [u8; 4], alpha: u8) -> [u8; 4] {
    [rgb[0], rgb[1], rgb[2], alpha]
}

/// Renders a single declarative `CardSpec` into an RGBA8 buffer (`width * height * 4` bytes)
/// matching `renderSceneCardCanvas` in `runtime/scene-cards.mjs`.
pub fn render_card_spec_rgba(spec: &CardSpec, width: u32, height: u32) -> Vec<u8> {
    let mut canvas = RgbaCanvas::new(width, height);
    let fonts = global_font_stack();
    let wf = width as f32;
    let hf = height as f32;
    let sx = wf / 1408.0;
    let sy = hf / 896.0;
    let s = sx.min(sy);

    let theme = resolve_theme(spec.theme.as_deref());
    let accent = parse_hex_color_rgba(spec.accent.as_deref(), theme.accent_default);

    canvas.fill_vertical_gradient(theme.bg_top, theme.bg_bottom);

    // Optional ruling / blueprint grid
    if theme.ruling_alpha > 0 {
        let grid_col = if theme.is_blueprint {
            [56, 189, 248, theme.ruling_alpha]
        } else {
            [160, 150, 132, theme.ruling_alpha]
        };
        let step_y = (48.0 * sy).round().max(12.0) as i32;
        let mut y = (168.0 * sy).round() as i32;
        let max_y = (hf - 36.0 * sy).round() as i32;
        while y < max_y {
            canvas.fill_round_rect(40.0 * sx, y as f32, wf - 80.0 * sx, (1.5 * s).max(1.0), 0.5, grid_col);
            y += step_y;
        }
        if theme.is_blueprint {
            let step_x = (64.0 * sx).round().max(16.0) as i32;
            let mut x = (48.0 * sx).round() as i32;
            let max_x = (wf - 40.0 * sx).round() as i32;
            while x < max_x {
                canvas.fill_round_rect(
                    x as f32,
                    168.0 * sy,
                    (1.5 * s).max(1.0),
                    hf - 204.0 * sy,
                    0.5,
                    grid_col,
                );
                x += step_x;
            }
        }
    }

    // Outer rounded frame
    canvas.stroke_round_rect(
        12.0 * sx,
        12.0 * sy,
        wf - 24.0 * sx,
        hf - 24.0 * sy,
        28.0 * s,
        4.0 * s,
        theme.border,
    );

    // Header panel + left accent bar
    canvas.fill_round_rect(
        36.0 * sx,
        28.0 * sy,
        wf - 72.0 * sx,
        134.0 * sy,
        20.0 * s,
        with_alpha(accent, theme.header_alpha),
    );
    canvas.fill_round_rect(36.0 * sx, 28.0 * sy, 10.0 * sx, 134.0 * sy, 5.0 * s, accent);

    let eyebrow = spec
        .eyebrow
        .as_deref()
        .or(spec.act.as_deref())
        .unwrap_or("LAGOPUS SPATIAL CARD");
    canvas.draw_text(
        fonts,
        FontRole::CjkSansBold,
        24.0 * s,
        64.0 * sx,
        66.0 * sy,
        TextAlign::Left,
        accent,
        eyebrow,
    );

    if let Some(tag_r) = spec.tag_right.as_deref() {
        canvas.draw_text(
            fonts,
            FontRole::MonoBold,
            22.0 * s,
            wf - 62.0 * sx,
            66.0 * sy,
            TextAlign::Right,
            theme.text_muted,
            tag_r,
        );
    }

    if let Some(title) = spec.title.as_deref() {
        canvas.draw_text(
            fonts,
            FontRole::CjkSansBold,
            42.0 * s,
            64.0 * sx,
            124.0 * sy,
            TextAlign::Left,
            theme.text_primary,
            title,
        );
    }

    if let Some(sub) = spec.subtitle.as_deref() {
        canvas.draw_text(
            fonts,
            FontRole::CjkSansRegular,
            22.0 * s,
            64.0 * sx,
            152.0 * sy,
            TextAlign::Left,
            theme.text_secondary,
            sub,
        );
    }

    // Formula / Token Pill Band (`v in [178/896, 356/896]`)
    canvas.fill_round_rect(
        36.0 * sx,
        178.0 * sy,
        wf - 72.0 * sx,
        178.0 * sy,
        20.0 * s,
        theme.panel_bg,
    );
    canvas.stroke_round_rect(
        36.0 * sx,
        178.0 * sy,
        wf - 72.0 * sx,
        178.0 * sy,
        20.0 * s,
        2.5 * s,
        theme.panel_border,
    );

    let caption = spec
        .formula_caption
        .as_deref()
        .or(spec.eq_cn.as_deref())
        .unwrap_or("");
    let has_caption = !caption.is_empty();

    if let Some(tokens) = spec.tokens.as_ref().filter(|t| !t.is_empty()) {
        let count = tokens.len();
        for (idx, entry) in tokens.iter().enumerate() {
            let (tok_text, tok_sub, tok_col_hex) = match entry {
                TokenEntry::Text(t) => (t.as_str(), None, None),
                TokenEntry::Detailed(d) => (d.text.as_str(), d.sub.as_deref(), d.color.as_deref()),
            };
            let tok_accent = if tok_col_hex.is_some() {
                parse_hex_color_rgba(tok_col_hex, accent)
            } else {
                infer_token_accent_rgba(tok_text, accent)
            };
            let rect = compute_card_token_uv_rect(idx, count, has_caption);
            let px = rect[0] * wf;
            let py = rect[1] * hf;
            let pw = (rect[2] - rect[0]) * wf;
            let ph = (rect[3] - rect[1]) * hf;

            let bg_alpha = if theme.is_dark { 56 } else { 31 };
            canvas.fill_round_rect(px, py, pw, ph, 16.0 * s, with_alpha(tok_accent, bg_alpha));
            canvas.stroke_round_rect(
                px,
                py,
                pw,
                ph,
                16.0 * s,
                3.0 * s,
                with_alpha(tok_accent, 216),
            );
            canvas.fill_round_rect(
                px + 10.0 * sx,
                py + 8.0 * sy,
                pw - 20.0 * sx,
                7.0 * sy,
                3.5 * s,
                tok_accent,
            );

            let main_px = if tok_sub.is_some() { 38.0 * s } else { 44.0 * s };
            let main_y = py + ph * if tok_sub.is_some() { 0.57 } else { 0.65 };
            canvas.draw_text(
                fonts,
                FontRole::MonoBold,
                main_px,
                px + pw * 0.5,
                main_y,
                TextAlign::Center,
                theme.text_primary,
                tok_text,
            );

            if let Some(sub_txt) = tok_sub {
                canvas.draw_text(
                    fonts,
                    FontRole::CjkSansBold,
                    18.0 * s,
                    px + pw * 0.5,
                    py + ph - 13.0 * sy,
                    TextAlign::Center,
                    theme.text_secondary,
                    sub_txt,
                );
            }
        }
    } else if let Some(ftxt) = spec.formula_text.as_deref() {
        canvas.draw_text(
            fonts,
            FontRole::SerifMath,
            40.0 * s,
            wf * 0.5,
            if has_caption { 252.0 * sy } else { 278.0 * sy },
            TextAlign::Center,
            theme.text_primary,
            ftxt,
        );
    }

    if has_caption {
        canvas.draw_text(
            fonts,
            FontRole::CjkSansBold,
            24.0 * s,
            wf * 0.5,
            338.0 * sy,
            TextAlign::Center,
            accent,
            caption,
        );
    }

    // Content Rows (`v in [374/896, 846/896]`)
    if let Some(rows) = spec.rows.as_ref().filter(|r| !r.is_empty()) {
        let count = rows.len();
        for (idx, raw_row) in rows.iter().enumerate() {
            let (badge_opt, heading_opt, body_opt, meta_opt, row_acc_hex) = match raw_row {
                RowEntry::Pair(v) => (
                    None,
                    v.first().map(|s| s.as_str()),
                    v.get(1).map(|s| s.as_str()),
                    None,
                    None,
                ),
                RowEntry::Detailed(r) => (
                    r.badge.as_deref(),
                    r.heading.as_deref(),
                    r.body.as_deref(),
                    r.meta.as_deref(),
                    r.accent.as_deref(),
                ),
            };
            let row_accent = parse_hex_color_rgba(row_acc_hex, accent);
            let rect = compute_card_row_uv_rect(idx, count);
            let rx = rect[0] * wf;
            let ry = rect[1] * hf;
            let rw = (rect[2] - rect[0]) * wf;
            let rh = (rect[3] - rect[1]) * hf;

            canvas.fill_round_rect(rx, ry, rw, rh, 18.0 * s, theme.row_bg);
            canvas.stroke_round_rect(rx, ry, rw, rh, 18.0 * s, 2.5 * s, theme.row_border);

            let cx = rx + 48.0 * sx;
            let cy = ry + rh * 0.5;
            canvas.fill_circle(cx, cy, 24.0 * s, row_accent);

            let default_num = (idx + 1).to_string();
            let badge_txt = badge_opt.unwrap_or(&default_num);
            let is_long_badge = badge_txt.chars().count() > 2;
            let badge_px = if is_long_badge { 19.0 * s } else { 26.0 * s };
            let badge_dy = if is_long_badge { 6.5 * sy } else { 9.0 * sy };
            canvas.draw_text(
                fonts,
                FontRole::MonoBold,
                badge_px,
                cx,
                cy + badge_dy,
                TextAlign::Center,
                [255, 255, 255, 255],
                badge_txt,
            );

            let heading_y = if body_opt.is_some() {
                ry + (rh * 0.42).min(50.0 * sy)
            } else {
                cy + 11.0 * sy
            };
            if let Some(h_txt) = heading_opt {
                canvas.draw_text(
                    fonts,
                    FontRole::CjkSansBold,
                    31.0 * s,
                    rx + 94.0 * sx,
                    heading_y,
                    TextAlign::Left,
                    theme.text_primary,
                    h_txt,
                );
            }
            if let Some(m_txt) = meta_opt {
                canvas.draw_text(
                    fonts,
                    FontRole::MonoBold,
                    23.0 * s,
                    rx + rw - 28.0 * sx,
                    heading_y,
                    TextAlign::Right,
                    row_accent,
                    m_txt,
                );
            }
            if let Some(b_txt) = body_opt {
                canvas.draw_text(
                    fonts,
                    FontRole::CjkSansRegular,
                    25.0 * s,
                    rx + 94.0 * sx,
                    ry + (rh - 18.0 * sy).min(98.0 * sy),
                    TextAlign::Left,
                    theme.text_secondary,
                    b_txt,
                );
            }
        }
    }

    if let Some(fl) = spec.footer_left.as_deref() {
        canvas.draw_text(
            fonts,
            FontRole::CjkSansRegular,
            18.0 * s,
            44.0 * sx,
            865.0 * sy,
            TextAlign::Left,
            theme.text_muted,
            fl,
        );
    }
    if let Some(fr) = spec.footer_right.as_deref() {
        canvas.draw_text(
            fonts,
            FontRole::CjkSansRegular,
            18.0 * s,
            wf - 44.0 * sx,
            865.0 * sy,
            TextAlign::Right,
            theme.text_muted,
            fr,
        );
    }

    canvas.pixels
}

pub fn render_card_deck_json(json_src: &str) -> Result<DecodedCardAtlas, String> {
    let deck: CardDeckSpec =
        serde_json::from_str(json_src).map_err(|e| format!("Invalid card deck JSON: {e}"))?;
    if deck.cards.is_empty() {
        return Err("Card deck JSON must contain at least 1 card".to_string());
    }
    let width = deck.width.unwrap_or(1408).max(64);
    let height = deck.height.unwrap_or(896).max(64);
    let layers = deck.cards.len() as u32;
    let layer_bytes = (width as usize) * (height as usize) * 4;
    let mut combined = Vec::with_capacity(layer_bytes * (layers as usize));
    for card in &deck.cards {
        combined.extend_from_slice(&render_card_spec_rgba(card, width, height));
    }
    Ok(DecodedCardAtlas {
        width,
        height,
        layers,
        rgba_data: combined,
    })
}

/// Decodes a lossless `LGPA` pixel-RLE 2D texture array (`sheets.lgpa`) identically to
/// `decodeLgpaRle` in `runtime/scene-cards.mjs`.
pub fn decode_lgpa_rle(bytes: &[u8]) -> Result<DecodedCardAtlas, String> {
    if bytes.len() < 16 {
        return Err(format!("LGPA file too small ({} bytes)", bytes.len()));
    }
    let magic = u32::from_le_bytes([bytes[0], bytes[1], bytes[2], bytes[3]]);
    if magic != LGPA_MAGIC {
        return Err(format!(
            "Invalid LGPA magic 0x{magic:08x} (expected 0x{LGPA_MAGIC:08x} 'LGPA')"
        ));
    }
    let width = u32::from_le_bytes([bytes[4], bytes[5], bytes[6], bytes[7]]);
    let height = u32::from_le_bytes([bytes[8], bytes[9], bytes[10], bytes[11]]);
    let layers = u32::from_le_bytes([bytes[12], bytes[13], bytes[14], bytes[15]]);
    if width == 0 || height == 0 || layers == 0 {
        return Err(format!("Invalid LGPA dimensions {width}x{height}x{layers}"));
    }

    let total_pixels = (width as usize)
        .checked_mul(height as usize)
        .and_then(|wh| wh.checked_mul(layers as usize))
        .ok_or_else(|| "LGPA pixel count overflow".to_string())?;
    let mut out = vec![0u8; total_pixels * 4];

    let mut src_off = 16usize;
    let mut dst_pix = 0usize;
    while src_off + 4 < bytes.len() && dst_pix < total_pixels {
        let count = bytes[src_off] as usize;
        if count == 0 {
            return Err(format!("Invalid zero-length RLE run in LGPA at byte offset {src_off}"));
        }
        let r = bytes[src_off + 1];
        let g = bytes[src_off + 2];
        let b = bytes[src_off + 3];
        let a = bytes[src_off + 4];
        src_off += 5;

        let stop = (dst_pix + count).min(total_pixels);
        for p in dst_pix..stop {
            let base = p * 4;
            out[base] = r;
            out[base + 1] = g;
            out[base + 2] = b;
            out[base + 3] = a;
        }
        dst_pix = stop;
    }

    if dst_pix != total_pixels {
        return Err(format!(
            "LGPA RLE decoded {dst_pix} pixels, expected {total_pixels}"
        ));
    }

    Ok(DecodedCardAtlas {
        width,
        height,
        layers,
        rgba_data: out,
    })
}

pub struct MipLevelData {
    pub width: u32,
    pub height: u32,
    pub data: Vec<u8>,
}

/// Builds an sRGB-gamma-2.0 premultiplied box-filtered mipmap pyramid across all array layers,
/// matching `buildRgba8ArrayMipChain` in `runtime/scene-cards.mjs`.
pub fn build_rgba8_array_mip_chain(atlas: &DecodedCardAtlas) -> Vec<MipLevelData> {
    let layers = atlas.layers as usize;
    let mut mips = vec![MipLevelData {
        width: atlas.width,
        height: atlas.height,
        data: atlas.rgba_data.clone(),
    }];

    let mut prev_w = atlas.width as usize;
    let mut prev_h = atlas.height as usize;

    while prev_w > 1 || prev_h > 1 {
        let next_w = (prev_w >> 1).max(1);
        let next_h = (prev_h >> 1).max(1);
        let mut next_data = vec![0u8; next_w * next_h * layers * 4];
        let prev_data = &mips.last().unwrap().data;
        let exact_even = prev_w == next_w * 2 && prev_h == next_h * 2;

        for l in 0..layers {
            let prev_off = l * prev_w * prev_h * 4;
            let next_off = l * next_w * next_h * 4;

            if exact_even {
                for y in 0..next_h {
                    let sy0 = y * 2;
                    let sy1 = y * 2 + 1;
                    for x in 0..next_w {
                        let sx0 = x * 2;
                        let sx1 = x * 2 + 1;
                        let idxs = [
                            prev_off + (sy0 * prev_w + sx0) * 4,
                            prev_off + (sy0 * prev_w + sx1) * 4,
                            prev_off + (sy1 * prev_w + sx0) * 4,
                            prev_off + (sy1 * prev_w + sx1) * 4,
                        ];

                        let mut r_lin = 0.0_f32;
                        let mut g_lin = 0.0_f32;
                        let mut b_lin = 0.0_f32;
                        let mut a_sum = 0.0_f32;
                        for &i in &idxs {
                            let a = prev_data[i + 3] as f32 / 255.0;
                            let r = prev_data[i] as f32;
                            let g = prev_data[i + 1] as f32;
                            let b = prev_data[i + 2] as f32;
                            r_lin += r * r * a;
                            g_lin += g * g * a;
                            b_lin += b * b * a;
                            a_sum += a;
                        }

                        let dst = next_off + (y * next_w + x) * 4;
                        if a_sum > 1e-5 {
                            next_data[dst] = (r_lin / a_sum).sqrt().round().clamp(0.0, 255.0) as u8;
                            next_data[dst + 1] =
                                (g_lin / a_sum).sqrt().round().clamp(0.0, 255.0) as u8;
                            next_data[dst + 2] =
                                (b_lin / a_sum).sqrt().round().clamp(0.0, 255.0) as u8;
                            next_data[dst + 3] =
                                ((a_sum * 0.25) * 255.0).round().clamp(0.0, 255.0) as u8;
                        }
                    }
                }
            } else {
                let scale_x = (prev_w as f32) / (next_w as f32);
                let scale_y = (prev_h as f32) / (next_h as f32);
                for y in 0..next_h {
                    let fy0 = (y as f32) * scale_y;
                    let fy1 = ((y + 1) as f32) * scale_y;
                    let sy_start = fy0.floor() as usize;
                    let sy_end = ((fy1.ceil() as usize).saturating_sub(1)).min(prev_h - 1);
                    for x in 0..next_w {
                        let fx0 = (x as f32) * scale_x;
                        let fx1 = ((x + 1) as f32) * scale_x;
                        let sx_start = fx0.floor() as usize;
                        let sx_end = ((fx1.ceil() as usize).saturating_sub(1)).min(prev_w - 1);

                        let mut r_lin = 0.0_f32;
                        let mut g_lin = 0.0_f32;
                        let mut b_lin = 0.0_f32;
                        let mut a_weighted = 0.0_f32;
                        let mut w_total = 0.0_f32;
                        for sy in sy_start..=sy_end {
                            let wy = fy1.min((sy + 1) as f32) - fy0.max(sy as f32);
                            if wy <= 0.0 {
                                continue;
                            }
                            for sx in sx_start..=sx_end {
                                let wx = fx1.min((sx + 1) as f32) - fx0.max(sx as f32);
                                if wx <= 0.0 {
                                    continue;
                                }
                                let w = wx * wy;
                                let idx = prev_off + (sy * prev_w + sx) * 4;
                                let a = prev_data[idx + 3] as f32 / 255.0;
                                let r = prev_data[idx] as f32;
                                let g = prev_data[idx + 1] as f32;
                                let b = prev_data[idx + 2] as f32;
                                r_lin += r * r * a * w;
                                g_lin += g * g * a * w;
                                b_lin += b * b * a * w;
                                a_weighted += a * w;
                                w_total += w;
                            }
                        }

                        let dst = next_off + (y * next_w + x) * 4;
                        if a_weighted > 1e-5 && w_total > 1e-5 {
                            next_data[dst] =
                                (r_lin / a_weighted).sqrt().round().clamp(0.0, 255.0) as u8;
                            next_data[dst + 1] =
                                (g_lin / a_weighted).sqrt().round().clamp(0.0, 255.0) as u8;
                            next_data[dst + 2] =
                                (b_lin / a_weighted).sqrt().round().clamp(0.0, 255.0) as u8;
                            next_data[dst + 3] =
                                ((a_weighted / w_total) * 255.0).round().clamp(0.0, 255.0) as u8;
                        }
                    }
                }
            }
        }

        mips.push(MipLevelData {
            width: next_w as u32,
            height: next_h as u32,
            data: next_data,
        });
        prev_w = next_w;
        prev_h = next_h;
    }

    mips
}

fn upload_mipmapped_card_atlas(
    device: &wgpu::Device,
    queue: &wgpu::Queue,
    atlas: &DecodedCardAtlas,
    label: &str,
) -> wgpu::Texture {
    let mips = build_rgba8_array_mip_chain(atlas);
    let tex = device.create_texture(&wgpu::TextureDescriptor {
        label: Some(label),
        size: wgpu::Extent3d {
            width: atlas.width,
            height: atlas.height,
            depth_or_array_layers: atlas.layers,
        },
        mip_level_count: mips.len() as u32,
        sample_count: 1,
        dimension: wgpu::TextureDimension::D2,
        format: wgpu::TextureFormat::Rgba8Unorm,
        usage: wgpu::TextureUsages::TEXTURE_BINDING | wgpu::TextureUsages::COPY_DST,
        view_formats: &[],
    });

    for (level, mip) in mips.iter().enumerate() {
        queue.write_texture(
            wgpu::TexelCopyTextureInfo {
                texture: &tex,
                mip_level: level as u32,
                origin: wgpu::Origin3d::ZERO,
                aspect: wgpu::TextureAspect::All,
            },
            &mip.data,
            wgpu::TexelCopyBufferLayout {
                offset: 0,
                bytes_per_row: Some(mip.width * 4),
                rows_per_image: Some(mip.height),
            },
            wgpu::Extent3d {
                width: mip.width,
                height: mip.height,
                depth_or_array_layers: atlas.layers,
            },
        );
    }
    tex
}

pub struct DemoCompanionGpuAssets {
    pub card_tex: Option<wgpu::Texture>,
    pub timeline_buf: Option<wgpu::Buffer>,
}

pub fn demo_requires_card_artwork(demo_id: &str) -> bool {
    let clean_id = demo_id.trim().trim_start_matches(':');
    matches!(clean_id, "spatial-cards-showcase-vr")
}

/// Validates that any required runtime card deck for `demo_id` exists and parses cleanly.
pub fn validate_required_demo_cards(repo_root: &Path, demo_id: &str) -> Result<(), String> {
    if !demo_requires_card_artwork(demo_id) {
        return Ok(());
    }
    let clean_id = demo_id.trim().trim_start_matches(':');
    let primary = repo_root
        .join("assets")
        .join("cards")
        .join(format!("{clean_id}.cards.json"));
    let alt = repo_root
        .join("assets")
        .join("demos")
        .join(clean_id)
        .join("cards.json");
    let path = if primary.is_file() {
        primary
    } else if alt.is_file() {
        alt
    } else {
        return Err(format!(
            "Required card deck for demo '{clean_id}' not found at {}",
            primary.display()
        ));
    };
    let src = fs::read_to_string(&path)
        .map_err(|e| format!("Failed reading {}: {e}", path.display()))?;
    let deck: CardDeckSpec =
        serde_json::from_str(&src).map_err(|e| format!("Invalid card deck {}: {e}", path.display()))?;
    if deck.cards.is_empty() {
        return Err(format!("Card deck {} has 0 cards", path.display()));
    }
    Ok(())
}

/// Discovers and rasterizes/uploads optional declarative `<demo_id>.cards.json` (zero binary assets!),
/// an explicit pinned `--card-deck` snapshot, or companion `sheets.lgpa` + `timeline.lgtl` into Metal/wgpu.
pub fn load_demo_card_and_companion_assets(
    device: &wgpu::Device,
    queue: &wgpu::Queue,
    repo_root: &Path,
    demo_id: &str,
    card_deck_override: Option<&Path>,
) -> Result<DemoCompanionGpuAssets, String> {
    let clean_id = demo_id.trim().trim_start_matches(':');
    let cards_json_primary = repo_root
        .join("assets")
        .join("cards")
        .join(format!("{clean_id}.cards.json"));
    let demo_dir = repo_root.join("assets").join("demos").join(clean_id);
    let public_demo_dir = repo_root
        .join("public")
        .join("assets")
        .join("demos")
        .join(clean_id);
    let cards_json_alt = demo_dir.join("cards.json");
    let sheets_lgpa_path = if demo_dir.join("sheets.lgpa").is_file() {
        demo_dir.join("sheets.lgpa")
    } else {
        public_demo_dir.join("sheets.lgpa")
    };

    let card_tex = if let Some(pinned_path) = card_deck_override {
        let ext = pinned_path
            .extension()
            .and_then(|s| s.to_str())
            .unwrap_or("")
            .to_ascii_lowercase();
        if ext == "lgpa" {
            let raw = fs::read(pinned_path)
                .map_err(|e| format!("Failed reading pinned card atlas {}: {e}", pinned_path.display()))?;
            let atlas = decode_lgpa_rle(&raw)?;
            Some(upload_mipmapped_card_atlas(
                device,
                queue,
                &atlas,
                &format!("{clean_id}@pinned-lgpa"),
            ))
        } else {
            let src = fs::read_to_string(pinned_path)
                .map_err(|e| format!("Failed reading pinned card deck {}: {e}", pinned_path.display()))?;
            let atlas = render_card_deck_json(&src)?;
            Some(upload_mipmapped_card_atlas(
                device,
                queue,
                &atlas,
                &format!("{clean_id}@pinned-deck"),
            ))
        }
    } else if cards_json_primary.is_file() {
        let src = fs::read_to_string(&cards_json_primary)
            .map_err(|e| format!("Failed reading {}: {e}", cards_json_primary.display()))?;
        let atlas = render_card_deck_json(&src)?;
        Some(upload_mipmapped_card_atlas(
            device,
            queue,
            &atlas,
            &format!("{clean_id}@card-deck"),
        ))
    } else if cards_json_alt.is_file() {
        let src = fs::read_to_string(&cards_json_alt)
            .map_err(|e| format!("Failed reading {}: {e}", cards_json_alt.display()))?;
        let atlas = render_card_deck_json(&src)?;
        Some(upload_mipmapped_card_atlas(
            device,
            queue,
            &atlas,
            &format!("{clean_id}@card-deck"),
        ))
    } else if sheets_lgpa_path.is_file() {
        let raw = fs::read(&sheets_lgpa_path)
            .map_err(|e| format!("Failed reading {}: {e}", sheets_lgpa_path.display()))?;
        let atlas = decode_lgpa_rle(&raw)?;
        Some(upload_mipmapped_card_atlas(
            device,
            queue,
            &atlas,
            &format!("{clean_id}@sheet-atlas"),
        ))
    } else {
        None
    };

    if card_tex.is_none() && demo_requires_card_artwork(clean_id) {
        return Err(format!(
            "Demo '{clean_id}' requires card deck artwork, but none was found under {}/assets/cards/{clean_id}.cards.json",
            repo_root.display()
        ));
    }

    let tl_path = if demo_dir.join("timeline.lgtl").is_file() {
        demo_dir.join("timeline.lgtl")
    } else {
        public_demo_dir.join("timeline.lgtl")
    };
    let timeline_buf = if tl_path.is_file() {
        let mut raw = fs::read(&tl_path)
            .map_err(|e| format!("Failed reading {}: {e}", tl_path.display()))?;
        if raw.len() < 64 {
            raw.resize(64, 0);
        } else if raw.len() % 16 != 0 {
            let padded = (raw.len() + 15) & !15;
            raw.resize(padded, 0);
        }
        Some(
            device.create_buffer_init(&wgpu::util::BufferInitDescriptor {
                label: Some(&format!("{clean_id}@timeline-lgtl")),
                contents: &raw,
                usage: wgpu::BufferUsages::STORAGE,
            }),
        )
    } else {
        None
    };

    Ok(DemoCompanionGpuAssets {
        card_tex,
        timeline_buf,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn renders_declarative_cjk_and_rubiks_token_card_deck_with_mips() {
        let json = r##"{
          "width": 704,
          "height": 448,
          "cards": [
            {
              "theme": "light-card",
              "accent": "#2563eb",
              "eyebrow": "CFOP · COMMUTATOR",
              "tagRight": "STEP 1 / 4",
              "title": "魔方基本交换子公式",
              "subtitle": "真实立体物块 + 实时同步高亮公式卡片",
              "tokens": [
                { "text": "R", "sub": "右顺 90°" },
                { "text": "U", "sub": "上顺 90°" },
                { "text": "R'", "sub": "右逆 90°" },
                { "text": "U'", "sub": "上逆 90°" }
              ],
              "formulaCaption": "[R, U] = R U R' U' · 六次循环还原恒等变换",
              "rows": [
                { "badge": "F2L", "heading": "角棱配对入槽", "body": "仅扰动顶层与右前槽位，保持底层十字不变", "meta": "6-Cycle" },
                { "badge": "VR", "heading": "多级 Mipmap 抗闪烁采样", "body": "斜视角与远近景均保持边缘锐利清晰", "meta": "8x Aniso" }
              ],
              "footerLeft": "Lagopus Cross-Backend Typography",
              "footerRight": "Browser Canvas + Rust ab_glyph"
            },
            {
              "theme": "glass-dark",
              "accent": "#38bdf8",
              "eyebrow": "SPATIAL HUD",
              "title": "半透明毛玻璃悬浮提示卡",
              "formulaText": "g h g⁻¹ h⁻¹ ∈ SO(3)",
              "rows": [["透视叠加", "支持 Alpha 通道与菲涅耳边缘高光"]]
            }
          ]
        }"##;

        let atlas = render_card_deck_json(json).expect("render card deck json");
        assert_eq!((atlas.width, atlas.height, atlas.layers), (704, 448, 2));
        assert_eq!(atlas.rgba_data.len(), 704 * 448 * 2 * 4);

        // Verify card 0 has varied ink pixels (not blank) and opaque alpha,
        // while card 1 (`glass-dark`) preserves translucent background alpha < 255!
        let layer_bytes = 704 * 448 * 4;
        let card0 = &atlas.rgba_data[..layer_bytes];
        let card1 = &atlas.rgba_data[layer_bytes..];
        let min_luma_c0 = card0
            .chunks_exact(4)
            .map(|p| (p[0] as u32 + p[1] as u32 + p[2] as u32) / 3)
            .min()
            .unwrap();
        let max_luma_c0 = card0
            .chunks_exact(4)
            .map(|p| (p[0] as u32 + p[1] as u32 + p[2] as u32) / 3)
            .max()
            .unwrap();
        assert!(
            max_luma_c0 - min_luma_c0 > 120,
            "expected high-contrast dark ink on light card (min={min_luma_c0}, max={max_luma_c0})"
        );
        // Check translucent corner pixel inside glass-dark card
        let glass_sample_alpha = card1[(24 * 704 + 24) * 4 + 3];
        assert!(
            glass_sample_alpha > 150 && glass_sample_alpha < 245,
            "expected glass-dark translucent alpha, got {glass_sample_alpha}"
        );

        let mips = build_rgba8_array_mip_chain(&atlas);
        assert!(mips.len() >= 10);
        assert_eq!((mips.last().unwrap().width, mips.last().unwrap().height), (1, 1));
    }

    #[test]
    fn decodes_lgpa_rle_roundtrip() {
        let mut pkt = Vec::new();
        pkt.extend_from_slice(b"LGPA");
        pkt.extend_from_slice(&2u32.to_le_bytes());
        pkt.extend_from_slice(&2u32.to_le_bytes());
        pkt.extend_from_slice(&2u32.to_le_bytes());
        pkt.extend_from_slice(&[5, 220, 40, 60, 255]);
        pkt.extend_from_slice(&[3, 30, 90, 240, 255]);

        let dec = decode_lgpa_rle(&pkt).expect("decode lgpa");
        assert_eq!((dec.width, dec.height, dec.layers), (2, 2, 2));
        assert_eq!(dec.rgba_data.len(), 32);
        assert_eq!(&dec.rgba_data[0..4], &[220, 40, 60, 255]);
        assert_eq!(&dec.rgba_data[20..24], &[30, 90, 240, 255]);
    }

    #[test]
    fn odd_dimension_mipmap_includes_final_edge_texels() {
        // 3x1 opaque strip: [black, black, white] -> 1x1 mip must include the white pixel (> 0)!
        let atlas = DecodedCardAtlas {
            width: 3,
            height: 1,
            layers: 1,
            rgba_data: vec![0, 0, 0, 255, 0, 0, 0, 255, 255, 255, 255, 255],
        };
        let mips = build_rgba8_array_mip_chain(&atlas);
        assert_eq!(mips.len(), 2);
        assert_eq!((mips[1].width, mips[1].height), (1, 1));
        assert!(
            mips[1].data[0] > 140 && mips[1].data[3] == 255,
            "expected 3x1 [0, 0, 255] gamma-2.0 mip to include white edge texel, got {:?}",
            &mips[1].data
        );
    }
}
