import test from "node:test";
import assert from "node:assert/strict";
import {
  AMBIENT_MOODS,
  encodeWavBytes,
  resolveMoodForDemo,
  synthesizeAmbientTrack,
} from "../runtime/audio-synth.mjs";

test("resolveMoodForDemo maps distinct demo categories (including high-dim & ethereal) to curated light-music moods", () => {
  assert.ok(AMBIENT_MOODS.includes("ethereal"));
  assert.equal(resolveMoodForDemo("calabi-yau-quintic", "auto"), "ethereal");
  assert.equal(resolveMoodForDemo("polytope-120cell", "auto"), "ethereal");
  assert.equal(resolveMoodForDemo("e8-gosset-lattice", "auto"), "quantum");
  assert.equal(resolveMoodForDemo("blackhole-lens", "auto"), "cosmic");
  assert.equal(resolveMoodForDemo("kleinian-limit", "auto"), "crystal");
  assert.equal(resolveMoodForDemo("curl-aurora", "auto"), "deep-sea");
  assert.equal(resolveMoodForDemo("quantum-orbital", "auto"), "quantum");
  assert.equal(resolveMoodForDemo("tyndall-beams", "auto"), "cathedral");
  assert.equal(resolveMoodForDemo("blackhole-lens", "mute"), "mute");
});

test("synthesizeAmbientTrack generates multi-layered light music (arpeggios, celesta melody, stereo width) with zero clipping", () => {
  const trackA = synthesizeAmbientTrack({
    durationSec: 5.0,
    sampleRate: 24000,
    mood: "ethereal",
    demoId: "calabi-yau-quintic",
    volume: 0.75,
    fadeInSec: 0.6,
    fadeOutSec: 0.8,
  });

  assert.equal(trackA.mood, "ethereal");
  assert.equal(trackA.left.length, 120000);
  assert.equal(trackA.right.length, 120000);

  // Zero-click start & end thanks to raised-cosine master fades
  assert.ok(Math.abs(trackA.left[0]) < 1e-4, "starts near zero amplitude");
  assert.ok(Math.abs(trackA.left[trackA.left.length - 1]) < 1e-3, "ends near zero amplitude");

  let peak = 0;
  let midEnergy = 0;
  let stereoDiff = 0;
  for (let i = 24000; i < 96000; i++) {
    const l = trackA.left[i];
    const r = trackA.right[i];
    assert.ok(Number.isFinite(l) && Number.isFinite(r), "no NaN/Infinity samples");
    peak = Math.max(peak, Math.abs(l), Math.abs(r));
    midEnergy += l * l + r * r;
    stereoDiff += Math.abs(l - r);
  }
  assert.ok(peak > 0.08 && peak <= 0.96, `healthy non-clipping peak: ${peak}`);
  assert.ok(midEnergy > 80, "mid-track carries rich harmonic & arpeggio energy");
  assert.ok(stereoDiff > 30, "ping-pong delay, chorus, and voice panning produce spatial stereo width");

  // Demo-aware composition seed produces distinct melodic variations for different demos in the same mood
  const trackB = synthesizeAmbientTrack({
    durationSec: 3.0,
    sampleRate: 16000,
    mood: "ethereal",
    demoId: "polytope-120cell",
  });
  const trackA2 = synthesizeAmbientTrack({
    durationSec: 3.0,
    sampleRate: 16000,
    mood: "ethereal",
    demoId: "calabi-yau-quintic",
  });
  let diffAB = 0;
  for (let i = 8000; i < 40000; i += 8) {
    diffAB += Math.abs(trackA2.left[i] - trackB.left[i]);
  }
  assert.ok(diffAB > 10, "different demos receive distinct melodic variations");
});

test("encodeWavBytes writes valid 16-bit stereo RIFF WAVE PCM container", () => {
  const track = synthesizeAmbientTrack({
    durationSec: 1.0,
    sampleRate: 16000,
    mood: "crystal",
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
