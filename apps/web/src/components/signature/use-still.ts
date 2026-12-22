"use client"

import * as React from "react"

const QUERY = "(prefers-reduced-motion: reduce)"

const isStill = () => matchMedia(QUERY).matches
const isStillOnServer = () => false

function subscribe(onChange: () => void) {
  const query = matchMedia(QUERY)
  query.addEventListener("change", onChange)
  return () => query.removeEventListener("change", onChange)
}

export const useStill = () => React.useSyncExternalStore(subscribe, isStill, isStillOnServer)
