"use client"

import { type LenisRef, ReactLenis } from "lenis/react"
import { cancelFrame, type FrameData, frame } from "motion/react"
import { type ReactNode, type RefObject, useEffect, useRef } from "react"
import { setPaused } from "./director"
import { watchLoops, watchRises } from "./page"
import { Stage } from "./stage"
import { useStill } from "./use-still"

const scrolling = { autoRaf: false, anchors: true, lerp: 0.12 }

function useSharedTicker(lenis: RefObject<LenisRef | null>) {
  useEffect(() => {
    const update = ({ timestamp }: FrameData) => lenis.current?.lenis?.raf(timestamp)
    frame.update(update, true)
    return () => cancelFrame(update)
  }, [lenis])
}

export function Experience({ children }: { children: ReactNode }) {
  const still = useStill()
  const lenis = useRef<LenisRef>(null)
  useSharedTicker(lenis)
  useEffect(() => {
    if (still) return
    const cleanups = [watchLoops(), watchRises()]
    return () => {
      for (const cleanup of cleanups) cleanup()
      setPaused(false)
    }
  }, [still])
  return (
    <>
      {!still && <ReactLenis root ref={lenis} options={scrolling} />}
      <Stage />
      {children}
    </>
  )
}
