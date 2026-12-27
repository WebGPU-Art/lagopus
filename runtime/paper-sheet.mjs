// Thin compatibility facade over `runtime/scene-cards.mjs` (unified cross-backend 3D card,
// formula token, mipmapped `2d-array` texture, and `LGPA`/`LGTL` companion loader).
export {
  LGPA_MAGIC,
  encodeLgpaRle,
  decodeLgpaRle,
  renderPaperSheetCanvas,
  uploadLgpaToTextureArray,
  createPaperTextureArrayFromCanvases,
  loadDemoCompanionAssets,
} from "./scene-cards.mjs";
