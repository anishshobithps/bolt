"use client"

import { cancelFrame, type FrameData, frame } from "motion/react"
import { useEffect, useRef } from "react"
import { Grooves } from "@/components/brand/grooves"
import { currentView, inSteps, litCount } from "./scenes"
import { useStill } from "./use-still"

const root = () => document.documentElement
const showStill = (reason: unknown) => {
  console.warn(reason)
  root().toggleAttribute("data-stage-failed", true)
}
const isControl = (target: EventTarget | null) =>
  target instanceof Element && target.closest("a, button, input")

async function startStage(canvas: HTMLCanvasElement, still: boolean, signal: AbortSignal) {
  const { Engine } = await import("./engine")
  if (signal.aborted) return
  const engine = new Engine({ canvas, still })
  await engine.prepare()
  if (signal.aborted) return engine.dispose()
  const sections = [...document.querySelectorAll<HTMLElement>("[data-scene]")]
  const story = sections.find((section) => section.dataset.scene === "story")
  if (story) story.dataset.step = "0"
  let drawn = 0
  let step = "0"

  const draw = ({ timestamp }: FrameData) => {
    const elapsed = (timestamp - drawn) / 1000
    if (document.hidden || elapsed < engine.interval) return
    const view = currentView(sections)
    if (!view) return
    drawn = timestamp
    const progress = still ? inSteps(view.progress) : view.progress
    const lit = String(litCount(progress))
    if (view.name === "story" && lit !== step) {
      step = lit
      view.section.dataset.step = lit
    }
    engine.frame(Math.min(elapsed, 1), { ...view, progress })
  }
  const point = ({ clientX, clientY }: PointerEvent) => engine.point(clientX, clientY)
  const poke = (event: PointerEvent) => {
    point(event)
    if (!isControl(event.target)) engine.poke()
  }
  const resize = new ResizeObserver(() => engine.resize())

  resize.observe(canvas)
  addEventListener("pointermove", point, { passive: true, signal })
  addEventListener("pointerdown", poke, { passive: true, signal })
  frame.update(draw, true)
  root().toggleAttribute("data-stage-ready", true)
  signal.addEventListener("abort", () => {
    cancelFrame(draw)
    resize.disconnect()
    engine.dispose()
    root().removeAttribute("data-stage-ready")
  })
}

export function Stage() {
  const canvas = useRef<HTMLCanvasElement>(null)
  const still = useStill()
  useEffect(() => {
    const controller = new AbortController()
    if (canvas.current) startStage(canvas.current, still, controller.signal).catch(showStill)
    return () => controller.abort()
  }, [still])
  return (
    <div
      aria-hidden="true"
      className="pointer-events-none fixed inset-x-0 top-0 h-lvh overflow-hidden bg-oxide"
    >
      <Grooves className="grooves-page end-[-34vw] top-1/2 w-[190vw] -translate-y-1/2 max-md:end-[-70vw] max-md:top-[24svh] max-md:w-[240vw] md:end-[-22vw] md:w-[100vw]" />
      <canvas key={String(still)} ref={canvas} className="stage absolute end-0 h-full w-full sm:w-3/5" />
    </div>
  )
}
