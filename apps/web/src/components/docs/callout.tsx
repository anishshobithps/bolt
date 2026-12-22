import type { ReactNode } from "react"
import { Mark } from "@/components/brand/mark"

export function Callout({ children }: { children: ReactNode }) {
  return (
    <aside className="callout">
      <Mark className="mt-1 size-5 shrink-0 text-primary" />
      <div>{children}</div>
    </aside>
  )
}
