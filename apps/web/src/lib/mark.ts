type Point = readonly [number, number]

const CENTER = 50
const HEAD_RADIUS = 50
const HEAD_ROUNDING = 8
const SLOT_WIDTH = 12
const SMALL_SLOT_WIDTH = 17
const SLOT_REACH = 12
const SLOT_ROUNDING = 1.2
const LEG_SLOPE = Math.tan(Math.PI / 6)

const legTop = (y: number): Point => [CENTER - SLOT_REACH + (CENTER - y) * LEG_SLOPE, y]

const slotSpine: Point[] = [
  legTop(-30),
  [CENTER - SLOT_REACH, CENTER],
  [CENTER + SLOT_REACH, CENTER],
  [2 * CENTER - legTop(-30)[0], 130],
]

function corner(index: number): Point {
  const angle = (index * 60 - 90) * (Math.PI / 180)
  return [CENTER + HEAD_RADIUS * Math.cos(angle), CENTER + HEAD_RADIUS * Math.sin(angle)]
}

function normal([ax, ay]: Point, [bx, by]: Point): Point {
  const length = Math.hypot(bx - ax, by - ay)
  return [-(by - ay) / length, (bx - ax) / length]
}

function offset(spine: Point[], distance: number): Point[] {
  return spine.map(([x, y], index) => {
    const before = normal(spine[Math.max(index - 1, 0)], spine[Math.max(index, 1)])
    const after = normal(
      spine[Math.min(index, spine.length - 2)],
      spine[Math.min(index + 1, spine.length - 1)],
    )
    const miter: Point = [before[0] + after[0], before[1] + after[1]]
    const scale = (2 * distance) / (miter[0] ** 2 + miter[1] ** 2)
    return [x + miter[0] * scale, y + miter[1] * scale]
  })
}

function cross([ax, ay]: Point, [bx, by]: Point, [cx, cy]: Point, [dx, dy]: Point): Point {
  const run = (ax - bx) * (cy - dy) - (ay - by) * (cx - dx)
  const t = ((ax - cx) * (cy - dy) - (ay - cy) * (cx - dx)) / run
  return [ax + t * (bx - ax), ay + t * (by - ay)]
}

type Corner = { at: Point; radius: number }

function halfCorners(slotWidth: number): Corner[] {
  const [top, elbow, tip, bottom] = offset(slotSpine, slotWidth / 2)
  const slot = (at: Point) => ({ at, radius: SLOT_ROUNDING })
  const head = (index: number) => ({ at: corner(index), radius: HEAD_ROUNDING })
  return [
    slot(cross(top, elbow, corner(0), corner(1))),
    slot(elbow),
    slot(tip),
    slot(cross(tip, bottom, corner(3), corner(4))),
    head(4),
    head(5),
    head(0),
  ]
}

function toward([ax, ay]: Point, [bx, by]: Point, distance: number): Point {
  const length = Math.hypot(bx - ax, by - ay)
  const share = Math.min(distance / length, 0.5)
  return [ax + (bx - ax) * share, ay + (by - ay) * share]
}

export type Curve = { from: Point; control: Point; to: Point }

function rounded(corners: Corner[]): Curve[] {
  return corners.map(({ at, radius }, index) => ({
    from: toward(at, corners[(index + corners.length - 1) % corners.length].at, radius),
    control: at,
    to: toward(at, corners[(index + 1) % corners.length].at, radius),
  }))
}

const pair = ([x, y]: Point) => `${x.toFixed(2)} ${y.toFixed(2)}`

function toPath(curves: Curve[]) {
  const steps = curves.map(
    ({ from, control, to }, index) => `${index ? "L" : "M"}${pair(from)}Q${pair(control)} ${pair(to)}`,
  )
  return `${steps.join("")}Z`
}

export const headCurves = rounded(
  Array.from({ length: 6 }, (_, index) => ({ at: corner(index), radius: HEAD_ROUNDING })),
)
export const halfCurves = rounded(halfCorners(SLOT_WIDTH))

export const headPath = toPath(headCurves)
export const halfPath = toPath(halfCurves)
export const smallHalfPath = toPath(rounded(halfCorners(SMALL_SLOT_WIDTH)))
export const otherHalf = `rotate(180 ${CENTER} ${CENTER})`
export const letterFit = { size: 0.66, lift: 0.249, before: 0.02, after: 0.035 }
