import { headPath } from "@/lib/mark"

const RINGS = [
  { scale: 0.46, opacity: 0.5 },
  { scale: 0.7, opacity: 0.28 },
  { scale: 0.94, opacity: 0.14 },
]

const ringAt = (scale: number) => `translate(50 50) scale(${scale}) translate(-50 -50)`

export function BoltRings({ className }: { className?: string }) {
  return (
    <svg viewBox="0 0 100 100" fill="none" stroke="currentColor" aria-hidden="true" className={className}>
      {RINGS.map(({ scale, opacity }) => (
        <path
          key={scale}
          d={headPath}
          transform={ringAt(scale)}
          strokeWidth="1.25"
          strokeOpacity={opacity}
          vectorEffect="non-scaling-stroke"
        />
      ))}
    </svg>
  )
}

export function TabThread() {
  return <span aria-hidden="true" className="tab-thread" />
}
