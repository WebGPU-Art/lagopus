import test from "node:test";
import assert from "node:assert/strict";
import {
  encodeWavBytes,
  resolveMoodForDemo,
  synthesizeAmbientTrack,
} from "../runtime/audio-synth.mjs";

test("resolveMoodForDemo maps distinct demo categories to curated ambient moods", () => {
  assert.equal(resolveMoodForDemo("blackhole-lens", "auto"), "cosmic");
  assert.equal(resolveMoodForDemo("kleinian-limit", "auto"), "crystal");
  assert.equal(resolveMoodForDemo("curl-aurora", "auto"), "deep-sea");
  assert.equal(resolveMoodForDemo("quantum-orbital", "auto"), "quantum");
  assert.equal(resolveMoodForDemo("tyndall-beams", "auto"), "cathedral");
  assert.equal(resolveMoodForDemo("blackhole-lens", "mute"), "mute");
});

test("synthesizeAmbientTrack generates stereo slow ambient audio with soft fade-in/out and no clipping", () => {
  const track = synthesizeAmbientTrack({
    durationSec: 4.0,
    sampleRate: 24000,
    mood: "cosmic",
    volume: 0.75,
    fadeInSec: 0.6,
    fadeOutSec: 0.8,
  });

  assert.equal(track.mood, "cosmic");
  assert.equal(track.left.length, 96000);
  assert.equal(track.right.length, 96000);

  // Zero-click start & end thanks to raised-cosine master fades
  assert.ok(Math.abs(track.left[0]) < 1e-4, "starts near zero amplitude");
  assert.ok(Math.abs(track.left[track.left.length - 1]) < 1e-3, "ends near zero amplitude");

  let peak = 0;
  let midEnergy = 0;
  let stereoDiff = 0;
  for (let i = 24000; i < 72000; i++) {
    const l = track.left[i];
    const r = track.right[i];
    peak = Math.max(peak, Math.abs(l), Math.abs(r));
    midEnergy += l * l + r * r;
    stereoDiff += Math.abs(l - r);
  }
  assert.ok(peak > 0.05 && peak <= 0.96, `healthy non-clipping peak: ${peak}`);
  assert.ok(midEnergy > 50, "mid-track carries audible harmonic energy");
  assert.ok(stereoDiff > 20, "stereo reverb and voice panning produce spatial width");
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
  assert.equal(view.getUint16(20, true), 1); // PCM format
  assert.equal(view.getUint16(22, true), 2); // 2 channels
  assert.equal(view.getUint32(24, true), 16000); // sampleRate
  assert.equal(view.getUint16(34, true), 16); // 16-bit
});
