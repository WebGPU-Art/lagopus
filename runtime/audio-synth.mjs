// Lagopus Generative Ambient Audio Synthesizer (Zero-Dependency, Browser + Node.js)
// Designed specifically for slow-paced, visual-first generative 3D art videos (~42-48 BPM):
//   1. Slow breathing multi-oscillator harmonic choir pads (7.5s chord crossfades, LFO warm lowpass)
//   2. Deep sub-bass foundation drone (slow respiration without midrange clutter)
//   3. Sparse felt-glass modal harmonic plucks (delicate overtones every ~3-4.5s)
//   4. Stereo Schroeder Cathedral Reverb (4 damped parallel comb filters + 2 series allpass diffusers)

export const AMBIENT_MOODS = [
  "auto",
  "cosmic",
  "crystal",
  "deep-sea",
  "quantum",
  "cathedral",
  "mute",
];

export const AMBIENT_MOOD_LABELS = {
  auto: "AUTO (BY DEMO)",
  cosmic: "COSMIC LYDIAN",
  crystal: "CRYSTAL GLASS",
  "deep-sea": "DEEP OCEAN",
  quantum: "QUANTUM HARMONIC",
  cathedral: "CATHEDRAL DRONE",
  mute: "MUTE (NO AUDIO)",
};

const DEMO_MOOD_MAP = {
  "blackhole-lens": "cosmic",
  "lorenz-attractor": "cosmic",
  "mesh-nebula": "cosmic",
  "crystal-sculpture": "crystal",
  "prism-chamber": "crystal",
  "kleinian-limit": "crystal",
  "apollonian-twist": "crystal",
  "hyperbolic-dome": "crystal",
  "water-scatter": "deep-sea",
  "curl-aurora": "deep-sea",
  "gyroid-cathedral": "deep-sea",
  "cyclone-sphere": "deep-sea",
  "quantum-orbital": "quantum",
  "hopf-fibration": "quantum",
  "quaternion-julia": "quantum",
  "fractal-zoom": "quantum",
  "dsl-kaleido-prism": "quantum",
  "tyndall-beams": "cathedral",
  "ribbon-prism": "cathedral",
  "apollonian-cathedral": "cathedral",
  "kaliset-sanctuary": "cosmic",
  "mandelbox-vault": "cathedral",
  "dyson-orb-360": "cosmic",
  "biolum-abyss-360": "deep-sea",
  "mirror-lattice-360": "crystal",
  "menger-tunnel": "cathedral",
  "sierpinski-vault": "crystal",
  "schottky-arch": "cathedral",
  "truchet-tubes": "quantum",
  "voronoi-cavern": "deep-sea",
  "gyroid-reef": "deep-sea",
  "nebula-flight": "cosmic",
  "escher-lattice": "cathedral",
  "circuit-trench": "quantum",
  "cathedral-glass-vr": "cathedral",
  "torii-lantern-vr": "cathedral",
  "bamboo-mist-vr": "deep-sea",
  "kinetic-orrery-vr": "cosmic",
  "jellyfish-bloom-vr": "deep-sea",
  control: "cathedral",
};

// Slow, contemplative chord progressions (MIDI note numbers) + bell scale degrees
const MOOD_HARMONIES = {
  // Lydian Cmaj9(#11) -> Gmaj9 -> Fmaj7(#11) -> Am11 (expansive Interstellar-like space)
  cosmic: {
    chordSec: 8.0,
    filterHz: 780,
    bellIntervalSec: 3.4,
    chords: [
      [36, 48, 55, 59, 62, 66],
      [31, 43, 50, 54, 57, 62],
      [41, 53, 57, 60, 64, 67],
      [33, 45, 52, 55, 59, 62],
    ],
    bells: [72, 74, 76, 78, 79, 83, 86],
  },
  // Suspended Pentatonic / Quartal glass voicings (delicate crystalline refraction)
  crystal: {
    chordSec: 7.2,
    filterHz: 960,
    bellIntervalSec: 2.8,
    chords: [
      [38, 50, 57, 62, 64, 69],
      [33, 45, 52, 57, 59, 64],
      [35, 47, 54, 59, 62, 66],
      [43, 50, 55, 59, 62, 69],
    ],
    bells: [74, 76, 78, 81, 83, 86, 88],
  },
  // Warm Dorian sub-aquatic swells (Dm9 -> Bbmaj7 -> Gm9 -> Am7)
  "deep-sea": {
    chordSec: 8.5,
    filterHz: 640,
    bellIntervalSec: 3.9,
    chords: [
      [38, 50, 53, 57, 60, 64],
      [34, 46, 53, 57, 58, 62],
      [31, 43, 50, 53, 57, 62],
      [33, 45, 52, 55, 57, 60],
    ],
    bells: [69, 72, 74, 76, 77, 81, 84],
  },
  // Shimmering harmonic overtone series (Fmaj7#11 -> Em9 -> Dmaj9 -> Cmaj9)
  quantum: {
    chordSec: 7.6,
    filterHz: 880,
    bellIntervalSec: 3.1,
    chords: [
      [41, 53, 60, 64, 67, 71],
      [40, 52, 59, 62, 66, 71],
      [38, 50, 57, 61, 64, 69],
      [36, 48, 55, 59, 62, 67],
    ],
    bells: [72, 76, 79, 83, 84, 88, 90],
  },
  // Solemn pure fifths & open octaves (cathedral light shafts)
  cathedral: {
    chordSec: 9.2,
    filterHz: 700,
    bellIntervalSec: 4.4,
    chords: [
      [36, 43, 48, 55, 60, 64],
      [33, 40, 45, 52, 57, 60],
      [41, 48, 53, 57, 60, 65],
      [31, 38, 43, 50, 55, 59],
    ],
    bells: [67, 72, 74, 76, 79, 84],
  },
};

export function resolveMoodForDemo(demoId = "", selectedMood = "auto") {
  const cleanMood = String(selectedMood || "auto").toLowerCase();
  if (cleanMood === "mute") return "mute";
  if (cleanMood !== "auto" && MOOD_HARMONIES[cleanMood]) return cleanMood;
  const cleanDemo = String(demoId || "").replace(/^:/, "");
  return DEMO_MOOD_MAP[cleanDemo] || "cosmic";
}

function midiToHz(midi) {
  return 440.0 * Math.pow(2.0, (midi - 69.0) / 12.0);
}

// Deterministic mulberry32 PRNG so offline renders produce reproducible soundtracks
function makeRng(seed) {
  let a = (seed >>> 0) || 0x6d2b79f5;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// Damped feedback comb filter for warm concert-hall reverb tail
class DampedComb {
  constructor(delaySamples, feedback, damp) {
    this.buf = new Float32Array(Math.max(16, delaySamples));
    this.idx = 0;
    this.feedback = feedback;
    this.damp = damp;
    this.filterStore = 0;
  }

  process(input) {
    const out = this.buf[this.idx];
    this.filterStore = out * (1.0 - this.damp) + this.filterStore * this.damp;
    this.buf[this.idx] = input + this.filterStore * this.feedback;
    this.idx++;
    if (this.idx >= this.buf.length) this.idx = 0;
    return out;
  }
}

// Schroeder allpass diffuser
class AllpassFilter {
  constructor(delaySamples, gain = 0.5) {
    this.buf = new Float32Array(Math.max(16, delaySamples));
    this.idx = 0;
    this.gain = gain;
  }

  process(input) {
    const bufOut = this.buf[this.idx];
    const out = -input + bufOut;
    this.buf[this.idx] = input + bufOut * this.gain;
    this.idx++;
    if (this.idx >= this.buf.length) this.idx = 0;
    return out;
  }
}

/**
 * Synthesize a complete stereo Float32 slow-tempo generative ambient music track.
 * Pure deterministic JS DSP — works identically in Browser and Node.js.
 */
export function synthesizeAmbientTrack({
  durationSec = 10,
  sampleRate = 48000,
  mood = "auto",
  demoId = "",
  seed = 1337,
  volume = 0.72,
  fadeInSec = 1.4,
  fadeOutSec = 1.8,
  seamlessLoop = false,
} = {}) {
  const resolvedMood = resolveMoodForDemo(demoId, mood);
  const totalSamples = Math.max(1, Math.round(durationSec * sampleRate));
  const left = new Float32Array(totalSamples);
  const right = new Float32Array(totalSamples);

  if (resolvedMood === "mute" || volume <= 0.001) {
    return { left, right, sampleRate, durationSec, mood: resolvedMood };
  }

  const preset = MOOD_HARMONIES[resolvedMood] || MOOD_HARMONIES.cosmic;
  const rng = makeRng(
    seed ^
      resolvedMood.split("").reduce((acc, ch) => ((acc << 5) - acc + ch.charCodeAt(0)) | 0, 0)
  );

  // Schedule sparse, unhurried felt-glass bell notes across the timeline
  const bellEvents = [];
  let cursorSec = 0.75 + rng() * 0.9;
  const endGuard = seamlessLoop ? durationSec - 3.2 : durationSec - Math.max(1.2, fadeOutSec * 0.7);
  while (cursorSec < endGuard) {
    const noteMidi = preset.bells[Math.floor(rng() * preset.bells.length)];
    bellEvents.push({
      startSample: Math.floor(cursorSec * sampleRate),
      freq: midiToHz(noteMidi),
      amp: 0.055 + rng() * 0.045,
      pan: (rng() - 0.5) * 1.15, // [-0.575, +0.575]
      decaySec: 3.6 + rng() * 1.8,
    });
    cursorSec += preset.bellIntervalSec * (0.78 + rng() * 0.55);
  }

  // Pre-build continuous oscillator phases for each chord slot & voice so chord crossfades are phase-pure
  const numChords = preset.chords.length;
  const chordFreqs = preset.chords.map((ch) => ch.map(midiToHz));
  // 6 notes per chord: index 0 is deep sub-bass, indices 1..5 are 5-voice warm pad choir (3 unison detunes each)
  const detunes = [0.9968, 1.0, 1.0032];
  const padPan = [-0.52, 0.48, -0.28, 0.36, 0.0];
  const phases = chordFreqs.map((freqs) =>
    freqs.map(() => [rng() * Math.PI * 2, rng() * Math.PI * 2, rng() * Math.PI * 2])
  );

  const invSr = 1.0 / sampleRate;
  const twoPiInvSr = (Math.PI * 2.0) * invSr;
  const chordSec = preset.chordSec;

  // 1-pole warm lowpass filter state for L/R pad bus
  let lpL = 0.0;
  let lpR = 0.0;

  // Stereo Schroeder Cathedral Reverb (prime-scaled delays around 29ms..47ms @ 48kHz, stereo spread +23 samples)
  const scaleD = sampleRate / 48000;
  const combsL = [1433, 1601, 1867, 2053].map((d) => new DampedComb(Math.round(d * scaleD), 0.84, 0.34));
  const combsR = [1459, 1627, 1889, 2081].map((d) => new DampedComb(Math.round(d * scaleD), 0.84, 0.34));
  const apL1 = new AllpassFilter(Math.round(347 * scaleD), 0.5);
  const apL2 = new AllpassFilter(Math.round(113 * scaleD), 0.5);
  const apR1 = new AllpassFilter(Math.round(367 * scaleD), 0.5);
  const apR2 = new AllpassFilter(Math.round(127 * scaleD), 0.5);

  let activeBellStart = 0;

  for (let i = 0; i < totalSamples; i++) {
    const t = i * invSr;

    // Smooth raised-cosine crossfade between current chord and next chord
    const chordPos = t / chordSec;
    const cIdx0 = Math.floor(chordPos) % numChords;
    const cIdx1 = (cIdx0 + 1) % numChords;
    const frac = chordPos - Math.floor(chordPos);
    // Spend first 55% steady on chord 0, then smoothly crossfade over remaining 45% (~3.5s glide!)
    const xfade = frac < 0.55 ? 0.0 : 0.5 - 0.5 * Math.cos(((frac - 0.55) / 0.45) * Math.PI);
    const w0 = Math.cos(xfade * Math.PI * 0.5);
    const w1 = Math.sin(xfade * Math.PI * 0.5);

    let padBusL = 0.0;
    let padBusR = 0.0;
    let subMono = 0.0;

    // Advance phases & accumulate active chords (cIdx0 and, during crossfade, cIdx1)
    for (let slot = 0; slot < 2; slot++) {
      const ci = slot === 0 ? cIdx0 : cIdx1;
      const cw = slot === 0 ? w0 : w1;
      if (cw < 0.0005) continue;

      const freqs = chordFreqs[ci];
      const phArr = phases[ci];

      // Note 0: Deep breathing sub-bass foundation
      const subInc = freqs[0] * twoPiInvSr;
      phArr[0][0] += subInc;
      if (phArr[0][0] > Math.PI * 2) phArr[0][0] -= Math.PI * 2;
      const p0 = phArr[0][0];
      const subWave = Math.sin(p0) * 0.82 + Math.sin(p0 * 2.0) * 0.18;
      subMono += subWave * cw;

      // Notes 1..5: 5-voice warm unison choir pad
      for (let v = 1; v < freqs.length; v++) {
        const baseInc = freqs[v] * twoPiInvSr;
        const vPh = phArr[v];
        let voiceSum = 0.0;
        for (let u = 0; u < 3; u++) {
          vPh[u] += baseInc * detunes[u];
          if (vPh[u] > Math.PI * 2) vPh[u] -= Math.PI * 2;
          const ph = vPh[u];
          // Warm organ/string spectrum: fundamental + soft 2nd + whisper 3rd harmonic
          voiceSum += Math.sin(ph) * 0.68 + Math.sin(ph * 2.0) * 0.23 + Math.sin(ph * 3.0) * 0.09;
        }
        voiceSum *= 0.052 * cw;
        const pan = padPan[(v - 1) % padPan.length] + 0.18 * Math.sin(t * 0.17 + v * 1.3);
        const panAngle = (Math.max(-1, Math.min(1, pan)) + 1.0) * (Math.PI * 0.25);
        padBusL += voiceSum * Math.cos(panAngle);
        padBusR += voiceSum * Math.sin(panAngle);
      }
    }

    // Slow LFO breathing on lowpass filter cutoff (0.085 Hz = ~11.8s per breath!)
    const breath = 0.5 + 0.5 * Math.sin(t * 0.534 - 0.8);
    const cutoffHz = preset.filterHz * (0.62 + 0.68 * breath);
    const alpha = Math.min(0.45, (2.0 * Math.PI * cutoffHz) * invSr);
    lpL += alpha * (padBusL - lpL);
    lpR += alpha * (padBusR - lpR);

    // Sub-bass slow swell
    const subSwell = 0.11 * (0.72 + 0.28 * Math.sin(t * 0.41 + 0.5));
    const drySub = subMono * subSwell;

    // Sparse felt-glass modal bell plucks
    let bellL = 0.0;
    let bellR = 0.0;
    while (
      activeBellStart < bellEvents.length &&
      i - bellEvents[activeBellStart].startSample > bellEvents[activeBellStart].decaySec * sampleRate * 1.6
    ) {
      activeBellStart++;
    }
    for (let b = activeBellStart; b < bellEvents.length; b++) {
      const ev = bellEvents[b];
      const ageSamples = i - ev.startSample;
      if (ageSamples < 0) break;
      const ageSec = ageSamples * invSr;
      if (ageSec > ev.decaySec * 1.6) continue;

      // Soft 38ms felt hammer attack (zero transient click!) + smooth natural modal decay
      const attack = ageSec < 0.038 ? 0.5 - 0.5 * Math.cos((ageSec / 0.038) * Math.PI) : 1.0;
      const env1 = Math.exp(-ageSec / (ev.decaySec * 0.72));
      const env2 = Math.exp(-ageSec / (ev.decaySec * 0.30));
      const env3 = Math.exp(-ageSec / (ev.decaySec * 0.14));
      const w = Math.PI * 2.0 * ev.freq * ageSec;
      const sig =
        (Math.sin(w) * 0.72 * env1 +
          Math.sin(w * 2.0) * 0.20 * env2 +
          Math.sin(w * 3.004) * 0.08 * env3) *
        attack *
        ev.amp;

      const pAng = (ev.pan + 1.0) * (Math.PI * 0.25);
      bellL += sig * Math.cos(pAng);
      bellR += sig * Math.sin(pAng);
    }

    // Feed pad + bells into Lush Stereo Cathedral Reverb (keep sub-bass dry & centered!)
    const revInL = lpL * 0.65 + bellL * 0.95;
    const revInR = lpR * 0.65 + bellR * 0.95;
    let wetL = 0.0;
    let wetR = 0.0;
    for (let c = 0; c < 4; c++) {
      wetL += combsL[c].process(revInL);
      wetR += combsR[c].process(revInR);
    }
    wetL = apL2.process(apL1.process(wetL * 0.24));
    wetR = apR2.process(apR1.process(wetR * 0.24));

    let outL = drySub + lpL * 0.78 + bellL * 0.72 + wetL * 0.54;
    let outR = drySub + lpR * 0.78 + bellR * 0.72 + wetR * 0.54;

    // Master fade-in & fade-out envelope (or smooth loop fade)
    let masterEnv = 1.0;
    if (!seamlessLoop) {
      if (fadeInSec > 0.01 && t < fadeInSec) {
        masterEnv *= 0.5 - 0.5 * Math.cos((t / fadeInSec) * Math.PI);
      }
      const rem = durationSec - t;
      if (fadeOutSec > 0.01 && rem < fadeOutSec) {
        masterEnv *= 0.5 - 0.5 * Math.cos((Math.max(0, rem) / fadeOutSec) * Math.PI);
      }
    }

    // Soft analog-style saturation ceiling so output never clips
    left[i] = Math.tanh(outL * volume * masterEnv * 1.18) * 0.92;
    right[i] = Math.tanh(outR * volume * masterEnv * 1.18) * 0.92;
  }

  // If building a seamless real-time loop buffer, crossfade the final 2.5s tail into the head!
  if (seamlessLoop && durationSec >= 8) {
    const overlap = Math.min(Math.floor(totalSamples * 0.25), Math.floor(2.5 * sampleRate));
    const usable = totalSamples - overlap;
    const loopL = new Float32Array(usable);
    const loopR = new Float32Array(usable);
    loopL.set(left.subarray(0, usable));
    loopR.set(right.subarray(0, usable));
    for (let k = 0; k < overlap; k++) {
      const w = 0.5 - 0.5 * Math.cos((k / overlap) * Math.PI); // 0 -> 1
      loopL[k] = loopL[k] * w + left[usable + k] * (1.0 - w);
      loopR[k] = loopR[k] * w + right[usable + k] * (1.0 - w);
    }
    return {
      left: loopL,
      right: loopR,
      sampleRate,
      durationSec: usable / sampleRate,
      mood: resolvedMood,
    };
  }

  return { left, right, sampleRate, durationSec, mood: resolvedMood };
}

/**
 * Encode stereo Float32 PCM channels into a standard 16-bit RIFF WAV byte buffer.
 */
export function encodeWavBytes(left, right, sampleRate = 48000) {
  const numFrames = Math.min(left.length, right.length);
  const numChannels = 2;
  const bytesPerSample = 2;
  const dataSize = numFrames * numChannels * bytesPerSample;
  const buf = new ArrayBuffer(44 + dataSize);
  const view = new DataView(buf);

  const writeAscii = (off, str) => {
    for (let i = 0; i < str.length; i++) view.setUint8(off + i, str.charCodeAt(i));
  };

  writeAscii(0, "RIFF");
  view.setUint32(4, 36 + dataSize, true);
  writeAscii(8, "WAVE");
  writeAscii(12, "fmt ");
  view.setUint32(16, 16, true); // PCM fmt chunk size
  view.setUint16(20, 1, true); // AudioFormat = 1 (PCM)
  view.setUint16(22, numChannels, true);
  view.setUint32(24, sampleRate, true);
  view.setUint32(28, sampleRate * numChannels * bytesPerSample, true);
  view.setUint16(32, numChannels * bytesPerSample, true);
  view.setUint16(34, 16, true);
  writeAscii(36, "data");
  view.setUint32(40, dataSize, true);

  let offset = 44;
  for (let i = 0; i < numFrames; i++) {
    const l = Math.max(-1, Math.min(1, left[i]));
    const r = Math.max(-1, Math.min(1, right[i]));
    view.setInt16(offset, l < 0 ? Math.round(l * 32768) : Math.round(l * 32767), true);
    view.setInt16(offset + 2, r < 0 ? Math.round(r * 32768) : Math.round(r * 32767), true);
    offset += 4;
  }
  return new Uint8Array(buf);
}

/**
 * Browser Web Audio Controller for Live Preview & MediaRecorder Stream Capture.
 */
export class AmbientAudioController {
  constructor() {
    this.ctx = null;
    this.previewGain = null;
    this.recordGain = null;
    this.recordDest = null;
    this.sourceNode = null;
    this.cachedKey = "";
    this.cachedBuffer = null;
    this.previewEnabled = false;
    this.recordingCount = 0;
    this.mood = "auto";
    this.demoId = "water-scatter";
    this.volume = 0.72;
  }

  ensureContext() {
    if (typeof window === "undefined") return null;
    const AudioCtx = window.AudioContext || window.webkitAudioContext;
    if (!AudioCtx) return null;
    if (!this.ctx) {
      this.ctx = new AudioCtx({ sampleRate: 48000 });
      this.previewGain = this.ctx.createGain();
      this.previewGain.gain.value = 0.0;
      this.previewGain.connect(this.ctx.destination);

      this.recordDest = this.ctx.createMediaStreamDestination();
      this.recordGain = this.ctx.createGain();
      this.recordGain.gain.value = this.volume;
      this.recordGain.connect(this.recordDest);
    }
    if (this.ctx.state === "suspended") {
      this.ctx.resume().catch(() => {});
    }
    return this.ctx;
  }

  effectiveMood() {
    return resolveMoodForDemo(this.demoId, this.mood);
  }

  rebuildLoopSource() {
    const ctx = this.ensureContext();
    if (!ctx) return;
    const resolved = this.effectiveMood();
    if (resolved === "mute" || (!this.previewEnabled && this.recordingCount <= 0)) {
      this.stopSource();
      return;
    }

    const key = `${resolved}@${ctx.sampleRate}`;
    if (this.cachedKey !== key || !this.cachedBuffer) {
      // Synthesize a 34.5s buffer -> crossfades to an exact 32.0s seamless loop
      const track = synthesizeAmbientTrack({
        durationSec: 34.5,
        sampleRate: ctx.sampleRate,
        mood: resolved,
        volume: 0.85,
        seamlessLoop: true,
      });
      const audioBuf = ctx.createBuffer(2, track.left.length, ctx.sampleRate);
      audioBuf.getChannelData(0).set(track.left);
      audioBuf.getChannelData(1).set(track.right);
      this.cachedKey = key;
      this.cachedBuffer = audioBuf;
      this.stopSource();
    }

    if (!this.sourceNode && this.cachedBuffer) {
      const src = ctx.createBufferSource();
      src.buffer = this.cachedBuffer;
      src.loop = true;
      src.connect(this.previewGain);
      src.connect(this.recordGain);
      src.start();
      this.sourceNode = src;
    }

    const now = ctx.currentTime;
    const targetPreview = this.previewEnabled && resolved !== "mute" ? this.volume : 0.0;
    this.previewGain.gain.setTargetAtTime(targetPreview, now, 0.18);
    this.recordGain.gain.setTargetAtTime(resolved !== "mute" ? this.volume : 0.0, now, 0.08);
  }

  stopSource() {
    if (this.sourceNode) {
      try {
        this.sourceNode.stop();
        this.sourceNode.disconnect();
      } catch (_e) {}
      this.sourceNode = null;
    }
  }

  setDemo(demoId) {
    const clean = String(demoId || "").replace(/^:/, "");
    if (this.demoId === clean) return;
    this.demoId = clean;
    if (this.mood === "auto" && (this.previewEnabled || this.recordingCount > 0)) {
      this.rebuildLoopSource();
    }
  }

  setMood(nextMood) {
    this.mood = nextMood;
    this.rebuildLoopSource();
  }

  cycleMood(delta = 1) {
    const idx = Math.max(0, AMBIENT_MOODS.indexOf(this.mood));
    const next = AMBIENT_MOODS[(idx + delta + AMBIENT_MOODS.length) % AMBIENT_MOODS.length];
    this.setMood(next);
    return next;
  }

  setVolume(vol) {
    this.volume = Math.max(0, Math.min(1, Number(vol) || 0));
    if (this.ctx) {
      const now = this.ctx.currentTime;
      const resolved = this.effectiveMood();
      this.previewGain.gain.setTargetAtTime(
        this.previewEnabled && resolved !== "mute" ? this.volume : 0.0,
        now,
        0.08
      );
      this.recordGain.gain.setTargetAtTime(resolved !== "mute" ? this.volume : 0.0, now, 0.08);
    }
  }

  togglePreview(force) {
    this.previewEnabled = typeof force === "boolean" ? force : !this.previewEnabled;
    this.rebuildLoopSource();
    return this.previewEnabled;
  }

  acquireRecordingTrack() {
    if (this.effectiveMood() === "mute") return null;
    const ctx = this.ensureContext();
    if (!ctx || !this.recordDest) return null;
    this.recordingCount++;
    this.rebuildLoopSource();
    const tracks = this.recordDest.stream.getAudioTracks();
    return tracks.length > 0 ? tracks[0] : null;
  }

  releaseRecordingTrack() {
    this.recordingCount = Math.max(0, this.recordingCount - 1);
    if (!this.previewEnabled && this.recordingCount === 0) {
      this.stopSource();
    }
  }
}

export const sharedAmbientAudio = new AmbientAudioController();
