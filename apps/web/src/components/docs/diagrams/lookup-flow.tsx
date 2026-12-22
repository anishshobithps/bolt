import { Diagram, Label, Line, Step } from "./parts"

const steps = [
  { title: "Request", note: "a search or a link" },
  { title: "Memory", note: "in this replica" },
  { title: "Shared lookup", note: "one per key" },
  { title: "Redis", note: "shared by all" },
  { title: "Sources", note: "youtube, ytdlp" },
]

const GAP = 200
const START = 96
const ROW = 84
const REPLY = 244
const stepX = (index: number) => START + index * GAP
const answers = [
  { step: 1, label: "hit" },
  { step: 3, label: "hit" },
  { step: 4, label: "found" },
]

export function LookupFlow() {
  return (
    <Diagram label="How the resolver answers a request" width={stepX(4) + START} height={300}>
      {steps.map((step, index) => (
        <g key={step.title}>
          {index > 0 && <Line d={`M${stepX(index - 1) + 84} ${ROW}H${stepX(index) - 84}`} />}
          <Step x={stepX(index)} y={ROW} {...step} />
        </g>
      ))}
      {answers.map(({ step, label }) => (
        <g key={step}>
          <Line d={`M${stepX(step)} 130V${REPLY - 30}`} />
          <Label x={stepX(step) + 14} y={176} anchor="start">
            {label}
          </Label>
        </g>
      ))}
      <rect
        x={stepX(1) - 80}
        y={REPLY - 26}
        width={GAP * 3 + 160}
        height="52"
        rx="16"
        className="diagram-reply"
      />
      <text x={stepX(2.5)} y={REPLY + 6} textAnchor="middle" className="diagram-title">
        Reply
      </text>
    </Diagram>
  )
}
