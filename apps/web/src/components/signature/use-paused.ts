"use client"

import * as React from "react"
import { director, setPaused, subscribe } from "./director"

const isPaused = () => director.paused
const isPausedOnServer = () => false

export function usePaused() {
  return [React.useSyncExternalStore(subscribe, isPaused, isPausedOnServer), setPaused] as const
}
