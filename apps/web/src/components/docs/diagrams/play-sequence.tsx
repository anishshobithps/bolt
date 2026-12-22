import { Logo, type LogoName } from "@/components/brand/logos"
import { Diagram, type Metal } from "./parts"

type Lane = { name: string; logo?: LogoName; metal?: Metal }
type Message = { from: number; to: number; text: string; reply?: boolean }
type Phase = { title: string[]; messages: Message[] }

const lanes: Lane[] = [
  { name: "You" },
  { name: "Gateway", logo: "elixir", metal: "nylon" },
  { name: "Resolver", logo: "go", metal: "zinc" },
  { name: "Engine", logo: "rust", metal: "brass" },
  { name: "Discord" },
]
const [YOU, GATEWAY, RESOLVER, ENGINE, DISCORD] = lanes.keys()

const phases: Phase[] = [
  {
    title: ["Find", "the song"],
    messages: [
      { from: YOU, to: GATEWAY, text: "/play query" },
      { from: GATEWAY, to: RESOLVER, text: "Resolve" },
      { from: RESOLVER, to: GATEWAY, text: "tracks", reply: true },
    ],
  },
  {
    title: ["Join", "the channel"],
    messages: [
      { from: GATEWAY, to: DISCORD, text: "join the voice channel" },
      { from: DISCORD, to: GATEWAY, text: "voice state and server update", reply: true },
      { from: GATEWAY, to: ENGINE, text: "Connect(session, token, endpoint)" },
    ],
  },
  {
    title: ["Play it"],
    messages: [
      { from: GATEWAY, to: RESOLVER, text: "ResolveStream" },
      { from: RESOLVER, to: GATEWAY, text: "URL, source address", reply: true },
      { from: GATEWAY, to: ENGINE, text: "Play(track, stream, volume, crossfade)" },
      { from: ENGINE, to: DISCORD, text: "encrypted Opus" },
      { from: ENGINE, to: GATEWAY, text: "TrackStarted, PlayerUpdate, TrackEnded", reply: true },
    ],
  },
  {
    title: ["Line up", "the next one"],
    messages: [{ from: GATEWAY, to: RESOLVER, text: "ResolveStream again" }],
  },
]

const EDGE = 12
const LANE_GAP = 212
const FIRST_LANE = 226
const HEADER = 92
const ROW = 62
const BAND_PADDING = 18
const BAND_GAP = 12
const DOT = 4
const WIDTH = FIRST_LANE + LANE_GAP * DISCORD + 92

const laneX = (lane: number) => FIRST_LANE + lane * LANE_GAP
const bandHeight = ({ messages }: Phase) => messages.length * ROW + BAND_PADDING * 2
const bandTop = (index: number) =>
  phases.slice(0, index).reduce((top, phase) => top + bandHeight(phase) + BAND_GAP, HEADER)
const HEIGHT = bandTop(phases.length)

function LaneHeader({ lane, index }: { lane: Lane; index: number }) {
  const { name, logo, metal } = lane
  const box = metal ? `diagram-service diagram-${metal}` : "diagram-outside"
  return (
    <g transform={`translate(${laneX(index) - 78} 12)`}>
      <rect width="156" height="54" rx={metal ? 14 : 27} className={box} />
      {logo && (
        <foreignObject x="16" y="14" width="26" height="26">
          <Logo name={logo} className="size-6.5" />
        </foreignObject>
      )}
      <text x={logo ? 54 : 78} y="34" textAnchor={logo ? "start" : "middle"} className="diagram-title">
        {name}
      </text>
    </g>
  )
}

function Arrow({ message, y }: { message: Message; y: number }) {
  const { from, to, text, reply } = message
  const direction = Math.sign(to - from)
  return (
    <g>
      <circle cx={laneX(from)} cy={y} r={DOT} className="diagram-dot" />
      <path
        d={`M${laneX(from) + DOT * direction} ${y}H${laneX(to) - 5 * direction}`}
        strokeDasharray={reply ? "5 6" : undefined}
        markerEnd="url(#tip)"
        className="diagram-line"
      />
      <text x={(laneX(from) + laneX(to)) / 2} y={y - 12} textAnchor="middle" className="diagram-message">
        {text}
      </text>
    </g>
  )
}

function Band({ phase, index }: { phase: Phase; index: number }) {
  const top = bandTop(index)
  return (
    <g>
      <rect
        x={EDGE}
        y={top}
        width={WIDTH - EDGE * 2}
        height={bandHeight(phase)}
        rx="20"
        className="diagram-band"
      />
      {phase.title.map((line, row) => (
        <text key={line} x={EDGE + 22} y={top + 44 + row * 24} className="diagram-title">
          {line}
        </text>
      ))}
    </g>
  )
}

export function PlaySequence() {
  return (
    <Diagram label="What happens between /play and the first sound" width={WIDTH} height={HEIGHT}>
      {phases.map((phase, index) => (
        <Band key={phase.title.join(" ")} phase={phase} index={index} />
      ))}
      {lanes.map((lane, index) => (
        <path
          key={lane.name}
          d={`M${laneX(index)} 66V${HEIGHT - BAND_GAP}`}
          className={lane.metal ? `diagram-lane diagram-${lane.metal}` : "diagram-lane"}
        />
      ))}
      {lanes.map((lane, index) => (
        <LaneHeader key={lane.name} lane={lane} index={index} />
      ))}
      {phases.flatMap((phase, index) =>
        phase.messages.map((message, row) => (
          <Arrow key={message.text} message={message} y={bandTop(index) + BAND_PADDING + row * ROW + 40} />
        )),
      )}
    </Diagram>
  )
}
