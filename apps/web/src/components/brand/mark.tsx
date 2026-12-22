import type { ComponentProps } from "react"
import { halfPath, otherHalf } from "@/lib/mark"

export function Mark(props: ComponentProps<"svg">) {
  return (
    <svg viewBox="0 0 100 100" fill="currentColor" aria-hidden="true" {...props}>
      <path d={halfPath} />
      <path d={halfPath} transform={otherHalf} />
    </svg>
  )
}
