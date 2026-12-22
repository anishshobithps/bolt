import { useSyncExternalStore } from "react"
import type { Preset } from "./equalizer"
import { clamp } from "./math"
import { songById, songs } from "./songs"

export type Loop = "off" | "track" | "queue"

export type Player = {
  queue: string[]
  index: number
  playing: boolean
  position: number
  volume: number
  preset: Preset
  loop: Loop
}

const MAX_VOLUME = 200
const VOLUME_STEP = 10
const RESTART_AFTER = 3
const nextLoop: Record<Loop, Loop> = { off: "track", track: "queue", queue: "off" }

const initial: Player = {
  queue: songs.map((song) => song.id),
  index: 0,
  playing: false,
  position: 41,
  volume: 100,
  preset: "flat",
  loop: "off",
}

let state = initial
const listeners = new Set<() => void>()

export function subscribe(listener: () => void) {
  listeners.add(listener)
  return () => void listeners.delete(listener)
}

export const getPlayer = () => state
export const usePlayer = () => useSyncExternalStore(subscribe, getPlayer, () => initial)

function change(changes: Partial<Player>) {
  state = { ...state, ...changes }
  for (const listener of listeners) listener()
}

const goTo = (index: number) => change({ index, position: 0 })

function skip() {
  const last = state.index === state.queue.length - 1
  if (!last) return goTo(state.index + 1)
  if (state.loop === "queue") return goTo(0)
  change({ playing: false, position: 0 })
}

function back() {
  if (state.position > RESTART_AFTER || state.index === 0) return change({ position: 0 })
  goTo(state.index - 1)
}

export const setVolume = (volume: number) => change({ volume: clamp(Math.round(volume), 0, MAX_VOLUME) })
export const setPreset = (preset: Preset) => change({ preset })
export const isTouched = ({ volume, preset }: Player) => volume !== 100 || preset !== "flat"

export const controls = {
  back,
  skip,
  toggle: () => change({ playing: !state.playing }),
  loop: () => change({ loop: nextLoop[state.loop] }),
  quieter: () => setVolume(state.volume - VOLUME_STEP),
  louder: () => setVolume(state.volume + VOLUME_STEP),
}

export const pause = () => change({ playing: false })

export function request(id: string) {
  const rest = state.queue.slice(state.index + 1).filter((queued) => queued !== id)
  const queue = [...state.queue.slice(0, state.index + 1), id, ...rest]
  change({ queue, index: state.index + 1, position: 0, playing: true })
}

export function tick(seconds: number) {
  if (!state.playing) return
  const position = state.position + seconds
  if (position < songById(state.queue[state.index]).seconds) return change({ position })
  if (state.loop === "track") return change({ position: 0 })
  skip()
}

export const upcoming = ({ queue, index }: Player) => queue.slice(index + 1).map(songById)

export function clock(seconds: number) {
  const whole = Math.floor(seconds)
  return `${Math.floor(whole / 60)}:${String(whole % 60).padStart(2, "0")}`
}
