import { clamp, lerp, smoothstep } from "@/lib/math"
import { PITCH, PLATE_HEIGHT, SHANK } from "./shapes"

export type SceneName = "hero" | "story"
export type View = { name: SceneName; progress: number; section: HTMLElement; slot: DOMRect }

const CLEARANCE = 0.35
const TRAVEL = SHANK + CLEARANCE
const PLATE_GAP = 1.05
const FIRST_PLATE = -0.05
const DRIVEN_AT = 0.86
const STEPS = 3

const reachedAt = (plate: number) => (CLEARANCE + PLATE_GAP * plate) / TRAVEL

export function storyAt(progress: number) {
  const height = TRAVEL * (1 - clamp(progress / DRIVEN_AT))
  const squeeze = smoothstep(progress, DRIVEN_AT - 0.06, 1)
  return {
    height,
    turn: (height / PITCH) * 2 * Math.PI,
    plate: (index: number) => FIRST_PLATE - index * lerp(PLATE_GAP, PLATE_HEIGHT + 0.03, squeeze),
    lit: (index: number) =>
      smoothstep(progress / DRIVEN_AT, reachedAt(index) - 0.05, reachedAt(index) + 0.04),
  }
}

export const litCount = (progress: number) => {
  const { lit } = storyAt(progress)
  return [0, 1, 2].filter((plate) => lit(plate) > 0.5).length
}

export const inSteps = (progress: number) => Math.round(progress * STEPS) / STEPS

export function currentView(sections: HTMLElement[]): View | undefined {
  const middle = innerHeight / 2
  const section = sections.find((element) => {
    const { top, bottom } = element.getBoundingClientRect()
    return top < innerHeight && bottom > 0 && (top <= middle || bottom >= middle)
  })
  const slot = section?.querySelector("[data-slot-3d]")
  if (!section || !slot) return
  const { top, height } = section.getBoundingClientRect()
  const progress = clamp(-top / Math.max(height - innerHeight, 1))
  return { name: section.dataset.scene as SceneName, progress, section, slot: slot.getBoundingClientRect() }
}
