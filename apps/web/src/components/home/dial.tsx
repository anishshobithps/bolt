"use client"

import { type PointerEvent, useRef } from "react"
import { Grooves } from "@/components/brand/grooves"
import { Mark } from "@/components/brand/mark"
import { cn } from "@/lib/cn"
import { setVolume } from "@/lib/player"

const SWEEP = 1.5
const TICKS = 21
const TICK_STEP = 15

function angleAt(event: PointerEvent<HTMLElement>) {
  const { left, top, width, height } = event.currentTarget.getBoundingClientRect()
  return Math.atan2(event.clientY - top - height / 2, event.clientX - left - width / 2) * (180 / Math.PI)
}

const shortest = (degrees: number) => ((degrees + 540) % 360) - 180

function Tick({ index, volume }: { index: number; volume: number }) {
  const angle = (index - (TICKS - 1) / 2) * TICK_STEP
  const reached = angle <= (volume - 100) * SWEEP
  return (
    <line
      x1="100"
      y1="6"
      x2="100"
      y2={index % 5 === 0 ? 19 : 13}
      strokeWidth="2.5"
      strokeLinecap="round"
      transform={`rotate(${angle} 100 100)`}
      className={reached ? "stroke-current" : "stroke-border"}
    />
  )
}

export function Dial({ volume, touched }: { volume: number; touched: boolean }) {
  const drag = useRef<{ angle: number; volume: number }>(null)

  const grab = (event: PointerEvent<HTMLDivElement>) => {
    event.currentTarget.setPointerCapture(event.pointerId)
    drag.current = { angle: angleAt(event), volume }
  }
  const turn = (event: PointerEvent<HTMLDivElement>) => {
    if (!drag.current) return
    const angle = angleAt(event)
    drag.current.volume = Math.min(
      200,
      Math.max(0, drag.current.volume + shortest(angle - drag.current.angle) / SWEEP),
    )
    drag.current.angle = angle
    setVolume(drag.current.volume)
  }
  const release = () => {
    drag.current = null
  }

  return (
    <div
      aria-hidden="true"
      onPointerDown={grab}
      onPointerMove={turn}
      onPointerUp={release}
      onPointerCancel={release}
      className={cn(
        "relative mx-auto aspect-square w-full max-w-md cursor-grab touch-none select-none transition-colors duration-300 active:cursor-grabbing",
        touched ? "text-bolt" : "text-nylon",
      )}
    >
      <Grooves className="start-1/2 top-1/2 -z-10 w-[300%] -translate-x-1/2 -translate-y-1/2 opacity-35 [--groove:currentColor] rtl:translate-x-1/2" />
      <svg viewBox="0 0 200 200" className="absolute inset-0 size-full" aria-hidden="true">
        {Array.from({ length: TICKS }, (_, index) => (
          <Tick key={index * TICK_STEP} index={index} volume={volume} />
        ))}
      </svg>
      <Mark className="absolute inset-[15%] size-[70%]" style={{ rotate: `${(volume - 100) * SWEEP}deg` }} />
    </div>
  )
}
