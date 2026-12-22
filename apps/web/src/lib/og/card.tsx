import { letterFit } from "../mark"
import { grooveSource, markSource, palette } from "./drawings"
import { CARD } from "./size"

const PADDING = 84
const COLUMN = 540
const LETTER_WIDTH = 0.665
const LINE_HEIGHT = 1.08
const PAGE_TITLE = { largest: 92, tallest: 200 }
const HOME_TITLE = { largest: 190, tallest: 210 }
const ART_SIZE = 460
const ART_CENTER = { x: 904, y: 315 }
const GROOVE_SIZE = 1500

type CardProps = { title: string; description: string; art: string; branded: boolean }

const longest = (lines: string[]) => Math.max(...lines.map((line) => line.length))

function evenLines(title: string): string[] {
  const words = title.split(" ")
  const breaks = words
    .slice(1)
    .map((_, index) => [words.slice(0, index + 1).join(" "), words.slice(index + 1).join(" ")])
  return breaks.reduce((best, lines) => (longest(lines) <= longest(best) ? lines : best), [title])
}

function fitTitle(title: string, { largest, tallest }: typeof PAGE_TITLE) {
  const lines = evenLines(title)
  const widest = COLUMN / (longest(lines) * LETTER_WIDTH)
  const size = Math.floor(Math.min(largest, widest, tallest / (lines.length * LINE_HEIGHT)))
  return { lines, size }
}

function Letters({ word, size }: { word: string; size: number }) {
  return word.split(/(o)/).map((part, index) => {
    if (part !== "o") return part && <span key={`${part}-${index}`}>{part}</span>
    return (
      <img
        key={`bolt-${index}`}
        src={markSource}
        alt=""
        width={size * letterFit.size}
        height={size * letterFit.size}
        style={{
          marginBottom: size * letterFit.lift,
          marginLeft: size * letterFit.before,
          marginRight: size * letterFit.after,
        }}
      />
    )
  })
}

function Heading({ lines, size }: { lines: string[]; size: number }) {
  return (
    <div
      style={{
        display: "flex",
        flexDirection: "column",
        fontFamily: "Anybody",
        fontSize: size,
        fontWeight: 800,
        letterSpacing: size * -0.035,
        lineHeight: LINE_HEIGHT,
        color: palette.chalk,
      }}
    >
      {lines.map((line) => (
        <div key={line} style={{ display: "flex", columnGap: size * 0.26 }}>
          {line.split(" ").map((word) => (
            <div key={word} style={{ display: "flex", alignItems: "flex-end" }}>
              <Letters word={word} size={size} />
            </div>
          ))}
        </div>
      ))}
    </div>
  )
}

const centered = (size: number) => ({
  position: "absolute" as const,
  left: ART_CENTER.x - size / 2,
  top: ART_CENTER.y - size / 2,
  width: size,
  height: size,
})

export function Card({ title, description, art, branded }: CardProps) {
  return (
    <div
      style={{
        position: "relative",
        display: "flex",
        width: "100%",
        height: "100%",
        overflow: "hidden",
        backgroundColor: palette.oxide,
        fontFamily: "Atkinson",
      }}
    >
      <img src={grooveSource} alt="" style={centered(GROOVE_SIZE)} />
      <img src={art} alt="" style={centered(ART_SIZE)} />
      <div
        style={{
          position: "relative",
          display: "flex",
          flexDirection: "column",
          justifyContent: branded ? "space-between" : "center",
          width: COLUMN + PADDING * 2,
          height: CARD.height,
          padding: PADDING,
        }}
      >
        {branded && <Heading lines={["Bolt"]} size={46} />}
        <div style={{ display: "flex", flexDirection: "column", gap: 24, width: COLUMN }}>
          <Heading {...fitTitle(title, branded ? PAGE_TITLE : HOME_TITLE)} />
          <div
            style={{
              maxWidth: 480,
              textWrap: "balance",
              fontSize: 29,
              lineHeight: 1.4,
              color: palette.muted,
            }}
          >
            {description}
          </div>
        </div>
      </div>
    </div>
  )
}
