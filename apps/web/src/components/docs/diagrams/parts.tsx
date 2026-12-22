import type { ReactNode } from "react"
import { Logo, type LogoName } from "@/components/brand/logos"

export type Metal = "nylon" | "brass" | "zinc"

type FrameProps = { label: string; width: number; height: number; children: ReactNode }

export function Diagram({ label, width, height, children }: FrameProps) {
  return (
    <section aria-label={label} tabIndex={0} className="diagram">
      <svg viewBox={`0 0 ${width} ${height}`} role="img" aria-label={label}>
        <defs>
          <marker
            id="tip"
            viewBox="0 0 10 10"
            refX="8.5"
            refY="5"
            markerWidth="8"
            markerHeight="8"
            orient="auto-start-reverse"
          >
            <path d="M1 1.5 8.5 5 1 8.5" className="diagram-tip" />
          </marker>
        </defs>
        {children}
      </svg>
    </section>
  )
}

type LineProps = { d: string; both?: boolean; plain?: boolean; dashed?: boolean }

export function Line({ d, both, plain, dashed }: LineProps) {
  return (
    <path
      d={d}
      className="diagram-line"
      strokeDasharray={dashed ? "5 6" : undefined}
      markerEnd={plain ? undefined : "url(#tip)"}
      markerStart={both ? "url(#tip)" : undefined}
    />
  )
}

type LabelProps = { x: number; y: number; children: ReactNode; anchor?: "start" | "middle" | "end" }

export function Label({ x, y, children, anchor = "middle" }: LabelProps) {
  return (
    <text x={x} y={y} textAnchor={anchor} className="diagram-label">
      {children}
    </text>
  )
}

type BoxProps = { x: number; y: number; width?: number; height?: number; title: string; note?: string }

export function Outside({ x, y, width = 170, height = 72, title, note }: BoxProps) {
  return (
    <g transform={`translate(${x - width / 2} ${y - height / 2})`}>
      <rect width={width} height={height} rx={height / 2} className="diagram-outside" />
      <text x={width / 2} y={height / 2 + (note ? -3 : 5)} textAnchor="middle" className="diagram-title">
        {title}
      </text>
      {note && (
        <text x={width / 2} y={height / 2 + 17} textAnchor="middle" className="diagram-label">
          {note}
        </text>
      )}
    </g>
  )
}

export function Service({
  x,
  y,
  width = 230,
  height = 92,
  title,
  note,
  logo,
  metal,
}: BoxProps & { logo: LogoName; metal: Metal }) {
  return (
    <g transform={`translate(${x - width / 2} ${y - height / 2})`}>
      <rect width={width} height={height} rx="16" className={`diagram-service diagram-${metal}`} />
      <foreignObject x="18" y={height / 2 - 16} width="32" height="32">
        <Logo name={logo} className="size-8" />
      </foreignObject>
      <text x="64" y={height / 2 - 4} className="diagram-title">
        {title}
      </text>
      <text x="64" y={height / 2 + 17} className="diagram-label">
        {note}
      </text>
    </g>
  )
}

export function Step({ x, y, width = 160, height = 84, title, note }: BoxProps) {
  return (
    <g transform={`translate(${x - width / 2} ${y - height / 2})`}>
      <rect width={width} height={height} rx="16" className="diagram-step" />
      <text x={width / 2} y={height / 2 - 4} textAnchor="middle" className="diagram-title">
        {title}
      </text>
      <text x={width / 2} y={height / 2 + 17} textAnchor="middle" className="diagram-label">
        {note}
      </text>
    </g>
  )
}
