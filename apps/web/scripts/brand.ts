import { mkdir, writeFile } from "node:fs/promises"
import sharp from "sharp"
import { halfPath, headPath, otherHalf, smallHalfPath } from "../src/lib/mark.ts"

const VERMILION = "#ff4f1f"
const OXIDE = "#0f0e0e"
const halves = `<path d="${halfPath}"/><path d="${halfPath}" transform="${otherHalf}"/>`

const mark = (fill: string) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" fill="${fill}"><title>Bolt</title>${halves}</svg>\n`

const favicon = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><title>Bolt</title><defs><linearGradient id="paint" x1=".2" x2=".8" y2="1"><stop stop-color="#ff7a4d"/><stop offset=".45" stop-color="${VERMILION}"/><stop offset="1" stop-color="#d63a10"/></linearGradient></defs><path d="${headPath}" fill="${OXIDE}"/><g fill="url(#paint)"><path d="${smallHalfPath}"/><path d="${smallHalfPath}" transform="${otherHalf}"/></g></svg>\n`

const headTile = async (share: number, size: number) => {
  const width = Math.round(size * share)
  const head = await sharp("src/assets/og/head.png").resize(width, width).toBuffer()
  return sharp({ create: { width: size, height: size, channels: 3, background: OXIDE } })
    .composite([{ input: head }])
    .png()
}

const toIco = (images: { size: number; data: Buffer }[]) => {
  const header = Buffer.from([0, 0, 1, 0, images.length, 0])
  let offset = header.length + images.length * 16
  const entries = images.map(({ size, data }) => {
    const entry = Buffer.alloc(16)
    entry.set([size, size, 0, 0, 1, 0, 32, 0])
    entry.writeUInt32LE(data.length, 8)
    entry.writeUInt32LE(offset, 12)
    offset += data.length
    return entry
  })
  return Buffer.concat([header, ...entries, ...images.map(({ data }) => data)])
}

const faviconAt = async (size: number) => ({
  size,
  data: await sharp(Buffer.from(favicon), { density: 600 }).resize(size, size).png().toBuffer(),
})

await mkdir("public/brand", { recursive: true })
await Promise.all([
  writeFile("public/brand/mark.svg", mark(VERMILION)),
  writeFile("src/app/icon.svg", favicon),
  writeFile("src/app/favicon.ico", toIco(await Promise.all([16, 32, 48].map(faviconAt)))),
  (await headTile(0.78, 1024)).toFile("public/brand/avatar.png"),
  (await headTile(0.84, 180)).toFile("src/app/apple-icon.png"),
  (await headTile(0.72, 512)).toFile("public/brand/app-512.png"),
  (await headTile(0.72, 192)).toFile("public/brand/app-192.png"),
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
