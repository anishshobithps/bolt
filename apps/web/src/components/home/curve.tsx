import { type Preset, presets, responseAt } from "@/lib/equalizer"

const WIDTH = 320
const HEIGHT = 96
const POINTS = 80
const LOWEST = 30
const HIGHEST = 18_000
const RANGE = 12

function curvePath(preset: Preset) {
  const { bands } = presets[preset]
  return Array.from({ length: POINTS + 1 }, (_, index) => {
    const share = index / POINTS
    const gain = responseAt(bands, LOWEST * (HIGHEST / LOWEST) ** share)
    const y = HEIGHT / 2 - (gain / RANGE) * (HEIGHT / 2)
    return `${index ? "L" : "M"}${(share * WIDTH).toFixed(1)} ${y.toFixed(1)}`
  }).join("")
}

export function Curve({ preset }: { preset: Preset }) {
  return (
    <svg
      viewBox={`0 0 ${WIDTH} ${HEIGHT}`}
      preserveAspectRatio="none"
      aria-hidden="true"
      className="h-24 w-full overflow-visible"
    >
      <path d={`M0 ${HEIGHT / 2}H${WIDTH}`} className="stroke-border" vectorEffect="non-scaling-stroke" />
      <path
        d={curvePath(preset)}
        fill="none"
        stroke="currentColor"
        strokeWidth="3"
        strokeLinejoin="round"
        vectorEffect="non-scaling-stroke"
        className="transition-[d] duration-300 ease-out motion-reduce:transition-none"
      />
    </svg>
  )
}
