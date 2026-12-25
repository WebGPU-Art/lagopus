// Minimal Zero-Dependency WebM (EBML/Matroska) Muxer for WebCodecs VP9 Video + Opus Audio
// Produces playable, frame-exact 60fps .webm files (with optional stereo A_OPUS soundtrack) directly in the browser!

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

// RFC 7845 Section 5.1 19-byte OpusHead CodecPrivate header for WebM A_OPUS
export function buildOpusHead(channels = 2, sampleRate = 48000, preSkip = 312) {
  const buf = new ArrayBuffer(19);
  const view = new DataView(buf);
  const magic = "OpusHead";
  for (let i = 0; i < 8; i++) view.setUint8(i, magic.charCodeAt(i));
  view.setUint8(8, 1); // Version = 1
  view.setUint8(9, channels);
  view.setUint16(10, preSkip, true); // Little-endian pre-skip samples @ 48kHz
  view.setUint32(12, sampleRate, true); // Little-endian original input sample rate
  view.setUint16(16, 0, true); // Output gain = 0 dB
  view.setUint8(18, 0); // Channel mapping family = 0 (mono/stereo)
  return new Uint8Array(buf);
}

// AV1 ISOBMFF / Matroska AV1CodecConfigurationRecord (4-byte header + optional Sequence Header OBU)
export function buildAv1CodecPrivate({ hdr = false, levelIdx = 19, seqHeaderObu = null } = {}) {
  const hdr4 = new Uint8Array(4);
  hdr4[0] = 0x81; // marker = 1 (1 bit), version = 1 (7 bits)
  hdr4[1] = (0 << 5) | (levelIdx & 0x1f); // seq_profile = 0 (Main), seq_level_idx_0 = levelIdx (19 = Level 6.3)
  // seq_tier_0=0, high_bitdepth=hdr?1:0, twelve_bit=0, monochrome=0, chroma_subsampling_x=1, chroma_subsampling_y=1, csp=0
  hdr4[2] = (hdr ? 0x40 : 0x00) | 0x0c;
  hdr4[3] = 0x00;
  if (seqHeaderObu && seqHeaderObu.byteLength > 0) {
    const obu = seqHeaderObu instanceof Uint8Array ? seqHeaderObu : new Uint8Array(seqHeaderObu);
    return concatBytes([hdr4, obu]);
  }
  return hdr4;
}

// Extract the in-band AV1 Sequence Header OBU (obu_type == 1) from an encoded keyframe chunk
export function extractAv1SequenceHeaderObu(frameBytes) {
  const buf = frameBytes instanceof Uint8Array ? frameBytes : new Uint8Array(frameBytes);
  let off = 0;
  while (off < buf.byteLength) {
    const header = buf[off];
    const obuType = (header >> 3) & 0x0f;
    const hasExt = (header & 0x04) !== 0;
    const hasSize = (header & 0x02) !== 0;
    let hdrLen = 1 + (hasExt ? 1 : 0);
    if (off + hdrLen > buf.byteLength) break;
    if (!hasSize) {
      return obuType === 1 ? buf.subarray(off) : null;
    }
    // Decode LEB128 OBU payload size
    let size = 0;
    let shift = 0;
    let pos = off + hdrLen;
    let validLeb = false;
    for (let i = 0; i < 8 && pos < buf.byteLength; i++) {
      const b = buf[pos++];
      size |= (b & 0x7f) << shift;
      if ((b & 0x80) === 0) {
        validLeb = true;
        break;
      }
      shift += 7;
    }
    if (!validLeb || pos + size > buf.byteLength) break;
    if (obuType === 1) {
      return buf.subarray(off, pos + size);
    }
    off = pos + size;
  }
  return null;
}

export class MiniWebmMuxer {
  constructor({
    width,
    height,
    fps = 60,
    codecId = "V_VP9",
    videoCodecPrivate = null,
    hdr = false,
    hasAudio = false,
    audioSampleRate = 48000,
    audioChannels = 2,
    audioCodecId = "A_OPUS",
    opusCodecPrivate = null,
  }) {
    this.width = width;
    this.height = height;
    this.fps = fps;
    this.codecId = codecId;
    this.videoCodecPrivate = videoCodecPrivate ? new Uint8Array(videoCodecPrivate) : null;
    this.hdr = Boolean(hdr);
    this.hasAudio = Boolean(hasAudio);
    this.audioSampleRate = audioSampleRate;
    this.audioChannels = audioChannels;
    this.audioCodecId = audioCodecId;
    this.opusCodecPrivate = opusCodecPrivate ? new Uint8Array(opusCodecPrivate) : null;
    this.chunks = []; // { track: 1|2, seq: number, data: Uint8Array, timestampTicks: number (0.1ms units), isKey: boolean }
    this.seqCounter = 0;
  }

  setVideoCodecPrivate(descBytes) {
    if (descBytes && descBytes.byteLength > 0) {
      this.videoCodecPrivate =
        descBytes instanceof Uint8Array ? descBytes : new Uint8Array(descBytes);
    }
  }

  setAudioCodecPrivate(descBytes) {
    if (descBytes && descBytes.byteLength > 0) {
      this.opusCodecPrivate =
        descBytes instanceof Uint8Array ? descBytes : new Uint8Array(descBytes);
    }
  }

  addVideoChunk(dataUint8, timestampUs, isKey) {
    this.chunks.push({
      track: 1,
      seq: this.seqCounter++,
      data: dataUint8 instanceof Uint8Array ? dataUint8 : new Uint8Array(dataUint8),
      // Use 0.01ms (10us) timebase ticks to keep 60fps/90fps timestamp error < 5us (eliminates CFR drop/dup!)
      timestampTicks: Math.round(timestampUs / 10),
      isKey: Boolean(isKey),
    });
  }

  addAudioChunk(dataUint8, timestampUs) {
    this.hasAudio = true;
    this.chunks.push({
      track: 2,
      seq: this.seqCounter++,
      data: dataUint8 instanceof Uint8Array ? dataUint8 : new Uint8Array(dataUint8),
      timestampTicks: Math.round(timestampUs / 10),
      isKey: true, // Opus packets are independently keyframes in WebM SimpleBlock
    });
  }

  // Zero-copy Blob-part finalizer: avoids allocating multi-GB contiguous Uint8Arrays on long 8K renders!
  finalizeParts() {
    const ebmlHeader = ebmlEl([0x1a, 0x45, 0xdf, 0xa3], concatBytes([
      ebmlEl([0x42, 0x86], encodeUint(1)), // EBMLVersion
      ebmlEl([0x42, 0xf7], encodeUint(1)), // EBMLReadVersion
      ebmlEl([0x42, 0xf2], encodeUint(4)), // EBMLMaxIDLength
      ebmlEl([0x42, 0xf3], encodeUint(8)), // EBMLMaxSizeLength
      ebmlEl([0x42, 0x82], encodeAscii("webm")), // DocType
      ebmlEl([0x42, 0x87], encodeUint(4)), // DocTypeVersion
      ebmlEl([0x42, 0x85], encodeUint(2)), // DocTypeReadVersion
    ]));

    // Interleave video & audio chunks monotonically by timestamp
    const ordered = this.chunks
      .slice()
      .sort((a, b) => a.timestampTicks - b.timestampTicks || a.track - b.track || a.seq - b.seq);

    let lastTicks = 0;
    for (const ch of ordered) {
      const endTick =
        ch.track === 1
          ? ch.timestampTicks + Math.round(100_000 / this.fps)
          : ch.timestampTicks + 2_000; // ~20ms Opus frame in 10us ticks
      if (endTick > lastTicks) lastTicks = endTick;
    }

    const segmentInfo = ebmlEl([0x15, 0x49, 0xa9, 0x66], concatBytes([
      ebmlEl([0x2a, 0xd7, 0xb1], encodeUint(10_000)), // TimestampScale = 10,000ns (10us = 0.01ms)
      ebmlEl([0x44, 0x89], encodeFloat64(lastTicks)),  // Duration in TimestampScale units
      ebmlEl([0x4d, 0x80], encodeAscii("lagopus-webcodecs")),
      ebmlEl([0x57, 0x41], encodeAscii("lagopus-webcodecs")),
    ]));

    const videoChildren = [
      ebmlEl([0xb0], encodeUint(this.width)),  // PixelWidth
      ebmlEl([0xba], encodeUint(this.height)), // PixelHeight
    ];
    if (this.hdr) {
      // Matroska/WebM Colour master element (0x55B0) signaling 10-bit ITU-R BT.2020nc HLG (ARIB STD-B67, TV Range)
      videoChildren.push(
        ebmlEl([0x55, 0xb0], concatBytes([
          ebmlEl([0x55, 0xb1], encodeUint(9)),  // MatrixCoefficients: ITU-R BT.2020 non-constant luminance
          ebmlEl([0x55, 0xb2], encodeUint(10)), // BitsPerChannel: 10
          ebmlEl([0x55, 0xb9], encodeUint(1)),  // Range: Broadcast / TV limited range [64..940]
          ebmlEl([0x55, 0xba], encodeUint(18)), // TransferCharacteristics: ARIB STD-B67 (HLG)
          ebmlEl([0x55, 0xbb], encodeUint(9)),  // Primaries: ITU-R BT.2020
        ]))
      );
    }
    const videoSettings = ebmlEl([0xe0], concatBytes(videoChildren));

    const videoTrackChildren = [
      ebmlEl([0xd7], encodeUint(1)),                       // TrackNumber = 1
      ebmlEl([0x73, 0xc5], encodeUint(1)),                 // TrackUID = 1
      ebmlEl([0x83], encodeUint(1)),                       // TrackType = video
      ebmlEl([0x86], encodeAscii(this.codecId)),           // CodecID = V_VP9 | V_AV1
    ];
    if (this.codecId === "V_AV1") {
      let av1Priv = this.videoCodecPrivate;
      if (!av1Priv) {
        const firstVideo = ordered.find((ch) => ch.track === 1 && ch.isKey) || ordered.find((ch) => ch.track === 1);
        const seqObu = firstVideo ? extractAv1SequenceHeaderObu(firstVideo.data) : null;
        av1Priv = buildAv1CodecPrivate({ hdr: this.hdr, seqHeaderObu: seqObu });
      }
      videoTrackChildren.push(ebmlEl([0x63, 0xa2], av1Priv)); // Required Matroska V_AV1 CodecPrivate
    } else if (this.videoCodecPrivate) {
      videoTrackChildren.push(ebmlEl([0x63, 0xa2], this.videoCodecPrivate));
    }
    videoTrackChildren.push(
      ebmlEl([0x23, 0xe3, 0x83], encodeUint(Math.round(1_000_000_000 / this.fps))), // DefaultDuration (ns)
      videoSettings
    );
    const videoTrackEntry = ebmlEl([0xae], concatBytes(videoTrackChildren));

    const trackEntries = [videoTrackEntry];
    if (this.hasAudio) {
      const codecPriv =
        this.opusCodecPrivate || buildOpusHead(this.audioChannels, this.audioSampleRate, 312);
      // Read pre-skip samples from OpusHead bytes 10..11 if valid so CodecDelay matches exact encoder delay!
      let preSkipSamples = 312;
      if (codecPriv.byteLength >= 12) {
        preSkipSamples = codecPriv[10] | (codecPriv[11] << 8);
      }
      const codecDelayNs = Math.round((preSkipSamples * 1_000_000_000) / 48000);

      const audioSettings = ebmlEl([0xe1], concatBytes([
        ebmlEl([0xb5], encodeFloat64(this.audioSampleRate)), // SamplingFrequency
        ebmlEl([0x9f], encodeUint(this.audioChannels)),      // Channels
      ]));

      const audioTrackEntry = ebmlEl([0xae], concatBytes([
        ebmlEl([0xd7], encodeUint(2)),                       // TrackNumber = 2
        ebmlEl([0x73, 0xc5], encodeUint(2)),                 // TrackUID = 2
        ebmlEl([0x83], encodeUint(2)),                       // TrackType = audio
        ebmlEl([0x86], encodeAscii(this.audioCodecId)),      // CodecID = A_OPUS
        ebmlEl([0x63, 0xa2], codecPriv),                     // CodecPrivate (OpusHead)
        ebmlEl([0x56, 0xaa], encodeUint(codecDelayNs)),      // CodecDelay (ns)
        ebmlEl([0x56, 0xbb], encodeUint(80_000_000)),        // SeekPreRoll = 80ms (ns)
        audioSettings,
      ]));
      trackEntries.push(audioTrackEntry);
    }

    const tracks = ebmlEl([0x16, 0x54, 0xae, 0x6b], concatBytes(trackEntries));

    // Group interleaved chunks into Clusters without re-copying video frame payloads!
    const clusterParts = [];
    let clustersTotalBytes = 0;
    let clusterStartTicks = 0;
    let clusterBlockParts = [];
    let clusterBodyBytes = 0;

    const flushCluster = () => {
      if (clusterBlockParts.length === 0) return;
      const tsEl = ebmlEl([0xe7], encodeUint(clusterStartTicks));
      const bodyLen = tsEl.byteLength + clusterBodyBytes;
      const clusterHdr = concatBytes([new Uint8Array([0x1f, 0x43, 0xb6, 0x75]), encodeVint(bodyLen)]);
      clusterParts.push(clusterHdr, tsEl, ...clusterBlockParts);
      clustersTotalBytes += clusterHdr.byteLength + bodyLen;
      clusterBlockParts = [];
      clusterBodyBytes = 0;
    };

    for (const ch of ordered) {
      const relTicks = ch.timestampTicks - clusterStartTicks;
      const isVideoKey = ch.track === 1 && ch.isKey;
      // Flush cluster on video keyframe or every <= 0.25s (25,000 * 10us ticks < 32,767 int16 max)
      if (clusterBlockParts.length > 0 && (isVideoKey || relTicks > 25_000)) {
        flushCluster();
      }
      if (clusterBlockParts.length === 0) {
        clusterStartTicks = ch.timestampTicks;
      }
      const deltaTicks = Math.max(-32768, Math.min(32767, ch.timestampTicks - clusterStartTicks));
      const blockPayloadLen = 4 + ch.data.byteLength;
      const blockPrefix = concatBytes([
        new Uint8Array([0xa3]),
        encodeVint(blockPayloadLen),
        new Uint8Array([
          0x80 | (ch.track & 0x7f),
          (deltaTicks >> 8) & 0xff,
          deltaTicks & 0xff,
          ch.isKey ? 0x80 : 0x00,
        ]),
      ]);
      clusterBlockParts.push(blockPrefix, ch.data);
      clusterBodyBytes += blockPrefix.byteLength + ch.data.byteLength;
    }
    flushCluster();

    const segmentBodyLen = segmentInfo.byteLength + tracks.byteLength + clustersTotalBytes;
    const segmentHdr = concatBytes([new Uint8Array([0x18, 0x53, 0x80, 0x67]), encodeVint(segmentBodyLen)]);
    return [ebmlHeader, segmentHdr, segmentInfo, tracks, ...clusterParts];
  }

  finalize() {
    return concatBytes(this.finalizeParts());
  }
}
