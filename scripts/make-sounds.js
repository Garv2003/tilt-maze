/**
 * Generates the three sound cues in assets/sounds from plain sine waves, so
 * no third-party audio is involved and the files can always be rebuilt.
 *
 *   tap   a short 880 Hz click when the marble hits a wall
 *   fall  a 320 Hz to 140 Hz drop when the marble falls into a hole
 *   win   660 Hz, then 990 Hz joining it, when a level is cleared
 *
 * Output is 16-bit mono PCM WAV at 44.1 kHz, written without any audio library.
 *
 *   node scripts/make-sounds.js
 */
const fs = require('fs');
const path = require('path');

const RATE = 44100;
const OUT = path.join(__dirname, '..', 'assets', 'sounds');

/**
 * One voice: a sine that starts at `start` seconds, rises over `attack`
 * seconds, then decays exponentially with time constant `decay`. Its pitch
 * moves linearly from `from` Hz to `to` Hz over `glide` seconds.
 */
function voice({
  start = 0,
  from,
  to = from,
  glide = 1,
  gain,
  attack = 0.0025,
  decay,
}) {
  return { start, from, to, glide, gain, attack, decay };
}

/** The three cues, as voices mixed over a fixed length in seconds. */
const CUES = {
  tap: {
    length: 0.07,
    voices: [voice({ from: 880, gain: 0.8, decay: 0.022 })],
  },
  fall: {
    length: 0.34,
    voices: [
      voice({ from: 320, to: 140, glide: 0.34, gain: 0.775, decay: 0.11 }),
    ],
  },
  win: {
    length: 0.5,
    voices: [
      voice({ from: 660, gain: 0.9, attack: 0.003, decay: 0.113 }),
      voice({
        start: 0.1225,
        from: 990,
        gain: 0.215,
        attack: 0.003,
        decay: 0.2,
      }),
    ],
  },
};

/** Renders one cue to signed 16-bit samples. */
function render({ length, voices }) {
  const count = Math.round(length * RATE);
  const samples = new Int16Array(count);
  const phases = voices.map(() => 0);
  for (let n = 0; n < count; n++) {
    const t = n / RATE;
    let sum = 0;
    voices.forEach((v, i) => {
      const local = t - v.start;
      if (local < 0) return;
      const pitch = v.from + (v.to - v.from) * Math.min(1, local / v.glide);
      const envelope =
        Math.min(1, local / v.attack) * Math.exp(-local / v.decay);
      sum += v.gain * envelope * Math.sin(phases[i]);
      phases[i] += (2 * Math.PI * pitch) / RATE;
    });
    samples[n] = Math.round(Math.max(-1, Math.min(1, sum)) * 32767);
  }
  return samples;
}

/** Wraps samples in a minimal RIFF/WAVE header. */
function wav(samples) {
  const data = Buffer.from(samples.buffer);
  const header = Buffer.alloc(44);
  header.write('RIFF', 0);
  header.writeUInt32LE(36 + data.length, 4);
  header.write('WAVE', 8);
  header.write('fmt ', 12);
  header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20);
  header.writeUInt16LE(1, 22);
  header.writeUInt32LE(RATE, 24);
  header.writeUInt32LE(RATE * 2, 28);
  header.writeUInt16LE(2, 32);
  header.writeUInt16LE(16, 34);
  header.write('data', 36);
  header.writeUInt32LE(data.length, 40);
  return Buffer.concat([header, data]);
}

fs.mkdirSync(OUT, { recursive: true });
for (const [name, cue] of Object.entries(CUES)) {
  const file = path.join(OUT, `${name}.wav`);
  fs.writeFileSync(file, wav(render(cue)));
  console.log(`wrote ${path.relative(process.cwd(), file)}`);
}
