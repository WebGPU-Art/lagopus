import test from "node:test";
import assert from "node:assert/strict";
import {
  AMBIENT_MOODS,
  VossPinkNoise,
  applyNeoRiemannianStep,
  buildEuclideanRhythm,
  computeTintinnabuliVoice,
  encodeWavBytes,
  generateNeoRiemannianProgression,
  resolveMoodForDemo,
  stampChowningFmNote,
  stampKarplusStrongPluck,
  synthesizeAmbientTrack,
} from "../runtime/audio-synth.mjs";

test("resolveMoodForDemo maps distinct demo categories across all 12 curated musical styles", () => {
  assert.ok(AMBIENT_MOODS.includes("ethereal"));
  assert.ok(AMBIENT_MOODS.includes("zen-garden"));
  assert.ok(AMBIENT_MOODS.includes("music-box"));
  assert.ok(AMBIENT_MOODS.includes("cyber-pulse"));
  assert.ok(AMBIENT_MOODS.includes("singing-bowl"));
  assert.ok(AMBIENT_MOODS.includes("baroque-lute"));
  assert.ok(AMBIENT_MOODS.includes("aurora-shimmer"));

  assert.equal(resolveMoodForDemo("calabi-yau-quintic", "auto"), "ethereal");
  assert.equal(resolveMoodForDemo("polytope-120cell", "auto"), "ethereal");
  assert.equal(resolveMoodForDemo("e8-gosset-lattice", "auto"), "quantum");
  assert.equal(resolveMoodForDemo("blackhole-lens", "auto"), "cosmic");
  assert.equal(resolveMoodForDemo("kleinian-limit", "auto"), "crystal");
  assert.equal(resolveMoodForDemo("curl-aurora", "auto"), "deep-sea");
  assert.equal(resolveMoodForDemo("quantum-orbital", "auto"), "quantum");
  assert.equal(resolveMoodForDemo("tyndall-beams", "auto"), "cathedral");
  assert.equal(resolveMoodForDemo("torii-lantern-vr", "auto"), "zen-garden");
  assert.equal(resolveMoodForDemo("christmas-plaza-vr", "auto"), "music-box");
  assert.equal(resolveMoodForDemo("circuit-trench", "auto"), "cyber-pulse");
  assert.equal(resolveMoodForDemo("kaliset-sanctuary", "auto"), "singing-bowl");
  assert.equal(resolveMoodForDemo("escher-lattice", "auto"), "baroque-lute");
  assert.equal(resolveMoodForDemo("jellyfish-bloom-vr", "auto"), "aurora-shimmer");
  assert.equal(resolveMoodForDemo("blackhole-lens", "mute"), "mute");
});

test("Bjorklund Euclidean rhythm, Neo-Riemannian PLR Tonnetz, Tintinnabuli, and Voss 1/f Pink Noise satisfy mathematical invariants", () => {
  // 1. Euclidean rhythms E(3,8) tresillo & E(5,8) cinquillo
  const e38 = buildEuclideanRhythm(3, 8, 0);
  assert.equal(e38.length, 8);
  assert.equal(e38.reduce((a, b) => a + b, 0), 3);
  assert.deepEqual(e38, [1, 0, 0, 1, 0, 0, 1, 0]);

  const e512 = buildEuclideanRhythm(5, 12, 2);
  assert.equal(e512.length, 12);
  assert.equal(e512.reduce((a, b) => a + b, 0), 5);

  // 2. Neo-Riemannian P, L, R, S are exact involutions (applying twice returns original triad!)
  const cMaj = { root: 0, quality: "maj" };
  for (const op of ["P", "L", "R", "S"]) {
    const once = applyNeoRiemannianStep(cMaj, op);
    const twice = applyNeoRiemannianStep(once, op);
    assert.deepEqual(twice, cMaj, `Tonnetz ${op} should be an involution`);
  }
  assert.deepEqual(applyNeoRiemannianStep(cMaj, "R"), { root: 9, quality: "min" }); // C maj -> A min
  assert.deepEqual(applyNeoRiemannianStep(cMaj, "L"), { root: 4, quality: "min" }); // C maj -> E min

  const prog = generateNeoRiemannianProgression(5, "maj", 8);
  assert.equal(prog.chords.length, 8);
  for (const ch of prog.chords) {
    assert.equal(ch.length, 6);
    assert.ok(ch.every((m) => Number.isInteger(m) && m >= 28 && m <= 86));
  }

  // 3. Arvo Pärt Tintinnabuli T-voice strictly outputs a pitch class from the active triad
  const aMinorPcs = [9, 0, 4];
  for (let mel = 60; mel <= 76; mel++) {
    const tUp = computeTintinnabuliVoice(mel, aMinorPcs, 1, "up");
    const tDown = computeTintinnabuliVoice(mel, aMinorPcs, 1, "down");
    assert.ok(tUp > mel && aMinorPcs.includes(tUp % 12));
    assert.ok(tDown < mel && aMinorPcs.includes(tDown % 12));
  }

  // 4. Voss-McCartney 1/f Pink Noise stays bounded in [-1, 1] with positive lag-1 autocorrelation
  let s = 12345;
  const rng = () => {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 4294967296;
  };
  const pink = new VossPinkNoise(rng);
  const samples = Array.from({ length: 512 }, () => pink.next());
  let lag1 = 0;
  for (let i = 1; i < samples.length; i++) {
    assert.ok(samples[i] >= -1 && samples[i] <= 1);
    lag1 += samples[i] * samples[i - 1];
  }
  assert.ok(lag1 > 5.0, `1/f pink noise should exhibit positive temporal correlation, got ${lag1}`);
});

test("Jaffe-Smith Karplus-Strong waveguide & Chowning FM instruments produce clean finite waveforms", () => {
  const sr = 24000;
  const L = new Float32Array(sr);
  const R = new Float32Array(sr);

  stampKarplusStrongPluck(L, R, sr, 0, 329.63, 0.25, -0.2, 0.8, { pluckPos: 0.18, brightness: 0.78, kotoBend: true });
  for (const fmType of ["rhodes", "marimba", "singing-bowl"]) {
    stampChowningFmNote(L, R, sr, 1000, 440.0, 0.2, 0.2, 0.7, fmType);
  }

  let energy = 0;
  for (let i = 0; i < sr; i++) {
    assert.ok(Number.isFinite(L[i]) && Number.isFinite(R[i]));
    energy += L[i] * L[i] + R[i] * R[i];
  }
  assert.ok(energy > 1.0, "physical-modeling & FM instruments generate audible acoustic energy");
});

test("synthesizeAmbientTrack generates diverse, non-clipping stereo soundtracks across all 12 musical styles", () => {
  const activeMoods = AMBIENT_MOODS.filter((m) => m !== "auto" && m !== "mute");
  assert.equal(activeMoods.length, 12);

  const signatures = [];
  for (const mood of activeMoods) {
    const track = synthesizeAmbientTrack({
      durationSec: 3.2,
      sampleRate: 16000,
      mood,
      demoId: `test-${mood}`,
      volume: 0.75,
      fadeInSec: 0.4,
      fadeOutSec: 0.5,
    });

    assert.equal(track.mood, mood);
    assert.ok(Math.abs(track.left[0]) < 1e-4, `${mood} starts cleanly near zero`);
    assert.ok(Math.abs(track.left[track.left.length - 1]) < 1e-3, `${mood} ends cleanly near zero`);

    let peak = 0;
    let energy = 0;
    let stereoDiff = 0;
    for (let i = 6000; i < track.left.length - 6000; i++) {
      const l = track.left[i];
      const r = track.right[i];
      assert.ok(Number.isFinite(l) && Number.isFinite(r), `${mood} sample ${i} finite`);
      peak = Math.max(peak, Math.abs(l), Math.abs(r));
      energy += l * l + r * r;
      stereoDiff += Math.abs(l - r);
    }
    assert.ok(peak > 0.08 && peak <= 0.96, `${mood} healthy non-clipping peak: ${peak}`);
    assert.ok(energy > 30, `${mood} carries rich musical energy: ${energy}`);
    assert.ok(stereoDiff > 10, `${mood} carries spatial stereo width: ${stereoDiff}`);
    signatures.push({ mood, buf: track.left });
  }

  // Verify every pair of styles produces genuinely distinct waveforms & rhythmic envelopes
  for (let i = 0; i < signatures.length; i++) {
    for (let j = i + 1; j < signatures.length; j++) {
      let diff = 0;
      const a = signatures[i].buf;
      const b = signatures[j].buf;
      for (let k = 6000; k < 42000; k += 16) {
        diff += Math.abs(a[k] - b[k]);
      }
      assert.ok(
        diff > 25,
        `Styles ${signatures[i].mood} and ${signatures[j].mood} should be acoustically distinct (diff=${diff.toFixed(1)})`
      );
    }
  }
});

test("encodeWavBytes writes valid 16-bit stereo RIFF WAVE PCM container", () => {
  const track = synthesizeAmbientTrack({
    durationSec: 1.0,
    sampleRate: 16000,
    mood: "music-box",
  });
  const wav = encodeWavBytes(track.left, track.right, 16000);
  assert.equal(wav.byteLength, 44 + 16000 * 2 * 2);

  const magic = new TextDecoder("latin1").decode(wav.subarray(0, 16));
  assert.ok(magic.startsWith("RIFF"));
  assert.ok(magic.includes("WAVEfmt "));
  const view = new DataView(wav.buffer);
  assert.equal(view.getUint16(20, true), 1);
  assert.equal(view.getUint16(22, true), 2);
  assert.equal(view.getUint32(24, true), 16000);
  assert.equal(view.getUint16(34, true), 16);
});
