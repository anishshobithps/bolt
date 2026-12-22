import { grooves } from "../grooves"
import { halfPath, otherHalf } from "../mark"

export const palette = {
  oxide: "#0f0e0e",
  chalk: "#f3f0ee",
  muted: "#aaa6a3",
  bolt: "#ff4f1f",
  groove: "#4a4644",
}

const toSource = (svg: string) => `data:image/svg+xml;base64,${Buffer.from(svg).toString("base64")}`

export const markSource = toSource(
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" fill="${palette.bolt}"><path d="${halfPath}"/><path d="${halfPath}" transform="${otherHalf}"/></svg>`,
)

const GROOVE_SIZE = 1500
const LINE = 1.4

const ringMarkup = grooves
  .map(
    ({ scale, path, transform }) =>
      `<path d="${path}" transform="${transform}" stroke-width="${((LINE * 100) / GROOVE_SIZE / scale).toFixed(4)}" stroke-opacity="${(1.15 - scale).toFixed(2)}"/>`,
  )
  .join("")

export const grooveSource = toSource(
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" fill="none" stroke="${palette.groove}">${ringMarkup}</svg>`,
)
