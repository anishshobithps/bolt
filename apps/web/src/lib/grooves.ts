import { headPath } from "./mark.ts"

const TRACKS = [9, 13, 7, 11, 8]
const INNER = 0.3
const GAP = 0.022
const SPACING = 0.0125

function ringScales() {
  let scale = INNER
  return TRACKS.flatMap((rings) => {
    scale += GAP
    return Array.from({ length: rings }, () => {
      scale += SPACING
      return scale
    })
  })
}

export const grooves = ringScales().map((scale) => ({
  scale,
  path: headPath,
  transform: `translate(50 50) scale(${scale.toFixed(4)}) translate(-50 -50)`,
}))
