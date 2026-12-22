import { flushStart } from "@/lib/bearings"
import { cn } from "@/lib/cn"
import { Mark } from "./mark"

export function Wordmark({ className }: { className?: string }) {
  return (
    <span className={cn("wordmark display", className)}>
      <span className="sr-only">Bolt</span>
      <span aria-hidden="true" className="inline-block" style={flushStart("B")}>
        B<Mark className="glyph text-bolt" />
        lt
      </span>
    </span>
  )
}
