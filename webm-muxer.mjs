// Minimal Zero-Dependency WebM (EBML/Matroska) Muxer for WebCodecs VP9 VideoEncoder
// Produces playable, frame-exact 60fps .webm files directly in the browser!

function encodeVint(value) {
  let bytes = 1;
  while (bytes < 8 && value >= Math.pow(2, 7 * bytes) - 1) {
    bytes++;
  }
  const out = new Uint8Array(bytes);
  let v = value;
  for (let i = bytes - 1; i >= 0; i--) {
    out[i] = v & 0xff;
    v = Math.floor(v / 256);
  }
  out[0] |= 1 << (8 - bytes);
  return out;
}

function encodeUint(value) {
  if (value === 0) return new Uint8Array([0]);
  const arr = [];
  let v = value;
  while (v > 0) {
    arr.unshift(v & 0xff);
    v = Math.floor(v / 256);
  }
  return new Uint8Array(arr);
}

function encodeFloat64(value) {
  const buf = new ArrayBuffer(8);
  new DataView(buf).setFloat64(0, value, false);
  return new Uint8Array(buf);
}

function encodeAscii(str) {
  const out = new Uint8Array(str.length);
  for (let i = 0; i < str.length; i++) out[i] = str.charCodeAt(i);
  return out;
}

function concatBytes(parts) {
  let total = 0;
  for (const p of parts) total += p.byteLength;
  const out = new Uint8Array(total);
  let off = 0;
  for (const p of parts) {
    out.set(p, off);
    off += p.byteLength;
  }
  return out;
}

function ebmlEl(idBytes, dataBytes) {
  const id = new Uint8Array(idBytes);
  const size = encodeVint(dataBytes.byteLength);
  return concatBytes([id, size, dataBytes]);
}

export class MiniWebmMuxer {
  constructor({ width, height, fps = 60, codecId = "V_VP9" }) {
    this.width = width;
    this.height = height;
    this.fps = fps;
    this.codecId = codecId;
    this.chunks = []; // { data: Uint8Array, timestampTicks: number (0.1ms units), isKey: boolean }
  }

  addVideoChunk(dataUint8, timestampUs, isKey) {
    this.chunks.push({
      data: dataUint8 instanceof Uint8Array ? dataUint8 : new Uint8Array(dataUint8),
      // Use 0.1ms (100us) timebase ticks to eliminate 1ms rounding jitter at 30/60fps!
      timestampTicks: Math.round(timestampUs / 100),
      isKey: Boolean(isKey),
    });
  }

  finalize() {
    const ebmlHeader = ebmlEl([0x1a, 0x45, 0xdf, 0xa3], concatBytes([
      ebmlEl([0x42, 0x86], encodeUint(1)), // EBMLVersion
      ebmlEl([0x42, 0xf7], encodeUint(1)), // EBMLReadVersion
      ebmlEl([0x42, 0xf2], encodeUint(4)), // EBMLMaxIDLength
      ebmlEl([0x42, 0xf3], encodeUint(8)), // EBMLMaxSizeLength
      ebmlEl([0x42, 0x82], encodeAscii("webm")), // DocType
      ebmlEl([0x42, 0x87], encodeUint(4)), // DocTypeVersion
      ebmlEl([0x42, 0x85], encodeUint(2)), // DocTypeReadVersion
    ]));

    const lastTicks =
      this.chunks.length > 0
        ? this.chunks[this.chunks.length - 1].timestampTicks + Math.round(10_000 / this.fps)
        : 0;

    const segmentInfo = ebmlEl([0x15, 0x49, 0xa9, 0x66], concatBytes([
      ebmlEl([0x2a, 0xd7, 0xb1], encodeUint(100_000)), // TimestampScale = 100,000ns (0.1ms)
      ebmlEl([0x44, 0x89], encodeFloat64(lastTicks)),  // Duration in TimestampScale units
      ebmlEl([0x4d, 0x80], encodeAscii("lagopus-webcodecs")),
      ebmlEl([0x57, 0x41], encodeAscii("lagopus-webcodecs")),
    ]));

    const videoSettings = ebmlEl([0xe0], concatBytes([
      ebmlEl([0xb0], encodeUint(this.width)),  // PixelWidth
      ebmlEl([0xba], encodeUint(this.height)), // PixelHeight
    ]));

    const trackEntry = ebmlEl([0xae], concatBytes([
      ebmlEl([0xd7], encodeUint(1)),                       // TrackNumber
      ebmlEl([0x73, 0xc5], encodeUint(1)),                 // TrackUID
      ebmlEl([0x83], encodeUint(1)),                       // TrackType = video
      ebmlEl([0x86], encodeAscii(this.codecId)),           // CodecID
      ebmlEl([0x23, 0xe3, 0x83], encodeUint(Math.round(1_000_000_000 / this.fps))), // DefaultDuration (ns)
      videoSettings,
    ]));

    const tracks = ebmlEl([0x16, 0x54, 0xae, 0x6b], trackEntry);

    // Group chunks into Clusters starting on keyframes (or every <= 3.0s so int16 deltaTicks never overflows)
    const clusters = [];
    let clusterStartTicks = 0;
    let clusterBlocks = [];

    const flushCluster = () => {
      if (clusterBlocks.length === 0) return;
      const body = concatBytes([
        ebmlEl([0xe7], encodeUint(clusterStartTicks)), // Cluster Timestamp
        ...clusterBlocks,
      ]);
      clusters.push(ebmlEl([0x1f, 0x43, 0xb6, 0x75], body));
      clusterBlocks = [];
    };

    for (const ch of this.chunks) {
      const relTicks = ch.timestampTicks - clusterStartTicks;
      if (clusterBlocks.length > 0 && (ch.isKey || relTicks > 30_000)) {
        flushCluster();
      }
      if (clusterBlocks.length === 0) {
        clusterStartTicks = ch.timestampTicks;
      }
      const deltaTicks = Math.max(-32768, Math.min(32767, ch.timestampTicks - clusterStartTicks));
      const blockHeader = new Uint8Array(4);
      blockHeader[0] = 0x81; // Track 1 (VINT)
      blockHeader[1] = (deltaTicks >> 8) & 0xff;
      blockHeader[2] = deltaTicks & 0xff;
      blockHeader[3] = ch.isKey ? 0x80 : 0x00; // Keyframe flag
      clusterBlocks.push(ebmlEl([0xa3], concatBytes([blockHeader, ch.data])));
    }
    flushCluster();

    const segment = ebmlEl([0x18, 0x53, 0x80, 0x67], concatBytes([segmentInfo, tracks, ...clusters]));
    return concatBytes([ebmlHeader, segment]);
  }
}
