export const director = { paused: false }

type Listener = () => void

const listeners = new Set<Listener>()

export function subscribe(listener: Listener) {
  listeners.add(listener)
  return () => void listeners.delete(listener)
}

export function setPaused(paused: boolean) {
  director.paused = paused
  document.documentElement.toggleAttribute("data-paused", paused)
  for (const listener of listeners) listener()
}
