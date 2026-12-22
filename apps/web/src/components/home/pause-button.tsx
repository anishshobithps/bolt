"use client"

import { PauseIcon, PlayIcon } from "@phosphor-icons/react"
import { Button } from "@ui-sdk/react/button"
import { usePaused } from "@/components/signature/use-paused"
import { useStill } from "@/components/signature/use-still"

export function PauseButton() {
  const [paused, setPaused] = usePaused()
  const Icon = paused ? PlayIcon : PauseIcon
  if (useStill()) return null
  return (
    <Button
      onClick={() => setPaused(!paused)}
      className="inline-flex min-h-11 items-center gap-2 rounded-lg font-bold text-muted-foreground transition-colors duration-150 fine:hover:text-foreground"
    >
      <Icon weight="fill" className="size-4" />
      {paused ? "Play motion" : "Pause motion"}
    </Button>
  )
}
