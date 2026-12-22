type Shape = "lowshelf" | "highshelf" | "peaking"
export type Band = { shape: Shape; frequency: number; gain: number }
export type Preset = "flat" | "bass" | "heavy_bass" | "vocal" | "treble" | "soft"

const Q = Math.SQRT1_2
const RATE = 48_000

export const presets: Record<Preset, { label: string; bands: Band[] }> = {
  flat: { label: "Flat", bands: [] },
  bass: { label: "Bass", bands: [{ shape: "lowshelf", frequency: 110, gain: 6 }] },
  heavy_bass: {
    label: "Heavy bass",
    bands: [
      { shape: "lowshelf", frequency: 90, gain: 10 },
      { shape: "peaking", frequency: 3000, gain: -1.5 },
    ],
  },
  vocal: {
    label: "Vocal",
    bands: [
      { shape: "lowshelf", frequency: 150, gain: -3 },
      { shape: "peaking", frequency: 2800, gain: 4 },
      { shape: "highshelf", frequency: 9000, gain: 1 },
    ],
  },
  treble: { label: "Treble", bands: [{ shape: "highshelf", frequency: 7000, gain: 6 }] },
  soft: {
    label: "Soft",
    bands: [
      { shape: "lowshelf", frequency: 100, gain: 2 },
      { shape: "highshelf", frequency: 6000, gain: -6 },
    ],
  },
}

export const presetNames = Object.keys(presets) as Preset[]
const toGain = (decibels: number) => 10 ** (decibels / 20)
export const headroom = (bands: Band[]) => toGain(-Math.max(0, ...bands.map((band) => band.gain)) / 2)

function shelf(amp: number, cos: number, alpha: number, side: 1 | -1) {
  const root = 2 * Math.sqrt(amp) * alpha
  const plus = amp + 1
  const minus = (amp - 1) * side
  return {
    b: [
      amp * (plus - minus * cos + root),
      2 * amp * side * (amp - 1 - side * plus * cos),
      amp * (plus - minus * cos - root),
    ],
    a: [plus + minus * cos + root, -2 * side * (amp - 1 + side * plus * cos), plus + minus * cos - root],
  }
}

function peak(amp: number, cos: number, alpha: number) {
  return {
    b: [1 + alpha * amp, -2 * cos, 1 - alpha * amp],
    a: [1 + alpha / amp, -2 * cos, 1 - alpha / amp],
  }
}

function coefficients({ shape, frequency, gain }: Band) {
  const amp = 10 ** (gain / 40)
  const omega = (2 * Math.PI * frequency) / RATE
  const alpha = Math.sin(omega) / (2 * Q)
  if (shape === "peaking") return peak(amp, Math.cos(omega), alpha)
  return shelf(amp, Math.cos(omega), alpha, shape === "lowshelf" ? 1 : -1)
}

function power([c0, c1, c2]: number[], omega: number) {
  const real = c0 + c1 * Math.cos(omega) + c2 * Math.cos(2 * omega)
  const imaginary = c1 * Math.sin(omega) + c2 * Math.sin(2 * omega)
  return real * real + imaginary * imaginary
}

function bandResponse(band: Band, frequency: number) {
  const { b, a } = coefficients(band)
  const omega = (2 * Math.PI * frequency) / RATE
  return 10 * Math.log10(power(b, omega) / power(a, omega))
}

export const responseAt = (bands: Band[], frequency: number) =>
  bands.reduce((total, band) => total + bandResponse(band, frequency), 0)
