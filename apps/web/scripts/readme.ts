import { mkdir, readFile, writeFile } from "node:fs/promises"
import { render } from "takumi-js"
import { grooves } from "../src/lib/grooves.ts"
import { halfPath, letterFit, otherHalf } from "../src/lib/mark.ts"

const OUT = "../../assets/readme"
const BOLT = "#ff4f1f"

const themes = {
  dark: {
    page: "#141211",
    line: "#2b2826",
    text: "#f3f0ee",
    soft: "#aaa6a3",
    groove: "#4a4644",
    key: "#23201f",
    edge: "#0c0b0b",
  },
  light: {
    page: "#f6f4f3",
    line: "#dedad7",
    text: "#1c1918",
    soft: "#5f5a57",
    groove: "#bdb7b3",
    key: "#ffffff",
    edge: "#cfcac7",
  },
}

type ThemeName = keyof typeof themes
type Theme = (typeof themes)[ThemeName]

const svgSource = (svg: string) => `data:image/svg+xml;base64,${Buffer.from(svg).toString("base64")}`

const boltSource = svgSource(
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" fill="${BOLT}"><path d="${halfPath}"/><path d="${halfPath}" transform="${otherHalf}"/></svg>`,
)

const grooveSource = (color: string, size: number) =>
  svgSource(
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" fill="none" stroke="${color}">${grooves
      .map(
        ({ scale, path, transform }) =>
          `<path d="${path}" transform="${transform}" stroke-width="${(200 / size / scale).toFixed(3)}" stroke-opacity="${(1.1 - scale).toFixed(2)}"/>`,
      )
      .join("")}</svg>`,
  )

const image = (source: string, x: number, y: number, size: number) =>
  `<img src="${source}" style="position:absolute;left:${x}px;top:${y}px;width:${size}px;height:${size}px"/>`

const letters = (word: string, size: number) =>
  word
    .split(/(o)/)
    .filter(Boolean)
    .map((part) =>
      part === "o"
        ? `<img src="${boltSource}" style="width:${size * letterFit.size}px;height:${size * letterFit.size}px;margin:0 ${size * letterFit.after}px ${size * letterFit.lift}px ${size * letterFit.before}px"/>`
        : `<span>${part}</span>`,
    )
    .join("")

const heading = (text: string, size: number, color: string) =>
  `<div style="display:flex;align-items:flex-end;font-family:Anybody;font-weight:800;font-size:${size}px;letter-spacing:${size * -0.035}px;line-height:1.08;color:${color}">${letters(text, size)}</div>`

const text = (content: string, size: number, color: string, width: number) =>
  `<div style="font-family:Atkinson;font-size:${size}px;line-height:1.35;color:${color};width:${width}px;text-wrap:balance">${content}</div>`

const panel = ({ page, line }: Theme, body: string) =>
  `<div style="position:relative;display:flex;width:100%;height:100%;overflow:hidden;border-radius:36px;border:3px solid ${line};background-color:${page}">${body}</div>`

const CARD = { width: 900, height: 420, art: 380 }

const cards = [
  { name: "gateway", title: "Gateway", text: "Listens to Discord and keeps every queue", art: "gateway" },
  { name: "engine", title: "Engine", text: "Plays the music in your voice channel", art: "engine" },
  { name: "resolver", title: "Resolver", text: "Finds the song you asked for", art: "resolver" },
  { name: "cli", title: "CLI", text: "Shows you how everything is running", art: "cli" },
  { name: "website", title: "Website", text: "The landing page and the guides", art: "stack" },
  { name: "docs", title: "Docs", text: "Set it up, use it and see how it works", art: "bolt" },
]

const artSource = async (name: string) =>
  `data:image/png;base64,${(await readFile(`src/assets/og/${name}.png`)).toString("base64")}`

async function card(theme: Theme, { title, text: words, art }: (typeof cards)[number]) {
  const center = { x: 690, y: CARD.height / 2 }
  return panel(
    theme,
    image(grooveSource(theme.groove, 1000), center.x - 500, center.y - 500, 1000) +
      image(await artSource(art), center.x - CARD.art / 2, center.y - CARD.art / 2, CARD.art) +
      `<div style="position:relative;display:flex;flex-direction:column;justify-content:center;gap:16px;padding-left:52px;height:100%">${heading(title, 74, theme.text)}${text(words, 33, theme.soft, 390)}</div>`,
  )
}

const KEY = { height: 116, letter: 24.5, padding: 84 }

const keys = [
  { name: "start", label: "Get started", primary: true },
  { name: "docker", label: "Docker" },
  { name: "commands", label: "Commands" },
  { name: "how", label: "How it works" },
  { name: "website", label: "Website" },
]

const keyWidth = (label: string) => Math.round(label.length * KEY.letter + KEY.padding)

function key({ key: face, edge, text: ink, line }: Theme, label: string, primary = false) {
  const colors = primary
    ? { face: BOLT, edge: "#9c2c0b", ink: "#170b06", line: BOLT }
    : { face, edge, ink, line }
  return `<div style="display:flex;width:100%;height:100%;padding-bottom:10px;border-radius:30px;background-color:${colors.edge}"><div style="display:flex;width:100%;height:100%;align-items:center;justify-content:center;border-radius:30px;border:3px solid ${colors.line};background-color:${colors.face};color:${colors.ink};font-family:Anybody;font-weight:800;font-size:34px;letter-spacing:-0.6px">${label}</div></div>`
}

const FOOTER = { width: 1800, height: 300 }

const footer = (theme: Theme) =>
  panel(
    theme,
    image(grooveSource(theme.groove, 1500), 900 - 750, 150 - 750, 1500) +
      `<div style="position:relative;display:flex;width:100%;height:100%;align-items:center;justify-content:space-between;padding:0 72px">${heading("Bolt", 120, theme.text)}<div style="display:flex;flex-direction:column;align-items:flex-end;gap:8px">${`<div style="font-family:Atkinson;font-size:38px;color:${theme.text}">Copyright 2026 Anish Shobith P S (n10nce)</div>`}${`<div style="font-family:Atkinson;font-size:34px;color:${theme.soft}">Apache License 2.0</div>`}</div></div>`,
  )

const fonts = [
  { name: "Anybody", weight: 800, data: await readFile("src/assets/fonts/anybody-heading.ttf") },
  { name: "Atkinson", weight: 500, data: await readFile("src/assets/fonts/atkinson-text.ttf") },
]

const save = async (file: string, html: string, size: { width: number; height: number }) =>
  writeFile(`${OUT}/${file}.webp`, await render(html, { ...size, format: "webp", quality: 90, fonts }))

await mkdir(OUT, { recursive: true })
for (const name of Object.keys(themes) as ThemeName[]) {
  const theme = themes[name]
  await Promise.all([
    ...cards.map(async (item) => save(`card-${item.name}-${name}`, await card(theme, item), CARD)),
    ...keys.map(({ name: id, label, primary }) =>
      save(`key-${id}-${name}`, key(theme, label, primary), { width: keyWidth(label), height: KEY.height }),
    ),
    save(`footer-${name}`, footer(theme), FOOTER),
  ])
}
