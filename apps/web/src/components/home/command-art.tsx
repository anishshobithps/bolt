import type { CSSProperties, ReactNode } from "react"
import type { CommandName } from "@/lib/commands"
import { halfPath, headPath, otherHalf } from "@/lib/mark"

const WIDTH = 360
const HEIGHT = 200
const CENTER = WIDTH / 2
const MIDDLE = HEIGHT / 2

type HexProps = { x: number; y?: number; size: number; className?: string }

const place = (x: number, y: number, size: number) =>
  `translate(${x - size / 2} ${y - size / 2}) scale(${size / 100})`

function Bolt({ x, y = MIDDLE, size, className }: HexProps) {
  return (
    <g transform={place(x, y, size)} className={className}>
      <path d={halfPath} />
      <path d={halfPath} transform={otherHalf} />
    </g>
  )
}

function Ring({ x, y = MIDDLE, size, className }: HexProps) {
  return (
    <path
      d={headPath}
      transform={place(x, y, size)}
      fill="none"
      strokeWidth="2"
      vectorEffect="non-scaling-stroke"
      className={className}
    />
  )
}

const TYPED = [
  { x: 48, width: 34 },
  { x: 90, width: 22 },
  { x: 120, width: 40 },
]

function Play() {
  return (
    <>
      <rect
        x="22"
        y={MIDDLE - 28}
        width="164"
        height="56"
        rx="18"
        strokeWidth="2"
        className="fill-card stroke-border"
      />
      {TYPED.map(({ x, width }, index) => (
        <rect
          key={x}
          x={x}
          y={MIDDLE - 5}
          width={width}
          height="10"
          rx="5"
          className="art-typed fill-chalk"
          style={{ "--word": index } as CSSProperties}
        />
      ))}
      {[150, 128, 106].map((size) => (
        <Ring key={size} x={268} size={size} className="stroke-border" />
      ))}
      <g className="art-record">
        <Bolt x={268} size={82} className="fill-bolt" />
      </g>
    </>
  )
}

const TILE_GAP = 100
const TILES = [-2, -1, 0, 1, 2, 3].map((slot) => CENTER + slot * TILE_GAP)

function Tiles({ className }: { className: string }) {
  return (
    <g className="art-skip">
      {TILES.map((x) => (
        <Bolt key={x} x={x} size={84} className={className} />
      ))}
    </g>
  )
}

function Skip() {
  return (
    <>
      <clipPath id="skip-window">
        <path d={headPath} transform={place(CENTER, MIDDLE, 98)} />
      </clipPath>
      <Tiles className="fill-border" />
      <path d={headPath} transform={place(CENTER, MIDDLE, 98)} className="fill-graphite" />
      <g clipPath="url(#skip-window)">
        <Tiles className="fill-bolt" />
      </g>
      <Ring x={CENTER} size={124} className="stroke-bolt" />
    </>
  )
}

const TRACK = { x: 74, y: 38, width: 212, height: 124, rx: 62 }

function Loop() {
  return (
    <>
      <rect {...TRACK} fill="none" strokeWidth="12" className="stroke-border" />
      <rect
        {...TRACK}
        fill="none"
        strokeWidth="12"
        strokeLinecap="round"
        pathLength="100"
        strokeDasharray="24 76"
        className="art-loop stroke-bolt"
      />
      <Bolt x={CENTER} size={56} className="fill-chalk" />
    </>
  )
}

const ROW = 34
const ORDERS = [
  [2, 0, 4, 1, 3],
  [4, 3, 0, 2, 1],
]
const QUEUE = [196, 244, 168, 226, 142]

function Shuffle() {
  return QUEUE.map((width, index) => {
    const [first, second] = ORDERS.map((order) => `${(order[index] - index) * ROW}px`)
    return (
      <g
        key={width}
        className={`art-shuffle ${index === 2 ? "fill-bolt" : "fill-border"}`}
        style={{ "--first": first, "--second": second } as CSSProperties}
      >
        <Bolt x={52} y={32 + index * ROW} size={24} />
        <rect x="76" y={26 + index * ROW} width={width} height="12" rx="6" />
      </g>
    )
  })
}

const KNOBS = [-34, -12, 18, 30, 8, -22]

function Filters() {
  return KNOBS.map((lift, index) => {
    const x = 70 + index * 44
    return (
      <g key={x}>
        <path d={`M${x} 34V166`} strokeWidth="6" strokeLinecap="round" className="stroke-border" />
        <g
          className="art-knob"
          style={
            {
              "--lift": `${lift}px`,
              "--drop": `${-lift * 0.7}px`,
              "--delay": `${index * -0.45}s`,
            } as CSSProperties
          }
        >
          <Bolt x={x} size={34} className="fill-bolt" />
        </g>
      </g>
    )
  })
}

const WAVES = Array.from({ length: 27 }, (_, index) => {
  const share = index / 26
  const swell = 46 + 22 * Math.sin(index * 1.7)
  return { x: 24 + index * 12, share, swell }
})
const ease = (value: number) => {
  const share = Math.min(1, Math.max(0, value))
  return share * share * (3 - 2 * share)
}
const FADE_FROM = 0.28
const FADE_LENGTH = 0.44
const SMALLEST = 3

function Crossfade() {
  return (
    <>
      {WAVES.map(({ x, share, swell }) => {
        const incoming = ease((share - FADE_FROM) / FADE_LENGTH)
        const [before, after] = [swell * (1 - incoming), swell * incoming]
        return (
          <g key={x}>
            {before > SMALLEST && (
              <rect
                x={x - 3}
                y={MIDDLE - 3 - before}
                width="6"
                height={before}
                rx="3"
                className="fill-bolt"
              />
            )}
            {after > SMALLEST && (
              <rect x={x - 3} y={MIDDLE + 3} width="6" height={after} rx="3" className="fill-chalk" />
            )}
          </g>
        )
      })}
      <path
        d="M24 24V176"
        strokeWidth="3"
        strokeLinecap="round"
        className="art-playhead stroke-muted-foreground"
      />
    </>
  )
}

const drawings: Record<CommandName, () => ReactNode> = {
  play: Play,
  skip: Skip,
  loop: Loop,
  shuffle: Shuffle,
  filters: Filters,
  crossfade: Crossfade,
}

export function CommandArt({ name }: { name: CommandName }) {
  const Drawing = drawings[name]
  return (
    <svg viewBox={`0 0 ${WIDTH} ${HEIGHT}`} aria-hidden="true" className="w-full">
      <Drawing />
    </svg>
  )
}
