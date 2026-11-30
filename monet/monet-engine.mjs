/**
 * FurrOS Monet Engine — Official Google @material/material-color-utilities
 * implementing AOSP WallpaperColors + ColorScheme.kt getSeedColors().
 */

import { QuantizerCelebi } from "./node_modules/@material/material-color-utilities/quantize/quantizer_celebi.js";
import { Hct } from "./node_modules/@material/material-color-utilities/hct/hct.js";
import { hexFromArgb } from "./node_modules/@material/material-color-utilities/utils/string_utils.js";
import { argbFromRgb } from "./node_modules/@material/material-color-utilities/utils/color_utils.js";

const MIN_CHROMA = 5.0;
const ACCENT1_CHROMA = 48.0;
const CUTOFF_EXCITED_PROPORTION = 0.01;

function wrapDegrees(deg) {
    const m = deg % 360;
    return m < 0 ? m + 360 : m;
}

function hueDiff(a, b) {
    return 180.0 - Math.abs(Math.abs(a - b) - 180.0);
}

function aospScore(hct, proportion) {
    const proportionScore = 0.7 * 100.0 * proportion;
    const chromaScore =
        hct.chroma < ACCENT1_CHROMA
            ? 0.1 * (hct.chroma - ACCENT1_CHROMA)
            : 0.3 * (hct.chroma - ACCENT1_CHROMA);
    return proportionScore + chromaScore;
}

async function readStdinBuffer() {
    const chunks = [];
    for await (const chunk of process.stdin) {
        chunks.push(chunk);
    }
    return Buffer.concat(chunks);
}

function analyzeRgbBuffer(buf, seedIndex = 0) {
    const pixelCount = Math.floor(buf.length / 3);
    if (pixelCount === 0) {
        return {
            seed: "#808080",
            scheme: "scheme-monochrome",
            spec: "2021",
            chromatic_ratio: 0.0,
            white_ratio: 0.0,
            seed_chroma: 0.0,
            all_seeds: [],
            engine: "google-material-color-utilities",
            reason: "empty image fallback",
        };
    }

    const pixels = new Array(pixelCount);
    for (let i = 0, p = 0; i < pixelCount; i++, p += 3) {
        pixels[i] = argbFromRgb(buf[p], buf[p + 1], buf[p + 2]);
    }

    // Google QuantizerCelebi (Wu + Wsmeans, max 128 clusters per AOSP WallpaperColors)
    const colorToCount = QuantizerCelebi.quantize(pixels, 128);

    let totalPopulation = 0;
    const entries = [];
    for (const [argb, count] of colorToCount.entries()) {
        if (count <= 0) continue;
        totalPopulation += count;
        const hct = Hct.fromInt(argb);
        entries.push({ argb, count, hct });
    }

    if (totalPopulation === 0) {
        return {
            seed: "#808080",
            scheme: "scheme-monochrome",
            spec: "2021",
            chromatic_ratio: 0.0,
            white_ratio: 0.0,
            seed_chroma: 0.0,
            all_seeds: [],
            engine: "google-material-color-utilities",
            reason: "zero population fallback",
        };
    }

    let chromaticPixels = 0;
    let whitePixels = 0;
    const huePopulation = new Float64Array(360);

    for (const entry of entries) {
        const { count, hct } = entry;
        entry.proportion = count / totalPopulation;
        if (hct.chroma >= 10.0) {
            chromaticPixels += count;
        }
        if (hct.tone >= 90.0 && hct.chroma < 10.0) {
            whitePixels += count;
        }
        // Exact AOSP huePopulations filter: skip neutral pixels (chroma <= MIN_CHROMA)
        // while keeping totalPopulation as denominator.
        if (hct.chroma > MIN_CHROMA) {
            const hue = wrapDegrees(Math.round(hct.hue));
            huePopulation[hue] += entry.proportion;
        }
    }

    const chromaticRatio = chromaticPixels / totalPopulation;
    const whiteRatio = whitePixels / totalPopulation;

    // 31-degree excited proportion per ColorScheme.kt (-15 .. +15 inclusive)
    const excitedProportions = new Float64Array(360);
    for (let h = 0; h < 360; h++) {
        let sum = 0.0;
        for (let i = h - 15; i <= h + 15; i++) {
            sum += huePopulation[wrapDegrees(i)];
        }
        excitedProportions[h] = sum;
    }

    const scored = [];
    for (const entry of entries) {
        const { argb, hct } = entry;
        const hueIdx = wrapDegrees(Math.round(hct.hue));
        const excited = excitedProportions[hueIdx];
        if (hct.chroma >= MIN_CHROMA && excited > CUTOFF_EXCITED_PROPORTION) {
            const score = aospScore(hct, excited);
            scored.push({
                argb,
                hct,
                hex: hexFromArgb(argb).toLowerCase(),
                hue: Number(hct.hue.toFixed(2)),
                chroma: Number(hct.chroma.toFixed(2)),
                tone: Number(hct.tone.toFixed(2)),
                proportion: Number(excited.toFixed(4)),
                score: Number(score.toFixed(4)),
            });
        }
    }

    scored.sort((a, b) => b.score - a.score);

    // Exact AOSP ColorScheme.kt maximizeHueDistance (90 down to 15, up to 4 seeds)
    let seeds = [];
    for (let minDist = 90; minDist >= 15; minDist--) {
        seeds = [];
        for (const item of scored) {
            const hasNearby = seeds.some((s) => hueDiff(item.hct.hue, s.hct.hue) < minDist);
            if (!hasNearby) {
                seeds.push(item);
            }
            if (seeds.length >= 4) break;
        }
        if (seeds.length >= 4) break;
    }

    const allSeeds = seeds.map(({ hex, hue, chroma, tone, proportion, score }) => ({
        hex,
        hue,
        chroma,
        tone,
        proportion,
        score,
    }));

    let seed = "#808080";
    let scheme = "scheme-monochrome";
    let spec = "2021";
    let seedChroma = 0.0;
    let reason = "";

    if (allSeeds.length === 0) {
        reason = "monochrome fallback (no AOSP seed passed chroma/proportion cutoff)";
    } else if (chromaticRatio < 0.08) {
        reason = "monochrome/achromatic wallpaper (chromatic_ratio < 0.08)";
    } else if (whiteRatio >= 0.65 && chromaticRatio < 0.15) {
        reason = "white-dominant minimalist wallpaper";
    } else {
        const clampedIdx = Math.max(0, Math.min(seedIndex, allSeeds.length - 1));
        const chosen = allSeeds[clampedIdx];
        if (chosen.chroma < 12.0) {
            reason = "monochrome fallback (selected seed chroma < 12)";
        } else {
            seed = chosen.hex;
            scheme = "scheme-tonal-spot";
            spec = "2025";
            seedChroma = chosen.chroma;
            reason = `AOSP Monet chromatic seed #${clampedIdx} (Material 3 Expressive)`;
        }
    }

    return {
        seed,
        seed_index: Math.max(0, Math.min(seedIndex, Math.max(0, allSeeds.length - 1))),
        scheme,
        spec,
        chromatic_ratio: Number(chromaticRatio.toFixed(4)),
        white_ratio: Number(whiteRatio.toFixed(4)),
        seed_chroma: seedChroma,
        all_seeds: allSeeds,
        engine: "google-material-color-utilities",
        reason,
    };
}

const parsedIndex = Number.parseInt(process.argv[2] ?? "0", 10);
const seedIndex = Number.isFinite(parsedIndex) && parsedIndex >= 0 ? Math.min(parsedIndex, 3) : 0;
const buf = await readStdinBuffer();
const result = analyzeRgbBuffer(buf, seedIndex);
process.stdout.write(JSON.stringify(result) + "\n");
