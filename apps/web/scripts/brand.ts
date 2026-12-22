import { mkdir, writeFile } from "node:fs/promises"
import sharp from "sharp"
import { halfPath, otherHalf } from "../src/lib/mark.ts"

const VERMILION = "#ff4f1f"
const OXIDE = "#0f0e0e"
const halves = `<path d="${halfPath}"/><path d="${halfPath}" transform="${otherHalf}"/>`

const mark = (fill: string) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" fill="${fill}"><title>Bolt</title>${halves}</svg>\n`

const tile = (share: number) => {
  const inset = (100 - 100 * share) / 2
  return Buffer.from(
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="1024" height="1024"><rect width="100" height="100" fill="${OXIDE}"/><g fill="${VERMILION}" transform="translate(${inset} ${inset}) scale(${share})">${halves}</g></svg>`,
  )
}

const square = (share: number, size: number, file: string) =>
  sharp(tile(share)).resize(size, size).png().toFile(file)

await mkdir("public/brand", { recursive: true })
await Promise.all([
  writeFile("public/brand/mark.svg", mark(VERMILION)),
  writeFile("src/app/icon.svg", mark(VERMILION)),
  square(0.6, 1024, "public/brand/avatar.png"),
  square(0.66, 180, "src/app/apple-icon.png"),
])

const ARROW =
  "M5 4.6C5 2.6 7.3 1.6 8.8 2.9L27 18.8C28.6 20.2 27.6 22.8 25.5 22.8H18.6C17.9 22.8 17.2 23.1 16.7 23.6L8.9 30.6C7.4 31.9 5 30.9 5 28.9Z"
const SLOT = "M17.5 7.5L10.6 16.3H16.4L10 26"

type Cursor = { name: string; fill: string; edge: string; slot: string }

const cursors: Cursor[] = [
  { name: "arrow", fill: OXIDE, edge: VERMILION, slot: VERMILION },
  { name: "press", fill: VERMILION, edge: "#f3f0ee", slot: OXIDE },
]

const cursorImage = ({ fill, edge, slot }: Cursor) =>
  Buffer.from(
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 34 34" width="272" height="272"><clipPath id="body"><path d="${ARROW}"/></clipPath><path d="${ARROW}" fill="${fill}"/><path d="${SLOT}" fill="none" stroke="${slot}" stroke-width="2.4" clip-path="url(#body)"/><path d="${ARROW}" fill="none" stroke="${edge}" stroke-width="2.2" stroke-linejoin="round"/></svg>`,
  )

const drawCursor = (cursor: Cursor, density: number) =>
  sharp(cursorImage(cursor))
    .resize(30 * density)
    .png()
    .toFile(`public/brand/cursor-${cursor.name}-${density}x.png`)

await Promise.all(cursors.flatMap((cursor) => [1, 2].map((density) => drawCursor(cursor, density))))
