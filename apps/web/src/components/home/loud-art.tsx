import type { CSSProperties } from "react"
import { halfPath, headPath, otherHalf } from "@/lib/mark"

const WIDTH = 968
const START = 22
const HEIGHT = 520
const MIDDLE = HEIGHT / 2
const SPEAKER = { x: 736, size: 430 }
const BARS = 13
const FIRST_BAR = 188
const BAR_GAP = 21
const BAR_WIDTH = 11
const SHORTEST = 12
const TALLEST = 190
const RIPPLES = [0, 1, 2]
const SCREWS = Array.from({ length: 6 }, (_, index) => index * 60)

const bars = Array.from({ length: BARS }, (_, index) => {
  const share = index / (BARS - 1)
  const height = SHORTEST + (TALLEST - SHORTEST) * share ** 1.7
  return { index, height, x: FIRST_BAR + index * BAR_GAP, strength: 0.18 + 0.82 * share }
})

const delay = (seconds: number) => ({ "--delay": `${seconds}s` }) as CSSProperties
const centered = (x: number, size: number) =>
  `translate(${x - size / 2} ${MIDDLE - size / 2}) scale(${size / 100})`

function Keycap() {
  return (
    <g>
      <rect x="24" y={MIDDLE - 58} width="128" height="132" rx="26" className="fill-border" />
      <g className="key-press">
        <rect
          x="24"
          y={MIDDLE - 74}
          width="128"
          height="128"
          rx="26"
          className="fill-muted stroke-border"
          strokeWidth="2"
        />
        <rect x="38" y={MIDDLE - 66} width="100" height="100" rx="18" className="fill-card" />
        <path
          d={`M76 ${MIDDLE + 12}L100 ${MIDDLE - 44}`}
          strokeWidth="13"
          strokeLinecap="round"
          className="stroke-bolt"
        />
      </g>
    </g>
  )
}

function Bars() {
  return bars.map(({ index, height, x, strength }) => (
    <rect
      key={x}
      x={x}
      y={MIDDLE - height / 2}
      width={BAR_WIDTH}
      height={height}
      rx={BAR_WIDTH / 2}
      style={delay(index * 0.05)}
      fillOpacity={strength}
      className="sound-bar fill-bolt"
    />
  ))
}

function Speaker() {
  const { x, size } = SPEAKER
  return (
    <g>
      {RIPPLES.map((ripple) => (
        <g key={ripple} transform={centered(x, size)}>
          <path
            d={headPath}
            fill="none"
            vectorEffect="non-scaling-stroke"
            strokeWidth="3"
            style={delay(ripple * 0.36)}
            className="ripple stroke-bolt"
          />
        </g>
      ))}
      <path d={headPath} transform={centered(x, size)} className="fill-muted" />
      <path
        d={headPath}
        transform={centered(x, size - 10)}
        vectorEffect="non-scaling-stroke"
        strokeWidth="2"
        className="fill-card stroke-border"
      />
      {SCREWS.map((angle) => (
        <g
          key={angle}
          transform={`rotate(${angle} ${x} ${MIDDLE}) translate(${x - 11} ${MIDDLE - 190}) scale(.22)`}
        >
          <path d={halfPath} className="fill-border" />
          <path d={halfPath} transform={otherHalf} className="fill-border" />
        </g>
      ))}
      <g className="speaker-cone">
        <path d={headPath} transform={centered(x, 316)} className="fill-background" />
        {[282, 246, 210].map((ring) => (
          <path
            key={ring}
            d={headPath}
            transform={centered(x, ring)}
            fill="none"
            vectorEffect="non-scaling-stroke"
            strokeWidth="2"
            className="stroke-border"
          />
        ))}
        <g transform={centered(x, 168)} className="fill-bolt">
          <path d={halfPath} />
          <path d={halfPath} transform={otherHalf} />
        </g>
      </g>
    </g>
  )
}

export function LoudArt() {
  return (
    <div data-loop="" aria-hidden="true">
      <svg
        viewBox={`${START} 0 ${WIDTH - START} ${HEIGHT}`}
        className="w-full overflow-visible"
        aria-hidden="true"
      >
        <Speaker />
        <Bars />
        <Keycap />
      </svg>
    </div>
  )
}
