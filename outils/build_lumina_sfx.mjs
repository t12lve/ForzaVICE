// SPDX-License-Identifier: GPL-3.0-or-later
// Lumina SFX offline builder for ForzaVICE v2.0.
// Generates:
//   - 7 subtle tactile UI WAVs from Lumina's CC0 tactile menu recipes
//   - 13 dopamine-friendly Forza-style scoring WAVs using Lumina's DSP engine
// Output: D:\ForzaVICE\mod\forzavice\assets\sfx\*.wav (44.1 kHz, 16-bit mono PCM)
//
// Run with Node 22.12+:
//   node --experimental-strip-types --disable-warning=ExperimentalWarning D:\ForzaVICE\outils\build_lumina_sfx.mjs

import { mkdir, writeFile } from 'node:fs/promises';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(__dirname, '..');
const OUT_DIR = join(REPO_ROOT, 'mod', 'forzavice', 'assets', 'sfx');

// Load Lumina SFX directly from installed skill directory
const LUMINA_ROOT = 'C:\\Users\\t12lve\\.agents\\skills\\lumina-sfx';
const loadLumina = (relPath) => import(pathToFileURL(join(LUMINA_ROOT, relPath)).href);

const { encodeWav, renderSound, SAMPLE_RATE } = await loadLumina('engine/index.ts');
const { biquad, clamp, dbToGain, envelope, layer, noise, renderSamples, TAU, tone } = await loadLumina('engine/dsp.ts');

// 7 CC0 tactile menu recipes (real physical switch/latch recordings + material resonance)
const feltTick = (await loadLumina('recipes/settings-focus-felt-tick.ts')).default;
const knurledIndex = (await loadLumina('recipes/settings-slider-knurled-index.ts')).default;
const walnutDetent = (await loadLumina('recipes/settings-tab-walnut-detent.ts')).default;
const brassEngage = (await loadLumina('recipes/settings-toggle-engage-brass.ts')).default;
const corkOff = (await loadLumina('recipes/settings-toggle-off-cork.ts')).default;
const suedeRelease = (await loadLumina('recipes/settings-back-suede-release.ts')).default;
const porcelainTip = (await loadLumina('recipes/settings-subtab-porcelain-tip.ts')).default;

// Peak-normalizes and applies gentle de-click fades (strictly zero clipping)
function finalizeBuffer(raw, peakDb = -1.2) {
  const out = new Float32Array(raw.length);
  let mean = 0;
  for (let i = 0; i < raw.length; i++) mean += Number.isFinite(raw[i]) ? raw[i] : 0;
  mean /= Math.max(1, raw.length);

  for (let i = 0; i < raw.length; i++) {
    const x = (Number.isFinite(raw[i]) ? raw[i] : 0) - mean;
    out[i] = Math.tanh(x * 1.12);
  }

  const fi = Math.min(Math.floor(out.length / 8), Math.round(0.002 * SAMPLE_RATE));
  const fo = Math.min(Math.floor(out.length / 4), Math.round(0.016 * SAMPLE_RATE));
  for (let i = 0; i < fi; i++) out[i] *= i / Math.max(1, fi);
  for (let i = 0; i < fo; i++) {
    const k = i / Math.max(1, fo);
    out[out.length - 1 - i] *= k * k;
  }

  let peak = 0;
  for (let i = 0; i < out.length; i++) peak = Math.max(peak, Math.abs(out[i]));
  const target = dbToGain(peakDb);
  const gain = peak > 1e-6 ? target / peak : 1;
  for (let i = 0; i < out.length; i++) out[i] = clamp(out[i] * gain, -0.999, 0.999);
  return out;
}

// Helper: bright crystalline FM bell partial built on Lumina's renderSamples + envelope
function fmBell(ctx, freq, modRatio = 2.0, modIdx = 0.75, decay = 0.12) {
  return renderSamples(ctx, (t) => {
    const modEnv = Math.exp(-t / Math.max(decay * 0.42, 0.014));
    const mod = Math.sin(TAU * freq * modRatio * t) * modIdx * modEnv;
    const s =
      Math.sin(TAU * freq * t + mod) +
      0.24 * Math.sin(TAU * freq * 2.0 * t) * Math.exp(-t / Math.max(decay * 0.50, 0.018)) +
      0.09 * Math.sin(TAU * freq * 3.0 * t) * Math.exp(-t / Math.max(decay * 0.30, 0.012));
    return s * envelope(t, 0.0028, decay);
  });
}

function warmPad(ctx, freq, detuneCents = 5.0, decay = 0.16) {
  const d = 2 ** (detuneCents / 1200);
  const lp = biquad('lowpass', 3000, 0.707, ctx.sampleRate);
  return renderSamples(ctx, (t) => {
    const s =
      0.50 * Math.sin(TAU * freq * t) +
      0.25 * Math.sin(TAU * freq * d * t) +
      0.25 * Math.sin(TAU * (freq / d) * t) +
      0.16 * Math.sin(TAU * freq * 2.0 * t);
    return lp(s) * envelope(t, 0.008, decay);
  });
}

function makeScoringRecipe(id, name, durationSec, renderFn) {
  return {
    id,
    name,
    category: 'Sci-Fi & UI',
    tags: ['forzavice', 'hud', 'scoring', 'motorsport'],
    isolation: 'isolated',
    mixRole: 'interface',
    loopable: false,
    durationSec,
    targetRmsDbfs: -18,
    params: { intensity: { label: 'Intensity', min: 0, max: 1, default: 0.85 } },
    render(ctx) {
      return finalizeBuffer(renderFn(ctx), -1.2);
    },
  };
}

// 13 Forza-style dopamine-trap scoring cues (matches juice.luau exact filenames)
const scoringRecipes = [
  makeScoringRecipe('tier1', 'ForzaVICE Skill Tier 1', 0.24, (ctx) => {
    const out = new Float32Array(ctx.frames);
    layer(ctx, out, 0.0, 0.22, (c) => fmBell(c, 1046.50, 2.0, 0.50, 0.085), 0.88); // C6
    layer(ctx, out, 0.0, 0.20, (c) => warmPad(c, 523.25, 4.0, 0.065), 0.26);
    return out;
  }),

  makeScoringRecipe('tier2', 'ForzaVICE Skill Tier 2', 0.30, (ctx) => {
    const out = new Float32Array(ctx.frames);
    layer(ctx, out, 0.000, 0.22, (c) => fmBell(c, 1046.50, 2.0, 0.62, 0.080), 0.72); // C6
    layer(ctx, out, 0.052, 0.24, (c) => fmBell(c, 1318.51, 2.0, 0.74, 0.105), 0.92); // E6
    layer(ctx, out, 0.045, 0.23, (c) => warmPad(c, 659.25, 4.5, 0.090), 0.28);
    return out;
  }),

  makeScoringRecipe('tier3', 'ForzaVICE Skill Tier 3', 0.38, (ctx) => {
    const out = new Float32Array(ctx.frames);
    layer(ctx, out, 0.000, 0.24, (c) => fmBell(c, 1046.50, 2.0, 0.65, 0.095), 0.65); // C6
    layer(ctx, out, 0.046, 0.26, (c) => fmBell(c, 1318.51, 2.0, 0.72, 0.110), 0.76); // E6
    layer(ctx, out, 0.092, 0.28, (c) => fmBell(c, 1567.98, 2.0, 0.86, 0.130), 0.96); // G6
    layer(ctx, out, 0.000, 0.30, (c) => warmPad(c, 523.25, 5.0, 0.120), 0.28);
    return out;
  }),

  makeScoringRecipe('tier4', 'ForzaVICE Skill Tier 4 Ultimate', 0.50, (ctx) => {
    const out = new Float32Array(ctx.frames);
    layer(ctx, out, 0.000, 0.30, (c) => fmBell(c, 1046.50, 2.0, 0.72, 0.12), 0.66); // C6
    layer(ctx, out, 0.044, 0.32, (c) => fmBell(c, 1318.51, 2.0, 0.78, 0.13), 0.74); // E6
    layer(ctx, out, 0.088, 0.34, (c) => fmBell(c, 1567.98, 2.0, 0.84, 0.14), 0.84); // G6
    layer(ctx, out, 0.136, 0.36, (c) => fmBell(c, 2093.00, 2.0, 0.92, 0.16), 1.00); // C7
    layer(ctx, out, 0.075, 0.38, (c) => warmPad(c, 523.25, 6.0, 0.16), 0.30);
    layer(ctx, out, 0.075, 0.38, (c) => warmPad(c, 783.99, 6.0, 0.15), 0.26);
    return out;
  }),

  makeScoringRecipe('nearmiss', 'ForzaVICE Near Miss Whoosh', 0.26, (ctx) => {
    const src = noise(ctx.random, 'white');
    const delay = Math.round(0.0023 * ctx.sampleRate);
    const raw = new Float32Array(ctx.frames);
    let bp = biquad('bandpass', 2600, 1.4, ctx.sampleRate);
    const step = 128;
    for (let i = 0; i < ctx.frames; i++) {
      if (i % step === 0) {
        const frac = i / Math.max(1, ctx.frames - 1);
        const fc = 3600 * (290 / 3600) ** frac;
        bp = biquad('bandpass', fc, 1.35, ctx.sampleRate);
      }
      const t = i / ctx.sampleRate;
      const env = Math.sin(Math.PI * clamp(t / 0.26, 0, 1)) ** 1.2;
      raw[i] = bp(src()) * env;
    }
    const out = new Float32Array(ctx.frames);
    for (let i = 0; i < ctx.frames; i++) {
      out[i] = raw[i] * 1.4 + (i >= delay ? raw[i - delay] * 0.42 : 0);
    }
    layer(ctx, out, 0.0, 0.26, (c) =>
      tone(c, (t) => 940 * (0.28 ** (t / 0.26)), (t) => Math.exp(-(((t - 0.09) / 0.052) ** 2)) * 0.22), 1.0);
    return out;
  }),

  makeScoringRecipe('mult_up', 'ForzaVICE Multiplier Up', 0.28, (ctx) => {
    const out = new Float32Array(ctx.frames);
    layer(ctx, out, 0.000, 0.18, (c) => fmBell(c, 1174.66, 3.0, 0.55, 0.070), 0.72); // D6
    layer(ctx, out, 0.042, 0.23, (c) => fmBell(c, 1760.00, 2.0, 0.80, 0.115), 0.98); // A6
    layer(ctx, out, 0.048, 0.14, (c) =>
      renderSamples(c, (t) => Math.sin(TAU * 3520 * t) * envelope(t, 0.002, 0.045) * 0.15), 1.0);
    return out;
  }),

  makeScoringRecipe('bank', 'ForzaVICE Skill Chain Banked', 0.48, (ctx) => {
    const out = new Float32Array(ctx.frames);
    // Crisp low punch
    layer(ctx, out, 0.0, 0.16, (c) =>
      tone(c, (t) => 148 * Math.exp(-t / 0.030) + 52, (t) => envelope(t, 0.002, 0.062)), 0.58);
    // Warm motorsport Cmaj9 stab
    layer(ctx, out, 0.015, 0.45, (c) => warmPad(c, 261.63, 4.0, 0.19), 0.44);
    layer(ctx, out, 0.015, 0.45, (c) => warmPad(c, 329.63, 5.0, 0.19), 0.36);
    layer(ctx, out, 0.015, 0.45, (c) => warmPad(c, 392.00, 5.5, 0.19), 0.36);
    layer(ctx, out, 0.015, 0.45, (c) => warmPad(c, 493.88, 5.0, 0.18), 0.28);
    layer(ctx, out, 0.015, 0.45, (c) => warmPad(c, 587.33, 5.5, 0.18), 0.26);
    // Bright gold confirmation bell
    layer(ctx, out, 0.010, 0.30, (c) => fmBell(c, 1567.98, 2.0, 0.68, 0.13), 0.50);
    layer(ctx, out, 0.044, 0.32, (c) => fmBell(c, 2093.00, 2.0, 0.62, 0.15), 0.46);
    return out;
  }),

  makeScoringRecipe('record', 'ForzaVICE Personal Record', 0.56, (ctx) => {
    const out = new Float32Array(ctx.frames);
    const notes = [587.33, 739.99, 880.00, 1174.66, 1479.98, 1760.00];
    notes.forEach((f, i) => {
      layer(ctx, out, i * 0.050, 0.30, (c) => fmBell(c, f, 2.0, 0.76, 0.135), 0.54 + i * 0.08);
    });
    layer(ctx, out, 0.18, 0.36, (c) => warmPad(c, 587.33, 5.0, 0.17), 0.32);
    layer(ctx, out, 0.18, 0.36, (c) => warmPad(c, 880.00, 6.0, 0.17), 0.24);
    return out;
  }),

  makeScoringRecipe('break', 'ForzaVICE Chain Broken', 0.40, (ctx) => {
    const out = new Float32Array(ctx.frames);
    const lp = biquad('lowpass', 880, 0.8, ctx.sampleRate);
    layer(ctx, out, 0.0, 0.40, (c) =>
      tone(c, (t) => 310 * (0.20 ** (t / 0.40)), (t) => envelope(t, 0.005, 0.18),
        (ph) => lp(Math.sin(ph) + 0.26 * Math.sin(ph * 2.0))), 0.85);
    const src = noise(ctx.random, 'white');
    const bp = biquad('bandpass', 2100, 1.1, ctx.sampleRate);
    for (const [off, amp] of [[0.0, 0.40], [0.032, 0.24], [0.068, 0.16]]) {
      layer(ctx, out, off, 0.030, (c) =>
        renderSamples(c, (t) => bp(src()) * Math.exp(-t / 0.007) * amp), 1.0);
    }
    return out;
  }),

  makeScoringRecipe('shield_save', 'ForzaVICE Second Chance Save', 0.44, (ctx) => {
    const out = new Float32Array(ctx.frames);
    layer(ctx, out, 0.0, 0.22, (c) =>
      tone(c, (t) => 176 * Math.exp(-t / 0.04) + 64, (t) => envelope(t, 0.002, 0.088)), 0.56);
    layer(ctx, out, 0.0, 0.42, (c) =>
      renderSamples(c, (t) =>
        0.46 * Math.sin(TAU * 740 * t) * envelope(t, 0.002, 0.15) +
        0.38 * Math.sin(TAU * 1185 * t) * envelope(t, 0.002, 0.13) +
        0.28 * Math.sin(TAU * 1920 * t) * envelope(t, 0.002, 0.10) +
        0.18 * Math.sin(TAU * 2690 * t) * envelope(t, 0.002, 0.075)), 0.82);
    layer(ctx, out, 0.08, 0.28, (c) => fmBell(c, 1479.98, 2.5, 0.58, 0.12), 0.46);
    return out;
  }),

  makeScoringRecipe('skillsong', 'ForzaVICE Skill Song Riser', 0.58, (ctx) => {
    const out = new Float32Array(ctx.frames);
    const src = noise(ctx.random, 'pink');
    const bp = biquad('bandpass', 1800, 0.9, ctx.sampleRate);
    layer(ctx, out, 0.0, 0.58, (c) =>
      renderSamples(c, (t) => {
        const env = t < 0.44 ? (t / 0.44) ** 1.65 : Math.exp(-(t - 0.44) / 0.085);
        const sweep = 1.0 + 0.08 * (t / 0.58);
        let saw = 0;
        for (const base of [220.0, 261.63, 329.63, 440.0]) {
          for (const k of [1, 2, 3]) saw += (1 / k) * Math.sin(TAU * base * sweep * k * t);
        }
        return (saw * 0.18 + bp(src()) * 0.28) * env;
      }), 0.85);
    layer(ctx, out, 0.34, 0.24, (c) => fmBell(c, 1760.00, 2.0, 0.82, 0.10), 0.56);
    layer(ctx, out, 0.39, 0.19, (c) => fmBell(c, 2093.00, 2.0, 0.68, 0.09), 0.54);
    return out;
  }),

  makeScoringRecipe('toggle_on', 'ForzaVICE Mod Enabled', 0.20, (ctx) => {
    const out = new Float32Array(ctx.frames);
    layer(ctx, out, 0.000, 0.11, (c) => fmBell(c, 659.25, 2.0, 0.32, 0.045), 0.66); // E5
    layer(ctx, out, 0.052, 0.14, (c) => fmBell(c, 1046.50, 2.0, 0.42, 0.065), 0.86); // C6
    return out;
  }),

  makeScoringRecipe('toggle_off', 'ForzaVICE Mod Disabled', 0.20, (ctx) => {
    const out = new Float32Array(ctx.frames);
    layer(ctx, out, 0.000, 0.11, (c) => fmBell(c, 880.00, 2.0, 0.28, 0.045), 0.70); // A5
    layer(ctx, out, 0.052, 0.14, (c) => fmBell(c, 523.25, 2.0, 0.24, 0.065), 0.65); // C5
    return out;
  }),
];

// 7 subtle tactile UI WAVs rendered directly from Lumina's CC0 menu recipes
const uiMappings = [
  { file: 'ui_focus.wav', recipe: feltTick, peakDb: -5.5, params: { pressure: 0.38 }, seed: 101 },
  { file: 'ui_step.wav', recipe: knurledIndex, peakDb: -4.2, params: { pressure: 0.52 }, seed: 202 },
  { file: 'ui_tab.wav', recipe: walnutDetent, peakDb: -4.0, params: { pressure: 0.48 }, seed: 303 },
  { file: 'ui_toggle_on.wav', recipe: brassEngage, peakDb: -3.5, params: { pressure: 0.56 }, seed: 404 },
  { file: 'ui_toggle_off.wav', recipe: corkOff, peakDb: -4.5, params: { pressure: 0.46 }, seed: 505 },
  { file: 'ui_back.wav', recipe: suedeRelease, peakDb: -5.0, params: { pressure: 0.42 }, seed: 606 },
  { file: 'drift_tick.wav', recipe: porcelainTip, peakDb: -6.0, params: { pressure: 0.34 }, seed: 707 },
];

await mkdir(OUT_DIR, { recursive: true });

console.log(`Rendering 7 subtle Lumina tactile UI WAVs + 13 scoring WAVs -> ${OUT_DIR}`);
let count = 0;

for (const item of uiMappings) {
  const pcm = renderSound(item.recipe, { seed: item.seed, params: item.params, level: 'original' }, SAMPLE_RATE);
  const clean = finalizeBuffer(pcm, item.peakDb);
  const wav = Buffer.from(encodeWav(clean, SAMPLE_RATE));
  await writeFile(join(OUT_DIR, item.file), wav);
  console.log(`[ok] UI   ${item.file.padEnd(18)} ${String(wav.length).padStart(6)} B  (${(clean.length / SAMPLE_RATE).toFixed(3)}s, peak ${item.peakDb.toFixed(1)} dB) <- ${item.recipe.id}`);
  count++;
}

for (const recipe of scoringRecipes) {
  const pcm = renderSound(recipe, { seed: 42069, level: 'original' }, SAMPLE_RATE);
  const wav = Buffer.from(encodeWav(pcm, SAMPLE_RATE));
  await writeFile(join(OUT_DIR, `${recipe.id}.wav`), wav);
  console.log(`[ok] SFX  ${(recipe.id + '.wav').padEnd(18)} ${String(wav.length).padStart(6)} B  (${(pcm.length / SAMPLE_RATE).toFixed(3)}s, peak -1.2 dB)`);
  count++;
}

console.log(`Done: ${count} Lumina WAV files written.`);
