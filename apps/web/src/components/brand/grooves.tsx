import { cn } from "@/lib/cn"
import { headPath } from "@/lib/mark"

const TRACKS = [9, 13, 7, 11, 8]
const INNER = 0.3
const GAP = 0.022
const SPACING = 0.0125

function ringScales() {
  let scale = INNER
  return TRACKS.flatMap((rings) => {
    scale += GAP
    return Array.from({ length: rings }, () => {
      scale += SPACING
      return scale
    })
  })
}

const rings = ringScales().map((scale) => ({
  scale,
  transform: `translate(50 50) scale(${scale.toFixed(4)}) translate(-50 -50)`,
}))

export function Grooves({ className }: { className?: string }) {
  return (
    <div aria-hidden="true" className={cn("grooves", className)}>
      <svg viewBox="0 0 100 100" fill="none" className="grooves-turn" aria-hidden="true">
        {rings.map(({ scale, transform }) => (
          <path key={scale} d={headPath} transform={transform} vectorEffect="non-scaling-stroke" />
        ))}
      </svg>
    </div>
  )
}
