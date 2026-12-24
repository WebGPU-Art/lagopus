// Lagopus Generative Light-Music & Ambient Synthesizer v2 (Zero-Dependency, Browser + Node.js)
// Multi-layered Neo-Classical / Ambient Light Music ("轻音乐") engine (~54-64 BPM) for 3D & VR art videos:
//   1. Felt-Piano & Harp Broken-Chord Arpeggiator (inharmonic string partials, humanized micro-timing, phrase dynamics)
//   2. Lyrical Celesta / Glass-Chime Melodic Motifs (contour-guided stepwise phrases with breathing rests & chord resolution)
//   3. Cantabile Warm String / Flute Singing Counter-Line (smooth portamento + natural vibrato)
//   4. 2-Pole Chamberlin SVF Lush Choir Pad + Stereo Chorus + Deep Breathing Sub-Bass
//   5. Tempo-Synced Stereo Ping-Pong Tape Delay + 6-Comb Stereo Concert Hall Reverb

export const AMBIENT_MOODS = [
  "auto",
  "ethereal",
  "cosmic",
  "crystal",
  "deep-sea",
  "quantum",
  "cathedral",
  "mute",
];

export const AMBIENT_MOOD_LABELS = {
  auto: "AUTO (BY DEMO)",
  ethereal: "ETHEREAL PIANO",
  cosmic: "COSMIC LYDIAN",
  crystal: "CRYSTAL CELESTA",
  "deep-sea": "OCEAN NOCTURNE",
  quantum: "QUANTUM HARP",
  cathedral: "CATHEDRAL CHORAL",
  mute: "MUTE (NO AUDIO)",
};

const DEMO_MOOD_MAP = {
  "calabi-yau-quintic": "ethereal",
  "polytope-120cell": "ethereal",
  "e8-gosset-lattice": "quantum",
  "clifford-duoprism": "ethereal",
  "hyperbolic-4d-honeycomb": "crystal",
  "riemann-minimal-helicoid": "ethereal",
  "blackhole-lens": "cosmic",
  "lorenz-attractor": "ethereal",
  "mesh-nebula": "cosmic",
  "crystal-sculpture": "crystal",
  "prism-chamber": "crystal",
  "kleinian-limit": "crystal",
  "apollonian-twist": "crystal",
  "hyperbolic-dome": "crystal",
  "water-scatter": "deep-sea",
  "curl-aurora": "deep-sea",
  "gyroid-cathedral": "ethereal",
  "cyclone-sphere": "deep-sea",
  "quantum-orbital": "quantum",
  "hopf-fibration": "ethereal",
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
  "escher-lattice": "ethereal",
  "circuit-trench": "quantum",
  "cathedral-glass-vr": "cathedral",
  "torii-lantern-vr": "ethereal",
  "bamboo-mist-vr": "deep-sea",
  "kinetic-orrery-vr": "cosmic",
  "jellyfish-bloom-vr": "deep-sea",
  "christmas-plaza-vr": "crystal",
  "christmas-plaza-202m-vr": "crystal",
  control: "cathedral",
};

// Curated Light-Music ("轻音乐") Harmonic & Rhythmic Presets
// chords: [subBass, lowRoot/Fifth, mid1, mid2, high1, high2]
const MOOD_HARMONIES = {
  // Neo-classical felt piano & celesta waltz/arpeggio (Olafur Arnalds / Joe Hisaishi inspired: Fmaj9 -> C/E -> Dm9 -> Bbmaj7(#11))
  ethereal: {
    bpm: 60,
    beatsPerChord: 8,
    arpStepBeats: 0.5,
    arpPattern: [1, 2, 3, 4, 2, 5, 3, 4],
    filterHz: 980,
    pianoGain: 0.95,
    celestaGain: 0.85,
    leadGain: 0.78,
    padGain: 0.72,
    delayMix: 0.28,
    chords: [
      [41, 53, 57, 60, 64, 67], // Fmaj9
      [40, 52, 55, 60, 64, 67], // C/E
      [38, 50, 57, 60, 64, 69], // Dm9
      [34, 46, 53, 57, 60, 64], // Bbmaj9(#11)
    ],
    scale: [65, 67, 69, 72, 74, 76, 77, 79, 81, 84],
    leadNotes: [69, 67, 65, 64],
  },
  // Expansive Lydian space light music (Cmaj9(#11) -> Gmaj9 -> Fmaj7(#11) -> Am11)
  cosmic: {
    bpm: 56,
    beatsPerChord: 8,
    arpStepBeats: 0.5,
    arpPattern: [1, 2, 4, 3, 2, 5, 3, 4],
    filterHz: 860,
    pianoGain: 0.82,
    celestaGain: 0.88,
    leadGain: 0.85,
    padGain: 0.86,
    delayMix: 0.32,
    chords: [
      [36, 48, 55, 59, 62, 66],
      [31, 43, 50, 54, 57, 62],
      [41, 53, 57, 60, 64, 67],
      [33, 45, 52, 55, 59, 62],
    ],
    scale: [67, 69, 71, 72, 74, 76, 78, 79, 83, 86],
    leadNotes: [71, 69, 67, 64],
  },
  // Sparkling suspended pentatonic celesta & harp filigree (Dadd9 -> Asus4 -> Bm11 -> Gmaj9)
  crystal: {
    bpm: 64,
    beatsPerChord: 8,
    arpStepBeats: 0.5,
    arpPattern: [1, 3, 2, 4, 3, 5, 2, 4],
    filterHz: 1050,
    pianoGain: 0.80,
    celestaGain: 1.0,
    leadGain: 0.68,
    padGain: 0.70,
    delayMix: 0.34,
    chords: [
      [38, 50, 57, 62, 64, 69],
      [33, 45, 52, 57, 59, 64],
      [35, 47, 54, 59, 62, 66],
      [31, 43, 50, 55, 59, 66],
    ],
    scale: [69, 71, 74, 76, 78, 81, 83, 86, 88],
    leadNotes: [74, 73, 71, 69],
  },
  // Serene sub-aquatic nocturne (Dm9 -> Bbmaj7 -> Gm9 -> Am7)
  "deep-sea": {
    bpm: 54,
    beatsPerChord: 8,
    arpStepBeats: 0.75,
    arpPattern: [1, 2, 3, 5, 4, 2, 3, 4],
    filterHz: 720,
    pianoGain: 0.88,
    celestaGain: 0.72,
    leadGain: 0.82,
    padGain: 0.88,
    delayMix: 0.30,
    chords: [
      [38, 50, 53, 57, 60, 64],
      [34, 46, 53, 57, 58, 62],
      [31, 43, 50, 53, 57, 62],
      [33, 45, 52, 55, 57, 60],
    ],
    scale: [65, 67, 69, 72, 74, 76, 77, 81, 84],
    leadNotes: [65, 69, 67, 64],
  },
  // Hypnotic minimalist poly-harmonic harp & glass marimba (Philip Glass / Nils Frahm style: Fmaj7#11 -> Em9 -> Dmaj9 -> Cmaj9)
  quantum: {
    bpm: 66,
    beatsPerChord: 8,
    arpStepBeats: 0.5,
    arpPattern: [1, 2, 4, 2, 3, 5, 4, 3],
    filterHz: 960,
    pianoGain: 0.90,
    celestaGain: 0.92,
    leadGain: 0.74,
    padGain: 0.76,
    delayMix: 0.35,
    chords: [
      [41, 53, 60, 64, 67, 71],
      [40, 52, 59, 62, 66, 71],
      [38, 50, 57, 61, 64, 69],
      [36, 48, 55, 59, 62, 67],
    ],
    scale: [67, 71, 72, 74, 76, 79, 83, 84, 86],
    leadNotes: [72, 71, 69, 67],
  },
  // Luminous sacred choral & soft piano meditation (Cmaj7 -> Am9 -> Fmaj9 -> G6)
  cathedral: {
    bpm: 52,
    beatsPerChord: 8,
    arpStepBeats: 0.75,
    arpPattern: [1, 2, 3, 4, 5, 4, 3, 2],
    filterHz: 780,
    pianoGain: 0.78,
    celestaGain: 0.75,
    leadGain: 0.92,
    padGain: 0.94,
    delayMix: 0.26,
    chords: [
      [36, 48, 55, 59, 60, 64],
      [33, 45, 52, 55, 59, 64],
      [41, 48, 53, 57, 60, 64],
      [31, 43, 50, 55, 59, 64],
    ],
    scale: [64, 67, 69, 71, 72, 74, 76, 79, 84],
    leadNotes: [67, 69, 65, 67],
  },
};

export function resolveMoodForDemo(demoId = "", selectedMood = "auto") {
  const cleanMood = String(selectedMood || "auto").toLowerCase();
  if (cleanMood === "mute") return "mute";
  if (cleanMood !== "auto" && MOOD_HARMONIES[cleanMood]) return cleanMood;
  const cleanDemo = String(demoId || "").replace(/^:/, "");
  return DEMO_MOOD_MAP[cleanDemo] || "ethereal";
}

function midiToHz(midi) {
  return 440.0 * Math.pow(2.0, (midi - 69.0) / 12.0);
}

function hashStr(str) {
  let h = 2166136261 >>> 0;
  for (let i = 0; i < str.length; i++) {
    h ^= str.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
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

// Tempo-synced Stereo Ping-Pong Tape Delay with warm lowpass feedback
class PingPongTapeDelay {
  constructor(delaySamplesL, delaySamplesR, feedback = 0.36, damp = 0.48) {
    this.bufL = new Float32Array(Math.max(32, delaySamplesL));
    this.bufR = new Float32Array(Math.max(32, delaySamplesR));
    this.idxL = 0;
    this.idxR = 0;
    this.feedback = feedback;
    this.damp = damp;
    this.lpL = 0;
    this.lpR = 0;
  }

  process(inL, inR) {
    const rawL = this.bufL[this.idxL];
    const rawR = this.bufR[this.idxR];
    this.lpL = rawL * (1.0 - this.damp) + this.lpL * this.damp;
    this.lpR = rawR * (1.0 - this.damp) + this.lpR * this.damp;
    // Cross-feed L -> R and R -> L for spacious stereo ping-pong echo
    this.bufL[this.idxL] = inL + this.lpR * this.feedback;
    this.bufR[this.idxR] = inR + this.lpL * this.feedback;
    if (++this.idxL >= this.bufL.length) this.idxL = 0;
    if (++this.idxR >= this.bufR.length) this.idxR = 0;
    return [this.lpL, this.lpR];
  }
}

// Modulated fractional delay line for lush stereo pad chorus
class ModulatedChorus {
  constructor(sampleRate) {
    this.sr = sampleRate;
    this.maxLen = Math.max(64, Math.ceil(sampleRate * 0.035));
    this.bufL = new Float32Array(this.maxLen);
    this.bufR = new Float32Array(this.maxLen);
    this.wIdx = 0;
  }

  process(inL, inR, t) {
    this.bufL[this.wIdx] = inL;
    this.bufR[this.wIdx] = inR;
    const baseDelay = this.sr * 0.014;
    const depth = this.sr * 0.0024;
    const dL = baseDelay + Math.sin(t * 2.2) * depth;
    const dR = baseDelay + Math.cos(t * 2.2 + 0.6) * depth;

    const readFrac = (buf, delay) => {
      let r = this.wIdx - delay;
      if (r < 0) r += this.maxLen;
      const i0 = Math.floor(r);
      const frac = r - i0;
      const i1 = i0 + 1 >= this.maxLen ? 0 : i0 + 1;
      return buf[i0] * (1.0 - frac) + buf[i1] * frac;
    };

    const cL = readFrac(this.bufL, dL);
    const cR = readFrac(this.bufR, dR);
    if (++this.wIdx >= this.maxLen) this.wIdx = 0;
    return [inL * 0.72 + cL * 0.36, inR * 0.72 + cR * 0.36];
  }
}

// Pre-render a single expressive Felt-Piano / Harp note into L/R buffers (O(noteDuration), blazingly fast!)
function stampFeltPianoNote(left, right, sampleRate, startSample, freq, vel, pan, sustainSec) {
  const total = left.length;
  if (startSample >= total) return;
  const maxDur = Math.min(total - startSample, Math.floor(sustainSec * 1.45 * sampleRate));
  if (maxDur <= 0) return;

  const invSr = 1.0 / sampleRate;
  const pAng = (Math.max(-1, Math.min(1, pan)) + 1.0) * (Math.PI * 0.25);
  const gainL = Math.cos(pAng) * vel;
  const gainR = Math.sin(pAng) * vel;

  // Piano string inharmonicity coefficient B (warmer in mid-register, sparkling in treble)
  const B = 0.00028;
  const w1 = Math.PI * 2.0 * freq * invSr;
  const w2 = Math.PI * 2.0 * freq * 2.0 * Math.sqrt(1 + 4 * B) * invSr;
  const w3 = Math.PI * 2.0 * freq * 3.0 * Math.sqrt(1 + 9 * B) * invSr;
  const w4 = Math.PI * 2.0 * freq * 4.0 * Math.sqrt(1 + 16 * B) * invSr;

  // Soft 14ms felt-hammer attack (zero click, warm acoustic bloom)
  const atkSamples = Math.max(8, Math.floor(0.014 * sampleRate));
  const bright = 0.45 + 0.55 * Math.min(1.0, vel * 10.0);

  const d1 = Math.exp(-invSr / (sustainSec * 0.88));
  const d2 = Math.exp(-invSr / (sustainSec * 0.46));
  const d3 = Math.exp(-invSr / (sustainSec * 0.24));
  const d4 = Math.exp(-invSr / (sustainSec * 0.11));
  const dThump = Math.exp(-invSr / 0.042);

  let e1 = 1.0, e2 = 0.34 * bright, e3 = 0.14 * bright, e4 = 0.055 * bright, eThump = 0.20;
  let p1 = 0.0, p2 = 0.15, p3 = 0.4, p4 = 0.8;

  for (let k = 0; k < maxDur; k++) {
    const atk = k < atkSamples ? 0.5 - 0.5 * Math.cos((k / atkSamples) * Math.PI) : 1.0;
    // Subtle warm octave-down felt body thump in first 40ms
    const body = Math.sin(p1 * 0.5) * eThump;
    const sig =
      (Math.sin(p1) * e1 +
        Math.sin(p2) * e2 +
        Math.sin(p3) * e3 +
        Math.sin(p4) * e4 +
        body) *
      atk;

    const idx = startSample + k;
    left[idx] += sig * gainL;
    right[idx] += sig * gainR;

    p1 += w1; p2 += w2; p3 += w3; p4 += w4;
    e1 *= d1; e2 *= d2; e3 *= d3; e4 *= d4; eThump *= dThump;
    if (k > atkSamples && e1 < 0.0008) break;
  }
}

// Pre-render a single crystalline Celesta / Glass-Harp melodic note into L/R buffers
function stampCelestaNote(left, right, sampleRate, startSample, freq, vel, pan, decaySec) {
  const total = left.length;
  if (startSample >= total) return;
  const maxDur = Math.min(total - startSample, Math.floor(decaySec * 1.4 * sampleRate));
  if (maxDur <= 0) return;

  const invSr = 1.0 / sampleRate;
  const pAng = (Math.max(-1, Math.min(1, pan)) + 1.0) * (Math.PI * 0.25);
  const gainL = Math.cos(pAng) * vel;
  const gainR = Math.sin(pAng) * vel;

  const w1 = Math.PI * 2.0 * freq * invSr;
  const w2 = Math.PI * 2.0 * freq * 2.0 * invSr;
  const w3 = Math.PI * 2.0 * freq * 4.003 * invSr;
  // Characteristic celesta/glockenspiel non-integer chime partial (5.38x) that fades quickly
  const wChime = Math.PI * 2.0 * freq * 5.38 * invSr;

  const atkSamples = Math.max(6, Math.floor(0.010 * sampleRate));
  const d1 = Math.exp(-invSr / (decaySec * 0.82));
  const d2 = Math.exp(-invSr / (decaySec * 0.35));
  const d3 = Math.exp(-invSr / (decaySec * 0.16));
  const dChime = Math.exp(-invSr / 0.075);

  let e1 = 0.78, e2 = 0.22, e3 = 0.07, eChime = 0.11;
  let p1 = 0.0, p2 = 0.0, p3 = 0.2, pChime = 0.5;

  for (let k = 0; k < maxDur; k++) {
    const atk = k < atkSamples ? 0.5 - 0.5 * Math.cos((k / atkSamples) * Math.PI) : 1.0;
    const sig =
      (Math.sin(p1) * e1 +
        Math.sin(p2) * e2 +
        Math.sin(p3) * e3 +
        Math.sin(pChime) * eChime) *
      atk;

    const idx = startSample + k;
    left[idx] += sig * gainL;
    right[idx] += sig * gainR;

    p1 += w1; p2 += w2; p3 += w3; pChime += wChime;
    e1 *= d1; e2 *= d2; e3 *= d3; eChime *= dChime;
    if (k > atkSamples && e1 < 0.0008) break;
  }
}

/**
 * Synthesize a complete stereo Float32 generative Light-Music ("轻音乐") track.
 * Pure deterministic JS DSP — works identically in Browser and Node.js.
 */
export function synthesizeAmbientTrack({
  durationSec = 10,
  sampleRate = 48000,
  mood = "auto",
  demoId = "",
  seed = 1337,
  volume = 0.72,
  fadeInSec = 1.2,
  fadeOutSec = 1.6,
  seamlessLoop = false,
} = {}) {
  const resolvedMood = resolveMoodForDemo(demoId, mood);
  const totalSamples = Math.max(1, Math.round(durationSec * sampleRate));
  const left = new Float32Array(totalSamples);
  const right = new Float32Array(totalSamples);

  if (resolvedMood === "mute" || volume <= 0.001) {
    return { left, right, sampleRate, durationSec, mood: resolvedMood };
  }

  const preset = MOOD_HARMONIES[resolvedMood] || MOOD_HARMONIES.ethereal;
  const rng = makeRng(seed ^ hashStr(resolvedMood) ^ hashStr(String(demoId || "")));

  const secPerBeat = 60.0 / preset.bpm;
  const chordSec = preset.beatsPerChord * secPerBeat;
  const numChords = preset.chords.length;

  // Separate pre-rendered stereo bus for Piano Arpeggios + Celesta Melodic Phrases
  const pluckBusL = new Float32Array(totalSamples);
  const pluckBusR = new Float32Array(totalSamples);

  const endGuardSec = seamlessLoop
    ? Math.max(1.0, durationSec - 2.6)
    : Math.max(0.8, durationSec - Math.max(0.9, fadeOutSec * 0.55));

  // --- LAYER 1: Felt-Piano / Harp Broken-Chord Arpeggiator ---
  const arpStepSec = preset.arpStepBeats * secPerBeat;
  const pat = preset.arpPattern;
  let arpIdx = 0;
  for (let tArp = 0.18; tArp < endGuardSec; tArp += arpStepSec) {
    const cIdx = Math.floor(tArp / chordSec) % numChords;
    const chord = preset.chords[cIdx];
    const slot = pat[arpIdx % pat.length];
    const baseMidi = chord[Math.min(chord.length - 1, slot)];
    // Occasional octave-up shimmer on weak beats
    const octShift = arpIdx % 8 === 5 && rng() > 0.35 ? 12 : 0;
    const freq = midiToHz(baseMidi + octShift);

    // Expressive bar-level dynamic arch + downbeat gentle accent + subtle humanization
    const inBarFrac = (tArp % (secPerBeat * 4)) / (secPerBeat * 4);
    const phraseArch = 0.76 + 0.24 * Math.sin(inBarFrac * Math.PI);
    const accent = arpIdx % pat.length === 0 ? 1.15 : arpIdx % 2 === 0 ? 0.96 : 0.80;
    const jitterSec = (rng() - 0.5) * 0.012;
    const startSample = Math.max(0, Math.floor((tArp + jitterSec) * sampleRate));
    const vel = (0.062 + rng() * 0.014) * phraseArch * accent * preset.pianoGain;
    // Gentle stereo keyboard spread: lower notes slightly left, higher notes slightly right
    const keyPan = Math.max(-0.55, Math.min(0.55, ((baseMidi + octShift - 58) / 22) * 0.55));

    stampFeltPianoNote(
      pluckBusL,
      pluckBusR,
      sampleRate,
      startSample,
      freq,
      vel,
      keyPan,
      2.35 + rng() * 0.65
    );
    arpIdx++;
  }

  // --- LAYER 2: Lyrical Celesta / Glass-Harp Melodic Motifs (3-5 note stepwise phrases + breathing rests) ---
  const scale = preset.scale;
  let scaleDeg = Math.floor(scale.length * 0.45);
  let melCursorSec = secPerBeat * (1.0 + Math.floor(rng() * 2));
  while (melCursorSec < endGuardSec) {
    const phraseLen = 3 + Math.floor(rng() * 3); // 3..5 notes per lyrical motif
    for (let n = 0; n < phraseLen && melCursorSec < endGuardSec; n++) {
      const isLast = n === phraseLen - 1;
      if (isLast) {
        // Resolve phrase ending gently toward a consonant degree (0, 2, 4, or 6)
        const targets = [0, 2, 4, 6].filter((d) => d < scale.length);
        let best = targets[0];
        for (const cand of targets) {
          if (Math.abs(cand - scaleDeg) < Math.abs(best - scaleDeg)) best = cand;
        }
        scaleDeg = best;
      } else {
        // Stepwise contour motion (-2, -1, +1, +2) with soft center gravity
        const centerPull = scaleDeg > scale.length * 0.7 ? -1 : scaleDeg < scale.length * 0.25 ? 1 : 0;
        const delta = (rng() < 0.72 ? 1 : 2) * (rng() < 0.5 + centerPull * 0.22 ? 1 : -1);
        scaleDeg = Math.max(0, Math.min(scale.length - 1, scaleDeg + delta));
      }

      const midi = scale[scaleDeg];
      const startSample = Math.max(0, Math.floor((melCursorSec + (rng() - 0.5) * 0.01) * sampleRate));
      const contourVel = isLast ? 0.92 : n === 1 ? 1.08 : 0.96;
      const vel = (0.052 + rng() * 0.015) * contourVel * preset.celestaGain;
      const pan = (rng() - 0.5) * 0.75;

      stampCelestaNote(
        pluckBusL,
        pluckBusR,
        sampleRate,
        startSample,
        midiToHz(midi),
        vel,
        pan,
        isLast ? 3.2 : 2.2
      );

      const noteBeats = isLast ? 1.5 + (rng() < 0.5 ? 0.5 : 1.0) : rng() < 0.65 ? 1.0 : 0.5;
      melCursorSec += noteBeats * secPerBeat;
    }
    // Natural breathing rest between phrases (1.5 to 3.0 beats)
    melCursorSec += (1.5 + Math.floor(rng() * 3) * 0.5) * secPerBeat;
  }

  // Pre-build continuous oscillator phases for lush pad & sub-bass
  const chordFreqs = preset.chords.map((ch) => ch.map(midiToHz));
  const leadFreqs = preset.leadNotes.map(midiToHz);
  const detunes = [0.9965, 1.0, 1.0035];
  const padPan = [-0.50, 0.46, -0.26, 0.34, 0.0];
  const phases = chordFreqs.map((freqs) =>
    freqs.map(() => [rng() * Math.PI * 2, rng() * Math.PI * 2, rng() * Math.PI * 2])
  );

  const invSr = 1.0 / sampleRate;
  const twoPiInvSr = Math.PI * 2.0 * invSr;

  // 2-Pole Chamberlin State-Variable Filter (SVF) states for silky L/R pad bus
  let svfLowL = 0.0, svfBandL = 0.0;
  let svfLowR = 0.0, svfBandR = 0.0;

  // Cantabile singing counter-melody state (portamento glide + phase)
  let leadCurHz = leadFreqs[0];
  let leadPhase = rng() * Math.PI * 2;
  const portamentoCoeff = Math.min(1.0, invSr / 0.28);

  // Stereo Chorus + Tempo-Synced Dotted-Eighth Ping-Pong Tape Delay + 6-Comb Concert Hall Reverb
  const chorus = new ModulatedChorus(sampleRate);
  const delaySamplesL = Math.round(secPerBeat * 0.75 * sampleRate);
  const delaySamplesR = Math.round(secPerBeat * 1.0 * sampleRate);
  const tapeDelay = new PingPongTapeDelay(delaySamplesL, delaySamplesR, 0.34, 0.52);

  const scaleD = sampleRate / 48000;
  const combDelaysL = [1361, 1523, 1733, 1931, 2137, 2347];
  const combDelaysR = [1381, 1549, 1759, 1951, 2161, 2377];
  const combsL = combDelaysL.map((d) => new DampedComb(Math.round(d * scaleD), 0.83, 0.36));
  const combsR = combDelaysR.map((d) => new DampedComb(Math.round(d * scaleD), 0.83, 0.36));
  const apL1 = new AllpassFilter(Math.round(347 * scaleD), 0.5);
  const apL2 = new AllpassFilter(Math.round(113 * scaleD), 0.5);
  const apR1 = new AllpassFilter(Math.round(367 * scaleD), 0.5);
  const apR2 = new AllpassFilter(Math.round(127 * scaleD), 0.5);

  // DC blocker states
  let dcPrevInL = 0, dcPrevOutL = 0;
  let dcPrevInR = 0, dcPrevOutR = 0;

  for (let i = 0; i < totalSamples; i++) {
    const t = i * invSr;

    // Smooth raised-cosine crossfade between active chord and next chord
    const chordPos = t / chordSec;
    const cIdx0 = Math.floor(chordPos) % numChords;
    const cIdx1 = (cIdx0 + 1) % numChords;
    const frac = chordPos - Math.floor(chordPos);
    const xfade = frac < 0.62 ? 0.0 : 0.5 - 0.5 * Math.cos(((frac - 0.62) / 0.38) * Math.PI);
    const w0 = Math.cos(xfade * Math.PI * 0.5);
    const w1 = Math.sin(xfade * Math.PI * 0.5);

    let padBusL = 0.0;
    let padBusR = 0.0;
    let subMono = 0.0;

    for (let slot = 0; slot < 2; slot++) {
      const ci = slot === 0 ? cIdx0 : cIdx1;
      const cw = slot === 0 ? w0 : w1;
      if (cw < 0.0005) continue;

      const freqs = chordFreqs[ci];
      const phArr = phases[ci];

      // Deep breathing warm cello/contrabass foundation
      const subInc = freqs[0] * twoPiInvSr;
      phArr[0][0] += subInc;
      if (phArr[0][0] > Math.PI * 2) phArr[0][0] -= Math.PI * 2;
      const p0 = phArr[0][0];
      subMono += (Math.sin(p0) * 0.80 + Math.sin(p0 * 2.0) * 0.16 + Math.sin(p0 * 3.0) * 0.04) * cw;

      // 5-voice warm string/choir pad
      for (let v = 1; v < freqs.length; v++) {
        const baseInc = freqs[v] * twoPiInvSr;
        const vPh = phArr[v];
        let voiceSum = 0.0;
        for (let u = 0; u < 3; u++) {
          vPh[u] += baseInc * detunes[u];
          if (vPh[u] > Math.PI * 2) vPh[u] -= Math.PI * 2;
          const ph = vPh[u];
          voiceSum += Math.sin(ph) * 0.66 + Math.sin(ph * 2.0) * 0.24 + Math.sin(ph * 3.0) * 0.10;
        }
        voiceSum *= 0.042 * cw * preset.padGain;
        const pan = padPan[(v - 1) % padPan.length] + 0.16 * Math.sin(t * 0.19 + v * 1.3);
        const panAngle = (Math.max(-1, Math.min(1, pan)) + 1.0) * (Math.PI * 0.25);
        padBusL += voiceSum * Math.cos(panAngle);
        padBusR += voiceSum * Math.sin(panAngle);
      }
    }

    // 2-Pole Chamberlin SVF Lowpass with slow breathing LFO
    const breath = 0.5 + 0.5 * Math.sin(t * 0.48 - 0.7);
    const cutoffHz = preset.filterHz * (0.68 + 0.62 * breath);
    const fSvf = Math.min(0.32, 2.0 * Math.sin((Math.PI * cutoffHz) * invSr));
    const qDamp = 0.82;

    svfLowL += fSvf * svfBandL;
    const highL = padBusL - svfLowL - qDamp * svfBandL;
    svfBandL += fSvf * highL;

    svfLowR += fSvf * svfBandR;
    const highR = padBusR - svfLowR - qDamp * svfBandR;
    svfBandR += fSvf * highR;

    const [chorusL, chorusR] = chorus.process(svfLowL, svfLowR, t);

    // --- LAYER 3: Cantabile Singing String / Flute Counter-Melody ---
    const targetLeadHz = leadFreqs[cIdx0 % leadFreqs.length];
    leadCurHz += (targetLeadHz - leadCurHz) * portamentoCoeff;
    const vibDepth = 0.0024 * (0.5 + 0.5 * Math.sin(frac * Math.PI));
    const vib = 1.0 + Math.sin(t * 31.4) * vibDepth;
    leadPhase += leadCurHz * vib * twoPiInvSr;
    if (leadPhase > Math.PI * 2) leadPhase -= Math.PI * 2;
    const leadSwell = (0.35 + 0.65 * Math.sin(frac * Math.PI)) * 0.036 * preset.leadGain;
    const leadSig =
      (Math.sin(leadPhase) * 0.74 + Math.sin(leadPhase * 2.0) * 0.20 + Math.sin(leadPhase * 3.0) * 0.06) *
      leadSwell;
    const leadPanAng = (0.18 * Math.sin(t * 0.31) + 1.0) * (Math.PI * 0.25);
    const leadL = leadSig * Math.cos(leadPanAng);
    const leadR = leadSig * Math.sin(leadPanAng);

    // Sub-bass slow swell
    const drySub = subMono * 0.095 * (0.76 + 0.24 * Math.sin(t * 0.39 + 0.4));

    // Pre-rendered Piano Arpeggio + Celesta Melody
    const pL = pluckBusL[i];
    const pR = pluckBusR[i];

    // Stereo Ping-Pong Tape Delay on Piano + Celesta + Lead
    const [dlyL, dlyR] = tapeDelay.process(
      (pL + leadL * 0.6) * preset.delayMix,
      (pR + leadR * 0.6) * preset.delayMix
    );

    // 6-Comb + 2-Allpass Concert Hall Reverb
    const revInL = chorusL * 0.55 + pL * 0.72 + leadL * 0.85 + dlyL * 0.75;
    const revInR = chorusR * 0.55 + pR * 0.72 + leadR * 0.85 + dlyR * 0.75;
    let wetL = 0.0;
    let wetR = 0.0;
    for (let c = 0; c < 6; c++) {
      wetL += combsL[c].process(revInL);
      wetR += combsR[c].process(revInR);
    }
    wetL = apL2.process(apL1.process(wetL * 0.17));
    wetR = apR2.process(apR1.process(wetR * 0.17));

    let mixL = drySub + chorusL * 0.78 + pL * 0.88 + leadL * 0.82 + dlyL * 0.82 + wetL * 0.52;
    let mixR = drySub + chorusR * 0.78 + pR * 0.88 + leadR * 0.82 + dlyR * 0.82 + wetR * 0.52;

    // 18Hz DC blocker
    const outDcL = mixL - dcPrevInL + 0.9975 * dcPrevOutL;
    dcPrevInL = mixL;
    dcPrevOutL = outDcL;
    const outDcR = mixR - dcPrevInR + 0.9975 * dcPrevOutR;
    dcPrevInR = mixR;
    dcPrevOutR = outDcR;

    // Master fade-in & fade-out envelope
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

    left[i] = outDcL * masterEnv;
    right[i] = outDcR * masterEnv;
  }

  // Auto-calibrate musical loudness (~-15 dBFS RMS / ~-2.5 dBFS peak at default volume=0.72) with soft ceiling
  let rawPeak = 0.0;
  for (let i = 0; i < totalSamples; i++) {
    const al = Math.abs(left[i]);
    const ar = Math.abs(right[i]);
    if (al > rawPeak) rawPeak = al;
    if (ar > rawPeak) rawPeak = ar;
  }
  const targetPeak = Math.min(0.88, 0.76 * (volume / 0.72));
  const normGain = rawPeak > 1e-4 ? Math.min(6.0, targetPeak / rawPeak) : 1.0;
  for (let i = 0; i < totalSamples; i++) {
    left[i] = Math.tanh(left[i] * normGain * 1.12) * 0.93;
    right[i] = Math.tanh(right[i] * normGain * 1.12) * 0.93;
  }

  // Seamless loop crossfade when requested
  if (seamlessLoop && durationSec >= 8) {
    const overlap = Math.min(Math.floor(totalSamples * 0.25), Math.floor(2.5 * sampleRate));
    const usable = totalSamples - overlap;
    const loopL = new Float32Array(usable);
    const loopR = new Float32Array(usable);
    loopL.set(left.subarray(0, usable));
    loopR.set(right.subarray(0, usable));
    for (let k = 0; k < overlap; k++) {
      const w = 0.5 - 0.5 * Math.cos((k / overlap) * Math.PI);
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
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true);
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

    const key = `${resolved}:${this.demoId}@${ctx.sampleRate}`;
    if (this.cachedKey !== key || !this.cachedBuffer) {
      const track = synthesizeAmbientTrack({
        durationSec: 34.5,
        sampleRate: ctx.sampleRate,
        mood: resolved,
        demoId: this.demoId,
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
    if ((this.previewEnabled || this.recordingCount > 0) && this.effectiveMood() !== "mute") {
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
