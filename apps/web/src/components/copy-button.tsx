"use client"

import { CheckIcon, CopyIcon, WarningIcon } from "@phosphor-icons/react"
import { Button } from "@ui-sdk/react/button"
import { useEffect, useRef, useState } from "react"
import { cn } from "@/lib/cn"

const FEEDBACK_MS = 2000

type Outcome = "idle" | "copied" | "failed"

const messages: Record<Outcome, string> = { idle: "", copied: "Copied", failed: "Copy failed" }
const icons = { idle: CopyIcon, copied: CheckIcon, failed: WarningIcon }

const writeText = (text: string): Promise<Outcome> =>
  navigator.clipboard.writeText(text).then(
    () => "copied",
    () => "failed",
  )

export function CopyButton({ text, label, className }: { text: string; label: string; className?: string }) {
  const [outcome, setOutcome] = useState<Outcome>("idle")
  const timer = useRef<ReturnType<typeof setTimeout>>(undefined)
  const Icon = icons[outcome]

  useEffect(() => () => clearTimeout(timer.current), [])

  async function copy() {
    clearTimeout(timer.current)
    setOutcome(await writeText(text))
    timer.current = setTimeout(() => setOutcome("idle"), FEEDBACK_MS)
  }

  return (
    <span className={cn("inline-flex items-center gap-2", className)}>
      <span role="status" className="text-sm">
        {messages[outcome]}
      </span>
      <Button
        onClick={copy}
        aria-label={label}
        className="grid size-9 place-items-center rounded-lg transition-[background-color,scale] duration-150 ease-out active:scale-[0.97] fine:hover:bg-muted max-md:size-11"
      >
        <Icon className="size-4.5" />
      </Button>
    </span>
  )
}
