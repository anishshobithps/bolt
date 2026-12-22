"use client"

import { useEffect } from "react"
import { getPlayer, pause, subscribe, tick } from "@/lib/player"
import { Speaker } from "@/lib/speaker"

const TICK_MS = 250

function startSound() {
  let speaker: Speaker | undefined
  let previous = getPlayer()
  const stop = subscribe(() => {
    const { queue, index, playing, volume, preset } = getPlayer()
    const song = queue[index]
    const same =
      song === previous.queue[previous.index] &&
      playing === previous.playing &&
      volume === previous.volume &&
      preset === previous.preset
    previous = getPlayer()
    if (same || (!speaker && !playing)) return
    speaker ??= new Speaker()
    speaker.play({ song, playing, volume, preset }).catch(pause)
  })
  const timer = setInterval(() => tick(TICK_MS / 1000), TICK_MS)
  return () => {
    stop()
    clearInterval(timer)
    pause()
    speaker?.close()
  }
}

export function Sound() {
  useEffect(startSound, [])
  return null
}
