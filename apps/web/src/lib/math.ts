export const clamp = (value: number, min = 0, max = 1) => Math.min(max, Math.max(min, value))
export const lerp = (from: number, to: number, share: number) => from + (to - from) * share
export const smoothstep = (value: number, from = 0, to = 1) => {
  const t = clamp((value - from) / (to - from))
  return t * t * (3 - 2 * t)
}
