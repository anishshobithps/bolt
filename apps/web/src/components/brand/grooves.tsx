import { cn } from "@/lib/cn"
import { grooves } from "@/lib/grooves"

export function Grooves({ className }: { className?: string }) {
  return (
    <div aria-hidden="true" className={cn("grooves", className)}>
      <svg viewBox="0 0 100 100" fill="none" className="grooves-turn" aria-hidden="true">
        {grooves.map(({ scale, path, transform }) => (
          <path key={scale} d={path} transform={transform} vectorEffect="non-scaling-stroke" />
        ))}
      </svg>
    </div>
  )
}
