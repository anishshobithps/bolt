type Cleanup = () => void

function observeAll(selector: string, observer: IntersectionObserver): Cleanup {
  document.querySelectorAll(selector).forEach((element) => {
    observer.observe(element)
  })
  return () => observer.disconnect()
}

export function watchLoops(): Cleanup {
  const observer = new IntersectionObserver((entries) => {
    for (const { target, isIntersecting } of entries) target.toggleAttribute("data-live", isIntersecting)
  })
  return observeAll("[data-loop]", observer)
}

export function watchRises(): Cleanup {
  const observer = new IntersectionObserver((entries) => {
    for (const { target, isIntersecting, boundingClientRect } of entries) {
      const below = !isIntersecting && boundingClientRect.top >= innerHeight
      target.toggleAttribute("data-below", below)
      if (!below) observer.unobserve(target)
    }
  })
  const stop = observeAll("[data-rise]", observer)
  return () => {
    stop()
    document.querySelectorAll("[data-below]").forEach((element) => {
      element.removeAttribute("data-below")
    })
  }
}
