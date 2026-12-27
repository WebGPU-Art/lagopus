// Lagopus Generative Multi-Algorithm Light-Music & Ambient Synthesizer v3 (Zero-Dependency, Browser + Node.js)
// Combines 6 computer-music composition algorithms with 7 physical-modeling / FM / additive instruments
// and a 4x4 Unitary Walsh-Hadamard Feedback Delay Network (FDN) + Dual-Grain Octave-Up Shimmer Reverb:
//
// Composition Algorithms:
//   1. Bjorklund's Euclidean Rhythm Generator E(k, n, rot) — organic polyrhythmic pulse lattices
//   2. Neo-Riemannian Tonnetz Walk (P / L / R / S parsimonious voice-leading) — floating cinematic chord journeys
//   3. Arvo Pärt Tintinnabuli Dual-Voice Counterpoint (stepwise M-voice + triad-locked T-voice bells)
//   4. Brian Eno Incommensurable Prime-Length Phasing Loops ("Music for Airports" non-repeating phase constellations)
//   5. Voss-McCartney 1/f Pink-Noise Fractal Melodic & Dynamic Contour Generator (self-similar musical arches)
//   6. 3/4 Waltz & Invertible Canon Sequencers (festive music-box waltz & mathematical baroque counterpoint)
//
// Physical-Modeling, FM & Spectral Instruments:
//   - Jaffe-Smith Fractional-Delay Allpass Karplus-Strong Plucked Harp / Lute / Japanese Koto
//   - John Chowning Multi-Ratio FM Synthesis: Vintage Rhodes Tine EP, Rosewood/Glass Marimba, Tibetan Singing Bowl
//   - Breathy Bamboo Shakuhachi / Bowed Solo Voice with delayed vibrato & chiff
//   - Inharmonic Acoustic Felt Piano & Crystalline Music-Box Celesta
//   - 2-Pole Chamberlin SVF Choir/String Pad + Modulated Stereo Chorus + Hadamard FDN Shimmer Reverb

export const AMBIENT_MOODS = [
  "auto",
  "ethereal",
  "cosmic",
  "crystal",
  "deep-sea",
  "quantum",
  "cathedral",
  "zen-garden",
  "music-box",
  "cyber-pulse",
  "singing-bowl",
  "baroque-lute",
  "aurora-shimmer",
  "mute",
];

export const AMBIENT_MOOD_LABELS = {
  auto: "AUTO (BY DEMO)",
  ethereal: "ETHEREAL PIANO",
  cosmic: "ENO SPACE PHASING",
  crystal: "EUCLIDEAN HARP",
  "deep-sea": "OCEAN MARIMBA",
  quantum: "MINIMALIST PULSE",
  cathedral: "TINTINNABULI CHOIR",
  "zen-garden": "ZEN KOTO & FLUTE",
  "music-box": "WINTER WALTZ BOX",
  "cyber-pulse": "DORIAN SYNTH ARP",
  "singing-bowl": "TIBETAN BOWL",
  "baroque-lute": "CANON LUTE & HARP",
  "aurora-shimmer": "GLACIAL SHIMMER",
  mute: "MUTE (NO AUDIO)",
};

const DEMO_MOOD_MAP = {
  // High-dimensional & mathematical manifolds (preserve backward-compatible tested mappings + new styles)
  "calabi-yau-quintic": "ethereal",
  "polytope-120cell": "ethereal",
  "e8-gosset-lattice": "quantum",
  "clifford-duoprism": "baroque-lute",
  "hyperbolic-4d-honeycomb": "crystal",
  "riemann-minimal-helicoid": "baroque-lute",
  "hopf-fibration": "baroque-lute",
  "lorenz-attractor": "ethereal",
  "escher-lattice": "baroque-lute",
  "spatial-cards-showcase-vr": "music-box",

  // Cosmic, astrophysical & megastructures
  "blackhole-lens": "cosmic",
  "mesh-nebula": "cosmic",
  "dyson-orb-360": "cosmic",
  "nebula-flight": "aurora-shimmer",
  "kinetic-orrery-vr": "baroque-lute",

  // Crystalline, fractal & mirror vaults
  "crystal-sculpture": "crystal",
  "prism-chamber": "crystal",
  "kleinian-limit": "crystal",
  "sierpinski-vault": "crystal",
  "apollonian-twist": "singing-bowl",
  "hyperbolic-dome": "crystal",
  "mirror-lattice-360": "cyber-pulse",

  // Oceanic, bioluminescent & polar aurora
  "water-scatter": "deep-sea",
  "curl-aurora": "deep-sea",
  "cyclone-sphere": "deep-sea",
  "voronoi-cavern": "deep-sea",
  "gyroid-reef": "deep-sea",
  "biolum-abyss-360": "aurora-shimmer",
  "jellyfish-bloom-vr": "aurora-shimmer",

  // Quantum, algorithmic & cybernetic circuits
  "quantum-orbital": "quantum",
  "quaternion-julia": "quantum",
  "fractal-zoom": "quantum",
  "dsl-kaleido-prism": "cyber-pulse",
  "truchet-tubes": "cyber-pulse",
  "circuit-trench": "cyber-pulse",

  // Sacred cathedrals, sanctuaries & meditation
  "tyndall-beams": "cathedral",
  "ribbon-prism": "cathedral",
  "apollonian-cathedral": "cathedral",
  "mandelbox-vault": "cathedral",
  "menger-tunnel": "cathedral",
  "cathedral-glass-vr": "cathedral",
  "gyroid-cathedral": "ethereal",
  "kaliset-sanctuary": "singing-bowl",
  "schottky-arch": "singing-bowl",
  control: "cathedral",

  // East-Asian Zen nature, Immortal Xianxia swords & Festive winter plaza
  "torii-lantern-vr": "zen-garden",
  "bamboo-mist-vr": "zen-garden",
  "alpine-forest-vr": "zen-garden",
  "xianxia-sword-array-vr": "zen-garden",
  "celestial-star-palace-vr": "singing-bowl",
  "oneill-ringworld-dock-vr": "cosmic",
  "hyper-knot-geodesics-vr": "baroque-lute",
  "christmas-plaza-vr": "music-box",
  "christmas-plaza-202m-vr": "music-box",
};

// ============================================================================
// 1. ALGORITHMIC COMPOSITION PRIMITIVES (Exported for Deterministic Testing)
// ============================================================================

/**
 * Bjorklund's Euclidean Rhythm Algorithm E(pulses, steps, rotation).
 * Distributes `pulses` onsets as evenly as possible across `steps` slots.
 */
export function buildEuclideanRhythm(pulses, steps, rotation = 0) {
  const n = Math.max(1, Math.floor(steps));
  const k = Math.max(0, Math.min(n, Math.floor(pulses)));
  if (k === 0) return new Array(n).fill(0);
  if (k === n) return new Array(n).fill(1);

  const out = new Array(n);
  const rot = ((Math.floor(rotation) % n) + n) % n;
  for (let i = 0; i < n; i++) {
    out[(i + rot) % n] = (i * k) % n < k ? 1 : 0;
  }
  return out;
}

/**
 * Neo-Riemannian Tonnetz Triad Transformations (P, L, R, S, N).
 * Preserves 1-2 common tones while shifting the remaining voice by 1-2 semitones.
 */
export function applyNeoRiemannianStep(triad, op) {
  const r = ((triad.root % 12) + 12) % 12;
  const isMaj = triad.quality === "maj";
  switch (op) {
    case "P": // Parallel: C maj <-> C min
      return { root: r, quality: isMaj ? "min" : "maj" };
    case "L": // Leading-tone exchange: C maj -> E min, E min -> C maj
      return isMaj
        ? { root: (r + 4) % 12, quality: "min" }
        : { root: (r + 8) % 12, quality: "maj" };
    case "R": // Relative: C maj -> A min, A min -> C maj
      return isMaj
        ? { root: (r + 9) % 12, quality: "min" }
        : { root: (r + 3) % 12, quality: "maj" };
    case "S": // Slide (shares third): C maj -> C# min, C# min -> C maj
      return isMaj
        ? { root: (r + 1) % 12, quality: "min" }
        : { root: (r + 11) % 12, quality: "maj" };
    case "N": // Nebenverwandt (RLP): C maj <-> F min
    default:
      return isMaj
        ? { root: (r + 5) % 12, quality: "min" }
        : { root: (r + 7) % 12, quality: "maj" };
  }
}

function triadToAmbientVoicing(triad, prevVoicing = null) {
  const r = ((triad.root % 12) + 12) % 12;
  const isMaj = triad.quality === "maj";
  const third = (r + (isMaj ? 4 : 3)) % 12;
  const fifth = (r + 7) % 12;
  const seventh = (r + (isMaj ? 11 : 10)) % 12;
  const ninth = (r + 2) % 12;

  // Sub-bass in MIDI [31..42], low root/fifth in [43..54]
  let sub = 36 + (r >= 7 ? r - 12 : r);
  if (sub < 31) sub += 12;
  const lowAnchor = sub + 12;

  // Place upper 4 voices smoothly near [53..70] with minimal jump from prevVoicing
  const targetCenters = prevVoicing ? prevVoicing.slice(2) : [55, 60, 64, 69];
  const pcs = [third, fifth, seventh, ninth];
  const upper = pcs.map((pc, idx) => {
    const center = targetCenters[idx] || 56 + idx * 4;
    let best = 48 + pc;
    let bestDist = 999;
    for (let oct = 3; oct <= 6; oct++) {
      const cand = oct * 12 + pc;
      if (cand < 50 || cand > 74) continue;
      const d = Math.abs(cand - center);
      if (d < bestDist) {
        bestDist = d;
        best = cand;
      }
    }
    return best;
  });
  upper.sort((a, b) => a - b);
  // Ensure distinct strictly ascending pitches
  for (let i = 1; i < upper.length; i++) {
    if (upper[i] <= upper[i - 1]) upper[i] += 12;
  }
  return [sub, lowAnchor, ...upper];
}

export function generateNeoRiemannianProgression(
  rootPc = 5,
  initialQuality = "maj",
  numChords = 8,
  rng = Math.random,
  allowedOps = ["R", "L", "P", "R", "L"]
) {
  let cur = { root: rootPc, quality: initialQuality };
  const chords = [];
  const triads = [];
  let prevVoicing = null;
  for (let i = 0; i < numChords; i++) {
    if (i > 0) {
      // Return close to home triad on final chord for smooth cycle closure
      const op =
        i === numChords - 1
          ? cur.quality !== initialQuality
            ? "R"
            : "L"
          : allowedOps[Math.floor(rng() * allowedOps.length)];
      const next = applyNeoRiemannianStep(cur, op);
      cur = next;
    }
    triads.push({ ...cur });
    const v = triadToAmbientVoicing(cur, prevVoicing);
    prevVoicing = v;
    chords.push(v);
  }
  return { chords, triads };
}

/**
 * Arvo Pärt Tintinnabuli T-Voice Generator.
 * Locks onto the `position`-th (1st or 2nd) triad pitch strictly above/below `melodyMidi`.
 */
export function computeTintinnabuliVoice(
  melodyMidi,
  triadPitchClasses,
  position = 1,
  direction = "alternating",
  stepIndex = 0
) {
  const pcs = new Set(triadPitchClasses.map((p) => ((p % 12) + 12) % 12));
  const goUp =
    direction === "up" ? true : direction === "down" ? false : stepIndex % 2 === 0;
  const rank = Math.max(1, Math.min(3, Math.floor(position)));
  let found = 0;
  if (goUp) {
    for (let m = melodyMidi + 1; m <= melodyMidi + 28; m++) {
      if (pcs.has(m % 12)) {
        found++;
        if (found === rank) return m;
      }
    }
  } else {
    for (let m = melodyMidi - 1; m >= melodyMidi - 28; m--) {
      if (pcs.has(m % 12)) {
        found++;
        if (found === rank) return m;
      }
    }
  }
  return melodyMidi + (goUp ? 7 : -5);
}

/**
 * Voss-McCartney 1/f Pink-Noise Fractal Generator (6 octaves).
 * Produces self-similar [-1, 1] contours matching human melodic & dynamic statistics.
 */
export class VossPinkNoise {
  constructor(rng) {
    this.rng = rng;
    this.octaves = 6;
    this.rows = new Float32Array(this.octaves);
    this.counter = 0;
    for (let i = 0; i < this.octaves; i++) {
      this.rows[i] = this.rng() * 2 - 1;
    }
  }

  next() {
    this.counter = (this.counter + 1) & 0x3f;
    let c = this.counter;
    let tz = 0;
    if (c !== 0) {
      while ((c & 1) === 0 && tz < this.octaves - 1) {
        tz++;
        c >>= 1;
      }
      this.rows[tz] = this.rng() * 2 - 1;
    }
    let sum = this.rng() * 2 - 1;
    for (let i = 0; i < this.octaves; i++) sum += this.rows[i];
    return sum / (this.octaves + 1);
  }
}

// ============================================================================
// 2. DIVERSE STYLE & ALGORITHM CATALOG (12 Curated Musical Worlds)
// ============================================================================
const MOOD_HARMONIES = {
  // 1. Neo-Classical Felt Piano & Cello (Neo-Riemannian Tonnetz + 1/f Pink-Noise Fractal Motif)
  ethereal: {
    algorithm: "neo-riemannian",
    bpm: 60,
    beatsPerChord: 8,
    euclidArp: [5, 8],
    arpStepBeats: 0.5,
    arpInstrument: "piano",
    melodyInstrument: "celesta",
    soloInstrument: "strings",
    filterHz: 960,
    pianoGain: 0.94,
    celestaGain: 0.84,
    leadGain: 0.78,
    padGain: 0.72,
    delayMix: 0.28,
    shimmerGain: 0.08,
    tonnetzRoot: 5, // F major / D minor Tonnetz neighborhood
    tonnetzQuality: "maj",
    tonnetzOps: ["R", "L", "P", "R"],
    chords: [
      [41, 53, 57, 60, 64, 67],
      [40, 52, 55, 60, 64, 67],
      [38, 50, 57, 60, 64, 69],
      [34, 46, 53, 57, 60, 64],
    ],
    scale: [65, 67, 69, 72, 74, 76, 77, 79, 81, 84],
    leadNotes: [69, 67, 65, 64],
  },

  // 2. Brian Eno Incommensurable Tape-Loop Space Phasing + FM Rhodes + FDN Octave Shimmer
  cosmic: {
    algorithm: "eno-phasing",
    bpm: 54,
    beatsPerChord: 10,
    euclidArp: [3, 8],
    arpStepBeats: 0.75,
    arpInstrument: "rhodes",
    melodyInstrument: "singing-bowl",
    soloInstrument: "strings",
    filterHz: 860,
    pianoGain: 0.84,
    celestaGain: 0.88,
    leadGain: 0.82,
    padGain: 0.88,
    delayMix: 0.34,
    shimmerGain: 0.22,
    chords: [
      [36, 48, 55, 59, 62, 66], // Cmaj9(#11) Lydian
      [31, 43, 50, 54, 57, 62], // Gmaj9
      [41, 53, 57, 60, 64, 67], // Fmaj9(#11)
      [33, 45, 52, 55, 59, 64], // Am9
    ],
    scale: [60, 64, 66, 67, 71, 74, 76, 78, 79, 83],
    leadNotes: [71, 69, 67, 64],
    enoPeriodsSec: [4.7, 6.3, 8.9, 11.3, 14.1, 17.3],
  },

  // 3. Euclidean Polyrhythmic Concert Harp & Celesta Filigree E(5,12) x E(7,16)
  crystal: {
    algorithm: "euclidean-poly",
    bpm: 64,
    beatsPerChord: 8,
    euclidArp: [7, 12],
    euclidCounter: [5, 16],
    arpStepBeats: 0.5,
    arpInstrument: "harp",
    melodyInstrument: "celesta",
    soloInstrument: "strings",
    filterHz: 1080,
    pianoGain: 0.88,
    celestaGain: 0.96,
    leadGain: 0.66,
    padGain: 0.68,
    delayMix: 0.34,
    shimmerGain: 0.14,
    chords: [
      [38, 50, 57, 62, 64, 69], // Dadd9
      [33, 45, 52, 57, 59, 64], // Asus4(9)
      [35, 47, 54, 59, 62, 66], // Bm11
      [31, 43, 50, 55, 59, 66], // Gmaj9
    ],
    scale: [69, 71, 74, 76, 78, 81, 83, 86, 88],
    leadNotes: [74, 73, 71, 69],
  },

  // 4. Oceanic Lydian-Dominant Glass Marimba & Vintage Rhodes Nocturne
  "deep-sea": {
    algorithm: "neo-riemannian",
    bpm: 52,
    beatsPerChord: 8,
    euclidArp: [5, 12],
    arpStepBeats: 0.5,
    arpInstrument: "rhodes",
    melodyInstrument: "marimba",
    soloInstrument: "flute",
    filterHz: 720,
    pianoGain: 0.86,
    celestaGain: 0.84,
    leadGain: 0.80,
    padGain: 0.90,
    delayMix: 0.32,
    shimmerGain: 0.12,
    tonnetzRoot: 2, // D minor / Bb major / G minor sub-aquatic drifts
    tonnetzQuality: "min",
    tonnetzOps: ["R", "P", "L", "S"],
    chords: [
      [38, 50, 53, 57, 60, 64],
      [34, 46, 53, 57, 58, 62],
      [31, 43, 50, 53, 57, 62],
      [33, 45, 52, 55, 57, 60],
    ],
    scale: [62, 65, 67, 69, 72, 74, 76, 77, 81, 84],
    leadNotes: [65, 69, 67, 64],
  },

  // 5. Steve Reich / Philip Glass Minimalist Polyrhythmic Marimba & Pluck Phasing
  quantum: {
    algorithm: "euclidean-poly",
    bpm: 72,
    beatsPerChord: 8,
    euclidArp: [5, 8],
    euclidCounter: [7, 12],
    arpStepBeats: 0.5,
    arpInstrument: "marimba",
    melodyInstrument: "harp",
    soloInstrument: "strings",
    filterHz: 960,
    pianoGain: 0.92,
    celestaGain: 0.90,
    leadGain: 0.70,
    padGain: 0.74,
    delayMix: 0.36,
    shimmerGain: 0.10,
    chords: [
      [41, 53, 60, 64, 67, 71], // Fmaj7#11
      [40, 52, 59, 62, 66, 71], // Em9
      [38, 50, 57, 61, 64, 69], // Dmaj9
      [36, 48, 55, 59, 62, 67], // Cmaj9
    ],
    scale: [67, 71, 72, 74, 76, 79, 83, 84, 86],
    leadNotes: [72, 71, 69, 67],
  },

  // 6. Arvo Pärt Tintinnabuli Sacred Bell Counterpoint & Cathedral Choir
  cathedral: {
    algorithm: "tintinnabuli",
    bpm: 50,
    beatsPerChord: 8,
    euclidArp: [3, 8],
    arpStepBeats: 0.75,
    arpInstrument: "piano",
    melodyInstrument: "singing-bowl",
    soloInstrument: "strings",
    filterHz: 780,
    pianoGain: 0.76,
    celestaGain: 0.86,
    leadGain: 0.92,
    padGain: 0.96,
    delayMix: 0.26,
    shimmerGain: 0.20,
    triadPcs: [
      [9, 0, 4], // A minor triad (Spiegel im Spiegel / Für Alina spirit)
      [5, 9, 0], // F major
      [0, 4, 7], // C major
      [7, 11, 2], // G major
    ],
    chords: [
      [33, 45, 52, 57, 60, 64], // Am
      [41, 48, 53, 57, 60, 64], // Fmaj7
      [36, 48, 55, 59, 60, 64], // Cmaj7
      [31, 43, 50, 55, 59, 62], // G
    ],
    scale: [60, 62, 64, 65, 67, 69, 71, 72, 74, 76, 79, 81],
    leadNotes: [69, 65, 67, 62],
  },

  // 7. NEW: Japanese Hirajoshi Pentatonic Koto & Bamboo Shakuhachi Zen Garden
  "zen-garden": {
    algorithm: "eno-phasing",
    bpm: 52,
    beatsPerChord: 8,
    euclidArp: [3, 8],
    arpStepBeats: 0.75,
    arpInstrument: "koto",
    melodyInstrument: "singing-bowl",
    soloInstrument: "flute",
    filterHz: 680,
    pianoGain: 0.92,
    celestaGain: 0.76,
    leadGain: 0.95,
    padGain: 0.62,
    delayMix: 0.30,
    shimmerGain: 0.08,
    // D Hirajoshi / Kumoi modal harmony (D - E - F - A - Bb)
    chords: [
      [38, 50, 57, 58, 62, 64], // Dm(add b6, 9)
      [34, 46, 53, 57, 62, 65], // Bbmaj7
      [31, 43, 50, 57, 58, 62], // Gm9
      [33, 45, 52, 57, 62, 64], // Asus4(9)
    ],
    // Exact Hirajoshi pentatonic intervals: D, E, F, A, Bb across 2.5 octaves
    scale: [62, 64, 65, 69, 70, 74, 76, 77, 81, 82, 86],
    leadNotes: [69, 65, 64, 62],
    enoPeriodsSec: [3.9, 5.7, 7.3, 10.7, 13.1],
  },

  // 8. NEW: Festive 3/4 Winter Celesta Music-Box & Harp Waltz (for Christmas Plaza VR!)
  "music-box": {
    algorithm: "waltz-3-4",
    bpm: 84, // Gentle 3/4 Viennese / Tchaikovsky Nutcracker music-box waltz (~28 dotted-half bars/min)
    beatsPerChord: 6, // Two 3/4 bars per chord
    arpStepBeats: 1.0,
    arpInstrument: "harp",
    melodyInstrument: "celesta",
    soloInstrument: "flute",
    filterHz: 1120,
    pianoGain: 0.88,
    celestaGain: 1.02,
    leadGain: 0.72,
    padGain: 0.70,
    delayMix: 0.30,
    shimmerGain: 0.16,
    chords: [
      [39, 51, 58, 63, 67, 70], // Ebmaj7
      [36, 48, 55, 60, 63, 67], // Cm7
      [32, 44, 51, 56, 60, 63], // Abmaj7
      [34, 46, 53, 58, 62, 65], // Bb6/9
      [31, 43, 50, 55, 58, 63], // Gm7(b13)
      [32, 44, 51, 56, 60, 67], // Abmaj9
    ],
    scale: [67, 68, 70, 72, 74, 75, 77, 79, 80, 82, 84, 87],
    leadNotes: [70, 67, 68, 65, 67, 63],
  },

  // 9. NEW: Dorian Euclidean Synth & Rhodes Pulse (Vangelis / Berlin-School)
  "cyber-pulse": {
    algorithm: "euclidean-poly",
    bpm: 76,
    beatsPerChord: 8,
    euclidArp: [5, 16],
    euclidCounter: [3, 8],
    arpStepBeats: 0.25, // Crisp 16th-note Euclidean pulse grid!
    arpInstrument: "rhodes",
    melodyInstrument: "marimba",
    soloInstrument: "strings",
    filterHz: 1040,
    pianoGain: 0.88,
    celestaGain: 0.84,
    leadGain: 0.80,
    padGain: 0.86,
    delayMix: 0.38,
    shimmerGain: 0.16,
    // C# / D Dorian sci-fi progression (Dm9 -> G13sus -> Cmaj9 -> Am11)
    chords: [
      [38, 50, 57, 60, 64, 69],
      [31, 43, 53, 57, 60, 64],
      [36, 48, 55, 59, 62, 67],
      [33, 45, 52, 55, 60, 64],
    ],
    scale: [62, 64, 65, 67, 69, 71, 72, 74, 76, 79, 81],
    leadNotes: [69, 71, 67, 64],
  },

  // 10. NEW: Himalayan Bronze Singing Bowl & Eno Overtone Meditation
  "singing-bowl": {
    algorithm: "eno-phasing",
    bpm: 48,
    beatsPerChord: 10,
    euclidArp: [3, 11],
    arpStepBeats: 1.0,
    arpInstrument: "singing-bowl",
    melodyInstrument: "harp",
    soloInstrument: "flute",
    filterHz: 700,
    pianoGain: 0.90,
    celestaGain: 0.78,
    leadGain: 0.72,
    padGain: 0.82,
    delayMix: 0.28,
    shimmerGain: 0.20,
    chords: [
      [36, 48, 55, 60, 62, 67], // C5add9 open fifths
      [38, 50, 57, 62, 64, 69], // D5add9
      [41, 53, 60, 64, 67, 72], // Fmaj7
      [31, 43, 50, 55, 62, 67], // G5add9
    ],
    scale: [60, 62, 64, 67, 69, 72, 74, 76, 79, 81],
    leadNotes: [67, 69, 64, 62],
    enoPeriodsSec: [4.3, 6.7, 9.7, 12.7, 16.3],
  },

  // 11. NEW: Mathematical Baroque Lute & Harp Canon (Tintinnabuli + Invertible Counterpoint)
  "baroque-lute": {
    algorithm: "canon-counterpoint",
    bpm: 66,
    beatsPerChord: 8,
    euclidArp: [6, 8],
    arpStepBeats: 0.5,
    arpInstrument: "koto", // Plucked lute/harpsichord-harp waveguide
    melodyInstrument: "harp",
    soloInstrument: "strings",
    filterHz: 940,
    pianoGain: 0.90,
    celestaGain: 0.88,
    leadGain: 0.78,
    padGain: 0.68,
    delayMix: 0.24,
    shimmerGain: 0.06,
    triadPcs: [
      [7, 10, 2], // G minor
      [3, 7, 10], // Eb major
      [0, 3, 7],  // C minor
      [2, 6, 9],  // D major
    ],
    chords: [
      [31, 43, 50, 55, 58, 62], // Gm
      [39, 51, 55, 58, 63, 67], // Ebmaj7
      [36, 48, 55, 60, 63, 67], // Cm7
      [38, 50, 54, 57, 62, 66], // D7(no7)/D
    ],
    // G Harmonic/Melodic minor Baroque scale
    scale: [62, 63, 66, 67, 69, 70, 72, 74, 75, 78, 79, 82],
    leadNotes: [67, 70, 63, 66],
  },

  // 12. NEW: Nordic Glacial Rhodes & Angelic FDN Octave Shimmer
  "aurora-shimmer": {
    algorithm: "neo-riemannian",
    bpm: 54,
    beatsPerChord: 8,
    euclidArp: [5, 12],
    arpStepBeats: 0.5,
    arpInstrument: "rhodes",
    melodyInstrument: "celesta",
    soloInstrument: "flute",
    filterHz: 880,
    pianoGain: 0.84,
    celestaGain: 0.90,
    leadGain: 0.84,
    padGain: 0.92,
    delayMix: 0.34,
    shimmerGain: 0.24,
    tonnetzRoot: 8, // Ab major / F minor / C minor Nordic shifts
    tonnetzQuality: "maj",
    tonnetzOps: ["L", "R", "S", "P"],
    chords: [
      [32, 44, 51, 56, 60, 63],
      [41, 53, 56, 60, 63, 68],
      [39, 51, 55, 58, 63, 67],
      [37, 49, 56, 60, 63, 68],
    ],
    scale: [63, 65, 67, 68, 70, 72, 75, 77, 79, 80, 84],
    leadNotes: [68, 67, 70, 65],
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

function makeRng(seed) {
  let a = (seed >>> 0) || 0x6d2b79f5;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// ============================================================================
// 3. SPATIAL REVERB & EFFECTS: 4x4 Hadamard FDN + Octave-Up Shimmer Reverb
// ============================================================================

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
    this.bufL[this.idxL] = inL + this.lpR * this.feedback;
    this.bufR[this.idxR] = inR + this.lpL * this.feedback;
    if (++this.idxL >= this.bufL.length) this.idxL = 0;
    if (++this.idxR >= this.bufR.length) this.idxR = 0;
    return [this.lpL, this.lpR];
  }
}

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

/**
 * 4-Channel Unitary Walsh-Hadamard Feedback Delay Network (FDN) + Dual-Grain Octave-Up Shimmer.
 * Simulates dense, non-metallic acoustic concert halls with optional angelic +12st shimmer bloom.
 */
class HadamardFdnShimmerReverb {
  constructor(sampleRate, { decay = 0.86, damp = 0.34, shimmerGain = 0.14 } = {}) {
    const scale = sampleRate / 48000;
    // 4 mutually prime FDN tank lengths + 2 input diffusers
    const lengths = [1493, 1877, 2311, 2803].map((d) => Math.max(32, Math.round(d * scale)));
    this.bufs = lengths.map((len) => new Float32Array(len));
    this.idxs = [0, 0, 0, 0];
    this.lp = [0, 0, 0, 0];
    this.decay = decay;
    this.damp = damp;
    this.shimmerGain = shimmerGain;

    // Dual-grain Hann-windowed 2.0x (octave-up) pitch shifter buffer
    this.grainLen = Math.max(256, Math.round(2048 * scale));
    this.sBufSize = this.grainLen * 2;
    this.sBuf = new Float32Array(this.sBufSize);
    this.sWrite = 0;
    this.grainPhase = 0;
    this.shimLp = 0;
  }

  readPitchGrain(phase01) {
    // At 2.0x octave-up, read pointer advances twice as fast as write pointer -> delay shrinks from grainLen to 0
    const delay = (1.0 - phase01) * this.grainLen;
    let r = this.sWrite - delay;
    if (r < 0) r += this.sBufSize;
    const i0 = Math.floor(r) % this.sBufSize;
    const frac = r - Math.floor(r);
    const i1 = (i0 + 1) % this.sBufSize;
    const sample = this.sBuf[i0] * (1.0 - frac) + this.sBuf[i1] * frac;
    const hann = 0.5 - 0.5 * Math.cos(phase01 * Math.PI * 2);
    return sample * hann;
  }

  process(inL, inR) {
    const b0 = this.bufs[0], b1 = this.bufs[1], b2 = this.bufs[2], b3 = this.bufs[3];
    const i0 = this.idxs[0], i1 = this.idxs[1], i2 = this.idxs[2], i3 = this.idxs[3];

    // Read & apply 1-pole air-absorption damping to all 4 FDN delay lines
    const d = this.damp;
    const om = 1.0 - d;
    const x0 = (this.lp[0] = b0[i0] * om + this.lp[0] * d);
    const x1 = (this.lp[1] = b1[i1] * om + this.lp[1] * d);
    const x2 = (this.lp[2] = b2[i2] * om + this.lp[2] * d);
    const x3 = (this.lp[3] = b3[i3] * om + this.lp[3] * d);

    // Optional Dual-Grain Octave-Up Shimmer fed from tank sum
    let shim = 0.0;
    if (this.shimmerGain > 0.001) {
      this.sBuf[this.sWrite] = (x0 + x1 + x2 + x3) * 0.25;
      if (++this.sWrite >= this.sBufSize) this.sWrite = 0;

      const phA = this.grainPhase / this.grainLen;
      const phB = (phA + 0.5) % 1.0;
      const rawShim = this.readPitchGrain(phA) + this.readPitchGrain(phB);
      if (++this.grainPhase >= this.grainLen) this.grainPhase = 0;
      // Gentle lowpass on octave-up shimmer so upper harmonics stay silky, never harsh
      this.shimLp = rawShim * 0.25 + this.shimLp * 0.75;
      shim = Math.tanh(this.shimLp) * this.shimmerGain;
    }

    // Fast Unitary 4x4 Walsh-Hadamard Matrix H4 = 0.5 * [[1,1,1,1],[1,-1,1,-1],[1,1,-1,-1],[1,-1,-1,1]]
    const s01 = x0 + x1;
    const d01 = x0 - x1;
    const s23 = x2 + x3;
    const d23 = x2 - x3;
    const g = 0.5 * this.decay;

    const y0 = (s01 + s23) * g;
    const y1 = (d01 + d23) * g;
    const y2 = (s01 - s23) * g;
    const y3 = (d01 - d23) * g;

    b0[i0] = inL + shim + y0;
    b1[i1] = inR + shim + y1;
    b2[i2] = inL * 0.7 - inR * 0.3 + shim + y2;
    b3[i3] = inR * 0.7 - inL * 0.3 - shim + y3;

    this.idxs[0] = i0 + 1 >= b0.length ? 0 : i0 + 1;
    this.idxs[1] = i1 + 1 >= b1.length ? 0 : i1 + 1;
    this.idxs[2] = i2 + 1 >= b2.length ? 0 : i2 + 1;
    this.idxs[3] = i3 + 1 >= b3.length ? 0 : i3 + 1;

    return [(x0 + x2) * 0.5, (x1 + x3) * 0.5];
  }
}

// ============================================================================
// 4. PHYSICAL-MODELING, FM & ADDITIVE INSTRUMENT STAMPERS
// ============================================================================

// Instrument 1: Acoustic Inharmonic Felt Piano
function stampFeltPianoNote(left, right, sampleRate, startSample, freq, vel, pan, sustainSec) {
  const total = left.length;
  if (startSample >= total) return;
  const maxDur = Math.min(total - startSample, Math.floor(sustainSec * 1.45 * sampleRate));
  if (maxDur <= 0) return;

  const invSr = 1.0 / sampleRate;
  const pAng = (Math.max(-1, Math.min(1, pan)) + 1.0) * (Math.PI * 0.25);
  const gainL = Math.cos(pAng) * vel;
  const gainR = Math.sin(pAng) * vel;

  const B = 0.00028;
  const w1 = Math.PI * 2.0 * freq * invSr;
  const w2 = Math.PI * 2.0 * freq * 2.0 * Math.sqrt(1 + 4 * B) * invSr;
  const w3 = Math.PI * 2.0 * freq * 3.0 * Math.sqrt(1 + 9 * B) * invSr;
  const w4 = Math.PI * 2.0 * freq * 4.0 * Math.sqrt(1 + 16 * B) * invSr;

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
    const body = Math.sin(p1 * 0.5) * eThump;
    const sig =
      (Math.sin(p1) * e1 + Math.sin(p2) * e2 + Math.sin(p3) * e3 + Math.sin(p4) * e4 + body) * atk;

    const idx = startSample + k;
    left[idx] += sig * gainL;
    right[idx] += sig * gainR;

    p1 += w1; p2 += w2; p3 += w3; p4 += w4;
    e1 *= d1; e2 *= d2; e3 *= d3; e4 *= d4; eThump *= dThump;
    if (k > atkSamples && e1 < 0.0008) break;
  }
}

// Instrument 2: Crystalline Celesta / Music-Box Tine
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
  const wChime = Math.PI * 2.0 * freq * 5.38 * invSr;

  const atkSamples = Math.max(6, Math.floor(0.008 * sampleRate));
  const d1 = Math.exp(-invSr / (decaySec * 0.82));
  const d2 = Math.exp(-invSr / (decaySec * 0.35));
  const d3 = Math.exp(-invSr / (decaySec * 0.16));
  const dChime = Math.exp(-invSr / 0.075);

  let e1 = 0.78, e2 = 0.22, e3 = 0.07, eChime = 0.13;
  let p1 = 0.0, p2 = 0.0, p3 = 0.2, pChime = 0.5;

  for (let k = 0; k < maxDur; k++) {
    const atk = k < atkSamples ? 0.5 - 0.5 * Math.cos((k / atkSamples) * Math.PI) : 1.0;
    const sig =
      (Math.sin(p1) * e1 + Math.sin(p2) * e2 + Math.sin(p3) * e3 + Math.sin(pChime) * eChime) * atk;

    const idx = startSample + k;
    left[idx] += sig * gainL;
    right[idx] += sig * gainR;

    p1 += w1; p2 += w2; p3 += w3; pChime += wChime;
    e1 *= d1; e2 *= d2; e3 *= d3; eChime *= dChime;
    if (k > atkSamples && e1 < 0.0008) break;
  }
}

// Instrument 3 & 4: Jaffe-Smith Fractional-Delay Allpass Karplus-Strong Plucked String (Concert Harp / Lute / Koto)
export function stampKarplusStrongPluck(
  left,
  right,
  sampleRate,
  startSample,
  freq,
  vel,
  pan,
  sustainSec,
  { rng = Math.random, pluckPos = 0.24, brightness = 0.62, kotoBend = false } = {}
) {
  const total = left.length;
  if (startSample >= total || freq < 25) return;
  const maxDur = Math.min(total - startSample, Math.floor(sustainSec * 1.35 * sampleRate));
  if (maxDur <= 8) return;

  const pAng = (Math.max(-1, Math.min(1, pan)) + 1.0) * (Math.PI * 0.25);
  const gainL = Math.cos(pAng) * vel * 1.25;
  const gainR = Math.sin(pAng) * vel * 1.25;

  // Exact waveguide phase closure: 2-tap damping filter H_lp(z) = (1 - a) + a z^-1 + 1st-order Thiran allpass
  const lpBlend = Math.max(0.08, Math.min(0.85, 1.0 - brightness)); // 0.08 bright koto -> 0.55 mellow harp
  const exactL = sampleRate / freq;
  const wLoop = (2.0 * Math.PI * freq) / sampleRate;
  const lpPhase = Math.atan2(lpBlend * Math.sin(wLoop), 1.0 - lpBlend + lpBlend * Math.cos(wLoop));
  const lpDelay = wLoop > 1e-6 ? lpPhase / wLoop : lpBlend;
  const N = Math.max(2, Math.floor(exactL - lpDelay - 0.05));
  const targetApPhase = Math.max(0.01 * wLoop, Math.min(Math.PI * 0.96, (exactL - N) * wLoop - lpPhase));
  const apDenom = Math.sin(0.5 * (wLoop + targetApPhase));
  const apCoeff =
    Math.abs(apDenom) > 1e-7
      ? Math.max(-0.92, Math.min(0.92, Math.sin(0.5 * (wLoop - targetApPhase)) / apDenom))
      : 0.0;

  const ring = new Float32Array(N);
  const rawNoise = new Float32Array(N);
  let lpInit = 0;
  for (let i = 0; i < N; i++) {
    const n = rng() * 2 - 1;
    // Warm the initial excitation burst so plucks sound woody & acoustic, never harsh static
    lpInit = lpInit * (kotoBend ? 0.32 : 0.58) + n * (kotoBend ? 0.68 : 0.42);
    rawNoise[i] = lpInit;
  }
  // Pick-position comb filter: y[i] = x[i] - x[i - pickOffset]
  const pickOff = Math.max(1, Math.min(N - 1, Math.round(N * pluckPos)));
  let mean = 0;
  for (let i = 0; i < N; i++) {
    ring[i] = rawNoise[i] - rawNoise[(i - pickOff + N) % N] * 0.75;
    mean += ring[i];
  }
  mean /= N;
  for (let i = 0; i < N; i++) ring[i] -= mean; // Zero-DC waveguide excitation

  // Per-period energy loss for desired T60 sustainSec
  const periods = Math.max(1, sustainSec * freq);
  const loopGain = Math.min(0.9985, Math.pow(0.001, 1.0 / periods));
  const atkSamples = Math.max(4, Math.floor(0.004 * sampleRate));

  let rIdx = 0;
  let prevSample = ring[N - 1];
  let apPrevIn = 0;
  let apPrevOut = 0;
  let bodyRes = 0;

  for (let k = 0; k < maxDur; k++) {
    const cur = ring[rIdx];
    // 2-point brightness-controlled string damping filter
    const damped = ((1.0 - lpBlend) * cur + lpBlend * prevSample) * loopGain;
    prevSample = cur;

    // Optional Koto `oshide` pitch-bend ornament in first 85ms (modulates allpass fractional delay smoothly!)
    const cHere =
      kotoBend && k < sampleRate * 0.085
        ? Math.max(-0.85, Math.min(0.85, apCoeff - 0.28 * Math.sin((k / (sampleRate * 0.085)) * Math.PI)))
        : apCoeff;
    // 1st-order Thiran allpass fractional delay
    const apOut = cHere * damped + apPrevIn - cHere * apPrevOut;
    apPrevIn = damped;
    apPrevOut = apOut;
    ring[rIdx] = apOut;
    if (++rIdx >= N) rIdx = 0;

    // Subtle warm soundboard body resonance
    bodyRes = bodyRes * 0.92 + apOut * 0.08;
    const atk = k < atkSamples ? k / atkSamples : 1.0;
    const sig = (apOut * 0.78 + bodyRes * 0.34) * atk;

    const outIdx = startSample + k;
    left[outIdx] += sig * gainL;
    right[outIdx] += sig * gainR;
  }
}

// Instrument 5, 6 & 7: John Chowning Multi-Ratio FM Synthesis (Vintage Rhodes, Glass/Wood Marimba, Tibetan Singing Bowl)
export function stampChowningFmNote(
  left,
  right,
  sampleRate,
  startSample,
  freq,
  vel,
  pan,
  decaySec,
  instrument = "rhodes"
) {
  const total = left.length;
  if (startSample >= total) return;
  const maxDur = Math.min(total - startSample, Math.floor(decaySec * 1.45 * sampleRate));
  if (maxDur <= 0) return;
  const relSamples = Math.max(1, Math.min(Math.floor(maxDur * 0.25), Math.floor(0.065 * sampleRate)));
  const relStart = maxDur - relSamples;

  const invSr = 1.0 / sampleRate;
  const twoPiInvSr = Math.PI * 2.0 * invSr;
  const pAng = (Math.max(-1, Math.min(1, pan)) + 1.0) * (Math.PI * 0.25);
  const baseGainL = Math.cos(pAng) * vel;
  const baseGainR = Math.sin(pAng) * vel;

  if (instrument === "marimba") {
    // Rosewood / Glass Marimba: C:M = 1 : 3.99 woody bar strike + warm 2nd harmonic resonator
    const wc = freq * twoPiInvSr;
    const wm = freq * 3.99 * twoPiInvSr;
    const atkSamples = Math.max(4, Math.floor(0.005 * sampleRate));
    const dAmp = Math.exp(-invSr / (decaySec * 0.55));
    const dIdx = Math.exp(-invSr / 0.045); // Fast woody mallet transient
    let amp = 1.0, modIdx = 2.5;
    let pc = 0, pm = 0;

    for (let k = 0; k < maxDur; k++) {
      const atk = k < atkSamples ? 0.5 - 0.5 * Math.cos((k / atkSamples) * Math.PI) : 1.0;
      const rel = k >= relStart ? 0.5 + 0.5 * Math.cos(((k - relStart + 1) / relSamples) * Math.PI) : 1.0;
      const sig = (Math.sin(pc + modIdx * Math.sin(pm)) * 0.85 + Math.sin(pc * 2.0) * 0.15) * amp * atk * rel;
      const idx = startSample + k;
      left[idx] += sig * baseGainL;
      right[idx] += sig * baseGainR;
      pc += wc; pm += wm;
      amp *= dAmp; modIdx *= dIdx;
      if (k > atkSamples && amp < 0.0008) break;
    }
    return;
  }

  if (instrument === "singing-bowl") {
    // Tibetan Bronze Singing Bowl: C:M1 = 1 : sqrt(2) (1.4142), C:M2 = 1 : 2.756 + slow acoustic beat (+0.85 Hz)
    const wc1 = freq * twoPiInvSr;
    const wc2 = (freq + 0.85) * twoPiInvSr;
    const wm1 = freq * 1.4142135 * twoPiInvSr;
    const wm2 = freq * 2.756 * twoPiInvSr;
    const atkSamples = Math.max(16, Math.floor(0.095 * sampleRate)); // Soft felt-mallet bloom
    const dAmp = Math.exp(-invSr / (decaySec * 1.05));
    const dMod = Math.exp(-invSr / (decaySec * 0.65));
    let amp = 0.92, m1 = 0.95, m2 = 0.42;
    let pc1 = 0, pc2 = 0.4, pm1 = 0, pm2 = 0.7;

    for (let k = 0; k < maxDur; k++) {
      const atk = k < atkSamples ? 0.5 - 0.5 * Math.cos((k / atkSamples) * Math.PI) : 1.0;
      const rel = k >= relStart ? 0.5 + 0.5 * Math.cos(((k - relStart + 1) / relSamples) * Math.PI) : 1.0;
      const mod = m1 * Math.sin(pm1) + m2 * Math.sin(pm2);
      const sig = (Math.sin(pc1 + mod) * 0.58 + Math.sin(pc2 + mod * 0.6) * 0.42) * amp * atk * rel;
      const idx = startSample + k;
      left[idx] += sig * baseGainL;
      right[idx] += sig * baseGainR;
      pc1 += wc1; pc2 += wc2; pm1 += wm1; pm2 += wm2;
      amp *= dAmp; m1 *= dMod; m2 *= dMod;
      if (k > atkSamples && amp < 0.0008) break;
    }
    return;
  }

  // Default: Classic DX7 / Chowning Vintage Rhodes Tine Electric Piano
  // Pair A: 1:1 warm bark/body | Pair B: 1:14 crystalline metallic tine transient + stereo auto-pan tremolo
  const wc = freq * twoPiInvSr;
  const wmBody = freq * 1.0 * twoPiInvSr;
  const wmTine = freq * 14.0 * twoPiInvSr;
  const atkSamples = Math.max(6, Math.floor(0.009 * sampleRate));
  const dBody = Math.exp(-invSr / (decaySec * 0.85));
  const dBodyIdx = Math.exp(-invSr / (decaySec * 0.35));
  const dTine = Math.exp(-invSr / 0.14);
  let amp = 0.95, bodyIdx = 1.15, tineAmp = 0.24;
  let pc = 0, pmB = 0, pmT = 0;

  for (let k = 0; k < maxDur; k++) {
    const t = k * invSr;
    const atk = k < atkSamples ? 0.5 - 0.5 * Math.cos((k / atkSamples) * Math.PI) : 1.0;
    const rel = k >= relStart ? 0.5 + 0.5 * Math.cos(((k - relStart + 1) / relSamples) * Math.PI) : 1.0;
    const body = Math.sin(pc + bodyIdx * Math.sin(pmB));
    const tine = Math.sin(pc * 2.0 + 1.4 * Math.sin(pmT)) * tineAmp;
    const sig = (body * 0.84 + tine) * amp * atk * rel;
    // Gentle vintage Rhodes stereo suitcase tremolo (3.6 Hz)
    const trem = 0.14 * Math.sin(t * 22.6);
    const idx = startSample + k;
    left[idx] += sig * baseGainL * (1.0 + trem);
    right[idx] += sig * baseGainR * (1.0 - trem);
    pc += wc; pmB += wmBody; pmT += wmTine;
    amp *= dBody; bodyIdx *= dBodyIdx; tineAmp *= dTine;
    if (k > atkSamples && amp < 0.0008) break;
  }
}

// Unified dispatcher for stamping any of the 6 plucked/struck instruments
function stampInstrumentNote(
  instrument,
  left,
  right,
  sampleRate,
  startSample,
  freq,
  vel,
  pan,
  durSec,
  rng
) {
  switch (instrument) {
    case "harp":
      stampKarplusStrongPluck(left, right, sampleRate, startSample, freq, vel, pan, durSec, {
        rng,
        pluckPos: 0.28,
        brightness: 0.54,
        kotoBend: false,
      });
      break;
    case "koto":
      stampKarplusStrongPluck(left, right, sampleRate, startSample, freq, vel, pan, durSec * 0.9, {
        rng,
        pluckPos: 0.15,
        brightness: 0.82,
        kotoBend: rng() > 0.42,
      });
      break;
    case "rhodes":
      stampChowningFmNote(left, right, sampleRate, startSample, freq, vel, pan, durSec, "rhodes");
      break;
    case "marimba":
      stampChowningFmNote(left, right, sampleRate, startSample, freq, vel, pan, durSec * 0.72, "marimba");
      break;
    case "singing-bowl":
      stampChowningFmNote(left, right, sampleRate, startSample, freq, vel * 0.88, pan, durSec * 1.35, "singing-bowl");
      break;
    case "celesta":
      stampCelestaNote(left, right, sampleRate, startSample, freq, vel, pan, durSec);
      break;
    case "piano":
    default:
      stampFeltPianoNote(left, right, sampleRate, startSample, freq, vel, pan, durSec);
      break;
  }
}

// ============================================================================
// 5. MAIN MULTI-ALGORITHM GENERATIVE TRACK SYNTHESIZER
// ============================================================================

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
  const demoSeed = hashStr(String(demoId || ""));
  const rng = makeRng(seed ^ hashStr(resolvedMood) ^ demoSeed);
  const pink = new VossPinkNoise(rng);

  // Build active chord progression: either dynamic Neo-Riemannian Tonnetz walk or curated modal chords
  let activeChords = preset.chords;
  let activeTriadPcs = preset.triadPcs || null;
  if (preset.algorithm === "neo-riemannian") {
    const neo = generateNeoRiemannianProgression(
      preset.tonnetzRoot ?? 5,
      preset.tonnetzQuality ?? "maj",
      8,
      rng,
      preset.tonnetzOps
    );
    activeChords = neo.chords;
    activeTriadPcs = neo.triads.map((tr) => {
      const third = (tr.root + (tr.quality === "maj" ? 4 : 3)) % 12;
      const fifth = (tr.root + 7) % 12;
      return [tr.root, third, fifth];
    });
  }

  const secPerBeat = 60.0 / preset.bpm;
  const chordSec = preset.beatsPerChord * secPerBeat;
  const numChords = activeChords.length;

  const pluckBusL = new Float32Array(totalSamples);
  const pluckBusR = new Float32Array(totalSamples);

  const endGuardSec = seamlessLoop
    ? Math.max(1.0, durationSec - 2.6)
    : Math.max(0.8, durationSec - Math.max(0.9, fadeOutSec * 0.55));

  const scale = preset.scale;

  // ==========================================================================
  // ALGORITHMIC SEQUENCER DISPATCH (6 Distinct Musical Engines!)
  // ==========================================================================

  if (preset.algorithm === "eno-phasing") {
    // --- ENGINE A: Brian Eno "Music for Airports" Incommensurable Prime-Length Tape Loops ---
    const basePeriods = preset.enoPeriodsSec || [4.3, 6.1, 8.9, 11.3, 14.7];
    basePeriods.forEach((period, loopIdx) => {
      // Slightly detune each tape-loop period per demoId so every demo gets a unique phasing constellation
      const loopPeriod = period * (0.94 + (rng() * 0.12));
      const initialOffset = 0.22 + loopIdx * 0.68 + rng() * 0.45;
      const inst = loopIdx % 2 === 0 ? preset.arpInstrument : preset.melodyInstrument;
      const degIdx = (loopIdx * 2 + Math.floor(rng() * 2)) % scale.length;
      const pan = ((loopIdx / Math.max(1, basePeriods.length - 1)) * 2 - 1) * 0.62;

      for (let tEvt = initialOffset; tEvt < endGuardSec; tEvt += loopPeriod) {
        const cIdx = Math.floor(tEvt / chordSec) % numChords;
        const chord = activeChords[cIdx];
        // Blend fixed tape-loop scale pitch with occasional chord tone anchor
        const midi = loopIdx < 2 ? chord[2 + (loopIdx % 3)] : scale[(degIdx + cIdx) % scale.length];
        const startSample = Math.max(0, Math.floor(tEvt * sampleRate));
        const vel = (0.056 + 0.016 * (0.5 + 0.5 * pink.next())) * preset.pianoGain;
        stampInstrumentNote(
          inst,
          pluckBusL,
          pluckBusR,
          sampleRate,
          startSample,
          midiToHz(midi),
          vel,
          pan,
          3.4 + rng() * 1.2,
          rng
        );
      }
    });
  } else if (preset.algorithm === "waltz-3-4") {
    // --- ENGINE B: Festive 3/4 Viennese / Tchaikovsky Music-Box & Harp Waltz ---
    let beatIdx = 0;
    for (let tBeat = 0.16; tBeat < endGuardSec; tBeat += secPerBeat) {
      const cIdx = Math.floor(tBeat / chordSec) % numChords;
      const chord = activeChords[cIdx];
      const beatInBar = beatIdx % 3; // 0 = ONE (bass/root), 1 = two (mid chord), 2 = three (high chord)
      const jitter = (rng() - 0.5) * 0.010;
      const s0 = Math.max(0, Math.floor((tBeat + jitter) * sampleRate));

      if (beatInBar === 0) {
        // Warm downbeat harp root + fifth
        stampInstrumentNote(
          preset.arpInstrument,
          pluckBusL,
          pluckBusR,
          sampleRate,
          s0,
          midiToHz(chord[1]),
          0.072 * preset.pianoGain,
          -0.32,
          2.6,
          rng
        );
      } else {
        // Lilting waltz accompaniment chords on beats 2 & 3 (lightly rolled harp dyad!)
        const mA = chord[beatInBar === 1 ? 2 : 3];
        const mB = chord[beatInBar === 1 ? 4 : 5];
        const rollSamples = Math.floor(0.028 * sampleRate);
        stampInstrumentNote(
          preset.arpInstrument,
          pluckBusL,
          pluckBusR,
          sampleRate,
          s0,
          midiToHz(mA),
          0.048 * preset.pianoGain,
          0.18,
          1.9,
          rng
        );
        stampInstrumentNote(
          preset.arpInstrument,
          pluckBusL,
          pluckBusR,
          sampleRate,
          s0 + rollSamples,
          midiToHz(mB),
          0.046 * preset.pianoGain,
          0.36,
          1.9,
          rng
        );
      }

      // Sparkling 1/f contour music-box celesta melody dancing over the 3/4 waltz!
      if (beatInBar === 0 || (beatInBar === 2 && rng() < 0.72) || (beatInBar === 1 && rng() < 0.35)) {
        const pinkNorm = 0.5 + 0.5 * pink.next();
        const deg = Math.max(0, Math.min(scale.length - 1, Math.round(pinkNorm * (scale.length - 1))));
        const melMidi = scale[deg];
        const vel = (beatInBar === 0 ? 0.064 : 0.052) * preset.celestaGain;
        stampInstrumentNote(
          preset.melodyInstrument,
          pluckBusL,
          pluckBusR,
          sampleRate,
          s0 + Math.floor(0.012 * sampleRate),
          midiToHz(melMidi),
          vel,
          (rng() - 0.5) * 0.65,
          2.4,
          rng
        );
      }
      beatIdx++;
    }
  } else if (preset.algorithm === "tintinnabuli" || preset.algorithm === "canon-counterpoint") {
    // --- ENGINE C & D: Arvo Pärt Tintinnabuli & Mathematical Baroque 2-Voice Canon ---
    const isCanon = preset.algorithm === "canon-counterpoint";
    const stepSec = preset.arpStepBeats * secPerBeat;
    const [ek, en] = preset.euclidArp || [5, 8];
    const rhythm = buildEuclideanRhythm(ek, en, demoSeed % en);

    let scaleDeg = Math.floor(scale.length * 0.45);
    const canonHistory = []; // Stores past M-voice notes for golden-ratio / 3-beat canon follower!
    const canonDelaySteps = 6;
    let stepIdx = 0;

    for (let tStep = 0.20; tStep < endGuardSec; tStep += stepSec) {
      const cIdx = Math.floor(tStep / chordSec) % numChords;
      const chord = activeChords[cIdx];
      const triadPcs = (activeTriadPcs && activeTriadPcs[cIdx % activeTriadPcs.length]) || [
        chord[0] % 12,
        chord[2] % 12,
        chord[3] % 12,
      ];

      if (rhythm[stepIdx % rhythm.length]) {
        // Stepwise 1/f fractal M-voice motion
        const pVal = pink.next();
        const delta = pVal > 0.18 ? 1 : pVal < -0.18 ? -1 : stepIdx % 2 === 0 ? 1 : -1;
        scaleDeg = Math.max(0, Math.min(scale.length - 1, scaleDeg + delta));
        const mMidi = scale[scaleDeg];
        canonHistory.push(mMidi);

        // Paired Tintinnabuli T-voice locked mathematically onto the active triad!
        const tMidi = computeTintinnabuliVoice(
          mMidi,
          triadPcs,
          (stepIdx % 2) + 1,
          "alternating",
          stepIdx
        );

        const s0 = Math.max(0, Math.floor((tStep + (rng() - 0.5) * 0.01) * sampleRate));
        // Voice 1: M-Voice
        stampInstrumentNote(
          preset.arpInstrument,
          pluckBusL,
          pluckBusR,
          sampleRate,
          s0,
          midiToHz(mMidi - (isCanon ? 12 : 0)),
          0.060 * preset.pianoGain,
          -0.38,
          2.6,
          rng
        );
        // Voice 2: T-Voice Bell / Harp harmonic shadow
        stampInstrumentNote(
          preset.melodyInstrument,
          pluckBusL,
          pluckBusR,
          sampleRate,
          s0 + Math.floor(0.035 * sampleRate),
          midiToHz(tMidi),
          0.052 * preset.celestaGain,
          0.42,
          3.1,
          rng
        );

        // Voice 3 (for Baroque Canon): Imitative canon follower repeating M-voice an octave/fifth apart!
        if (isCanon && canonHistory.length > canonDelaySteps) {
          const imitatedMidi = canonHistory[canonHistory.length - 1 - canonDelaySteps];
          stampInstrumentNote(
            preset.melodyInstrument,
            pluckBusL,
            pluckBusR,
            sampleRate,
            s0,
            midiToHz(imitatedMidi),
            0.048 * preset.celestaGain,
            0.15,
            2.3,
            rng
          );
        }
      }
      stepIdx++;
    }
  } else {
    // --- ENGINE E & F: Euclidean Polyrhythm Lattice & Neo-Riemannian 1/f Fractal Arpeggio ---
    const stepSec = preset.arpStepBeats * secPerBeat;
    const [ek1, en1] = preset.euclidArp || [5, 8];
    const [ek2, en2] = preset.euclidCounter || [3, 8];
    const euclidPrimary = buildEuclideanRhythm(ek1, en1, demoSeed % en1);
    const euclidSecondary = buildEuclideanRhythm(ek2, en2, (demoSeed >>> 3) % en2);
    const isPoly = preset.algorithm === "euclidean-poly";

    const arpOrder = [1, 2, 3, 4, 5, 3, 4, 2];
    let stepIdx = 0;
    let arpNoteCounter = 0;

    for (let tArp = 0.18; tArp < endGuardSec; tArp += stepSec) {
      const cIdx = Math.floor(tArp / chordSec) % numChords;
      const chord = activeChords[cIdx];

      if (euclidPrimary[stepIdx % euclidPrimary.length]) {
        const slot = arpOrder[arpNoteCounter % arpOrder.length];
        const baseMidi = chord[Math.min(chord.length - 1, slot)];
        const octShift = arpNoteCounter % 7 === 5 && rng() > 0.35 ? 12 : 0;
        const inBarFrac = (tArp % (secPerBeat * 4)) / (secPerBeat * 4);
        const phraseArch = 0.78 + 0.22 * Math.sin(inBarFrac * Math.PI);
        const pinkDyn = 0.90 + 0.16 * pink.next();
        const startSample = Math.max(0, Math.floor((tArp + (rng() - 0.5) * 0.010) * sampleRate));
        const vel = 0.062 * phraseArch * pinkDyn * preset.pianoGain;
        const keyPan = Math.max(-0.58, Math.min(0.58, ((baseMidi + octShift - 58) / 20) * 0.55));

        stampInstrumentNote(
          preset.arpInstrument,
          pluckBusL,
          pluckBusR,
          sampleRate,
          startSample,
          midiToHz(baseMidi + octShift),
          vel,
          keyPan,
          2.3 + rng() * 0.6,
          rng
        );
        arpNoteCounter++;
      }

      // Interlocking secondary Euclidean counter-rhythm voice (Steve Reich / Polyrhythmic filigree!)
      if (isPoly && euclidSecondary[stepIdx % euclidSecondary.length]) {
        const deg = (arpNoteCounter * 2 + cIdx) % scale.length;
        const startSample = Math.max(0, Math.floor((tArp + (rng() - 0.5) * 0.008) * sampleRate));
        stampInstrumentNote(
          preset.melodyInstrument,
          pluckBusL,
          pluckBusR,
          sampleRate,
          startSample,
          midiToHz(scale[deg]),
          0.048 * preset.celestaGain,
          ((stepIdx % 5) / 2 - 1) * 0.52,
          2.0,
          rng
        );
      }
      stepIdx++;
    }

    // For Neo-Riemannian lyrical moods, add 1/f Pink-Noise Fractal Motif phrases with breathing rests
    if (!isPoly) {
      let scaleDeg = Math.floor(scale.length * 0.5);
      let melCursorSec = secPerBeat * (1.0 + Math.floor(rng() * 2));
      while (melCursorSec < endGuardSec) {
        const phraseLen = 3 + Math.floor(rng() * 4);
        for (let n = 0; n < phraseLen && melCursorSec < endGuardSec; n++) {
          const isLast = n === phraseLen - 1;
          if (isLast) {
            const targets = [0, 2, 4, 6].filter((d) => d < scale.length);
            let best = targets[0];
            for (const cand of targets) {
              if (Math.abs(cand - scaleDeg) < Math.abs(best - scaleDeg)) best = cand;
            }
            scaleDeg = best;
          } else {
            // 1/f fractal contour step instead of memoryless white noise
            const p = pink.next();
            const step = Math.round(p * 2.2) || (rng() > 0.5 ? 1 : -1);
            scaleDeg = Math.max(0, Math.min(scale.length - 1, scaleDeg + step));
          }
          const midi = scale[scaleDeg];
          const startSample = Math.max(0, Math.floor((melCursorSec + (rng() - 0.5) * 0.01) * sampleRate));
          const vel = (0.052 + rng() * 0.014) * (isLast ? 0.94 : 1.04) * preset.celestaGain;
          stampInstrumentNote(
            preset.melodyInstrument,
            pluckBusL,
            pluckBusR,
            sampleRate,
            startSample,
            midiToHz(midi),
            vel,
            (rng() - 0.5) * 0.72,
            isLast ? 3.2 : 2.2,
            rng
          );
          const noteBeats = isLast ? 1.5 + (rng() < 0.5 ? 0.5 : 1.0) : rng() < 0.65 ? 1.0 : 0.5;
          melCursorSec += noteBeats * secPerBeat;
        }
        melCursorSec += (1.5 + Math.floor(rng() * 3) * 0.5) * secPerBeat;
      }
    }
  }

  // ==========================================================================
  // CONTINUOUS HARMONIC PAD, SOLO COUNTER-LINE & HADAMARD FDN SHIMMER MIXER
  // ==========================================================================
  const chordFreqs = activeChords.map((ch) => ch.map(midiToHz));
  const leadFreqs = (
    preset.algorithm === "neo-riemannian"
      ? activeChords.map((ch) => ch[4])
      : preset.leadNotes
  ).map(midiToHz);
  const detunes = [0.9965, 1.0, 1.0035];
  const padPan = [-0.50, 0.46, -0.26, 0.34, 0.0];
  const phases = chordFreqs.map((freqs) =>
    freqs.map(() => [rng() * Math.PI * 2, rng() * Math.PI * 2, rng() * Math.PI * 2])
  );

  const invSr = 1.0 / sampleRate;
  const twoPiInvSr = Math.PI * 2.0 * invSr;

  let svfLowL = 0.0, svfBandL = 0.0;
  let svfLowR = 0.0, svfBandR = 0.0;

  let leadCurHz = leadFreqs[0];
  let leadPhase = rng() * Math.PI * 2;
  let breathNoiseLp = 0.0;
  let breathRngState = ((Math.floor(rng() * 0xffffffff) ^ 0x9e3779b9) >>> 0) || 0x6d2b79f5;
  const isFluteSolo = preset.soloInstrument === "flute";
  const portamentoCoeff = Math.min(1.0, invSr / (isFluteSolo ? 0.19 : 0.28));

  const chorus = new ModulatedChorus(sampleRate);
  const delaySamplesL = Math.round(secPerBeat * 0.75 * sampleRate);
  const delaySamplesR = Math.round(secPerBeat * 1.0 * sampleRate);
  const tapeDelay = new PingPongTapeDelay(delaySamplesL, delaySamplesR, 0.34, 0.52);

  const fdnReverb = new HadamardFdnShimmerReverb(sampleRate, {
    decay: 0.86,
    damp: 0.34,
    shimmerGain: preset.shimmerGain ?? 0.12,
  });

  let dcPrevInL = 0, dcPrevOutL = 0;
  let dcPrevInR = 0, dcPrevOutR = 0;

  for (let i = 0; i < totalSamples; i++) {
    const t = i * invSr;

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

      const subInc = freqs[0] * twoPiInvSr;
      phArr[0][0] += subInc;
      if (phArr[0][0] > Math.PI * 2) phArr[0][0] -= Math.PI * 2;
      const p0 = phArr[0][0];
      subMono += (Math.sin(p0) * 0.80 + Math.sin(p0 * 2.0) * 0.16 + Math.sin(p0 * 3.0) * 0.04) * cw;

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

    const breath = 0.5 + 0.5 * Math.sin(t * 0.48 - 0.7);
    const cutoffHz = preset.filterHz * (0.68 + 0.62 * breath);
    const fSvf = Math.min(0.32, 2.0 * Math.sin((Math.PI * cutoffHz) * invSr));
    const qDamp = preset.MoodResonance || 0.80;

    svfLowL += fSvf * svfBandL;
    const highL = padBusL - svfLowL - qDamp * svfBandL;
    svfBandL += fSvf * highL;

    svfLowR += fSvf * svfBandR;
    const highR = padBusR - svfLowR - qDamp * svfBandR;
    svfBandR += fSvf * highR;

    const [chorusL, chorusR] = chorus.process(svfLowL, svfLowR, t);

    // Expressive Solo Voice: either Breathy Bamboo Shakuhachi Flute or Cantabile Bowed String!
    const targetLeadHz = leadFreqs[cIdx0 % leadFreqs.length];
    leadCurHz += (targetLeadHz - leadCurHz) * portamentoCoeff;
    const vibBloom = Math.max(0, Math.sin(frac * Math.PI));
    const vibDepth = (isFluteSolo ? 0.0036 : 0.0024) * vibBloom;
    const vib = 1.0 + Math.sin(t * (isFluteSolo ? 32.0 : 30.2)) * vibDepth;
    leadPhase += leadCurHz * vib * twoPiInvSr;
    if (leadPhase > Math.PI * 2) leadPhase -= Math.PI * 2;

    let leadTone;
    if (isFluteSolo) {
      // Shakuhachi / Wooden Flute: odd-harmonic cylindrical bore + gentle broadband breath edge-chiff
      breathRngState ^= breathRngState << 13;
      breathRngState ^= breathRngState >>> 17;
      breathRngState ^= breathRngState << 5;
      const white = (breathRngState >>> 0) / 2147483648.0 - 1.0;
      breathNoiseLp = breathNoiseLp * 0.88 + white * 0.12;
      const chiffEnv = frac < 0.08 ? Math.sin((frac / 0.08) * Math.PI) * 0.14 : 0.03;
      leadTone =
        Math.sin(leadPhase) * 0.72 +
        Math.sin(leadPhase * 2.0) * 0.10 +
        Math.sin(leadPhase * 3.0) * 0.22 +
        breathNoiseLp * chiffEnv * (1.0 + 0.5 * Math.sin(leadPhase));
    } else {
      leadTone =
        Math.sin(leadPhase) * 0.74 + Math.sin(leadPhase * 2.0) * 0.20 + Math.sin(leadPhase * 3.0) * 0.06;
    }
    const leadSwell = (0.32 + 0.68 * vibBloom) * 0.036 * preset.leadGain;
    const leadSig = leadTone * leadSwell;
    const leadPanAng = (0.18 * Math.sin(t * 0.31) + 1.0) * (Math.PI * 0.25);
    const leadL = leadSig * Math.cos(leadPanAng);
    const leadR = leadSig * Math.sin(leadPanAng);

    const drySub = subMono * 0.095 * (0.76 + 0.24 * Math.sin(t * 0.39 + 0.4));

    const pL = pluckBusL[i];
    const pR = pluckBusR[i];

    const [dlyL, dlyR] = tapeDelay.process(
      (pL + leadL * 0.6) * preset.delayMix,
      (pR + leadR * 0.6) * preset.delayMix
    );

    const revInL = chorusL * 0.52 + pL * 0.70 + leadL * 0.84 + dlyL * 0.72;
    const revInR = chorusR * 0.52 + pR * 0.70 + leadR * 0.84 + dlyR * 0.72;
    const [wetL, wetR] = fdnReverb.process(revInL, revInR);

    let mixL = drySub + chorusL * 0.78 + pL * 0.88 + leadL * 0.82 + dlyL * 0.80 + wetL * 0.36;
    let mixR = drySub + chorusR * 0.78 + pR * 0.88 + leadR * 0.82 + dlyR * 0.80 + wetR * 0.36;

    const outDcL = mixL - dcPrevInL + 0.9975 * dcPrevOutL;
    dcPrevInL = mixL;
    dcPrevOutL = outDcL;
    const outDcR = mixR - dcPrevInR + 0.9975 * dcPrevOutR;
    dcPrevInR = mixR;
    dcPrevOutR = outDcR;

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
