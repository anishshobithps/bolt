import { BufferGeometry, ExtrudeGeometry, Float32BufferAttribute, Path, Shape } from "three"
import type { Curve } from "@/lib/mark"
import { halfCurves, headCurves } from "@/lib/mark"
import { smoothstep } from "@/lib/math"

export const PITCH = 0.3
export const SHANK = 3
const SHANK_RADIUS = 0.42
const THREAD_DEPTH = 0.1
const TAPER = 0.34
const AROUND = 56
const RINGS = 150
const SLOT_FLOOR = 0.3
const HEAD_HEIGHT = 0.58
const BEVEL = 0.05
const HOLE_RADIUS = 0.56

const unit = ([x, y]: readonly [number, number]) => [(x - 50) / 50, (50 - y) / 50] as const

function outline(curves: Curve[]) {
  const shape = new Shape()
  curves.forEach(({ from, control, to }, index) => {
    if (index) shape.lineTo(...unit(from))
    else shape.moveTo(...unit(from))
    shape.quadraticCurveTo(...unit(control), ...unit(to))
  })
  shape.closePath()
  return shape
}

function extrudeUp(shape: Shape, depth: number, bevel = BEVEL) {
  const geometry = new ExtrudeGeometry(shape, {
    depth: depth - bevel,
    bevelSize: bevel,
    bevelOffset: -bevel,
    bevelThickness: bevel,
    bevelSegments: 4,
    curveSegments: 10,
  })
  return geometry.rotateX(-Math.PI / 2)
}

export const headHalf = () => extrudeUp(outline(halfCurves), HEAD_HEIGHT)
export const slotFloor = () => extrudeUp(outline(headCurves), SLOT_FLOOR).scale(0.985, 1, 0.985)

const ridge = (phase: number) => Math.abs((((phase % 1) + 1) % 1) * 2 - 1)

function threadRadius(depth: number, angle: number) {
  const crest = smoothstep(ridge(-depth / PITCH - angle / (2 * Math.PI)), 0.12, 0.88)
  const tip = 1 - 0.42 * smoothstep(depth, SHANK - TAPER, SHANK)
  return (SHANK_RADIUS + THREAD_DEPTH * crest) * tip
}

function shankPositions() {
  const positions: number[] = []
  for (let ring = 0; ring <= RINGS; ring++) {
    const depth = (ring / RINGS) * SHANK
    for (let side = 0; side < AROUND; side++) {
      const angle = (side / AROUND) * 2 * Math.PI
      const radius = threadRadius(depth, angle)
      positions.push(radius * Math.sin(angle), -depth, radius * Math.cos(angle))
    }
  }
  return [...positions, 0, -SHANK, 0]
}

function shankIndex() {
  const index: number[] = []
  const at = (ring: number, side: number) => ring * AROUND + (side % AROUND)
  for (let side = 0; side < AROUND; side++) {
    for (let ring = 0; ring < RINGS; ring++) {
      const [a, b] = [at(ring, side), at(ring, side + 1)]
      const [c, d] = [at(ring + 1, side), at(ring + 1, side + 1)]
      index.push(a, c, b, b, c, d)
    }
    index.push(at(RINGS, side), (RINGS + 1) * AROUND, at(RINGS, side + 1))
  }
  return index
}

export function shank() {
  const geometry = new BufferGeometry()
  geometry.setAttribute("position", new Float32BufferAttribute(shankPositions(), 3))
  geometry.setIndex(shankIndex())
  geometry.computeVertexNormals()
  return geometry
}

function withHole(shape: Shape) {
  shape.holes.push(new Path().absarc(0, 0, HOLE_RADIUS, 0, 2 * Math.PI, true))
  return shape
}

function squarePlate() {
  const [half, corner] = [1.55, 0.42]
  const shape = new Shape()
  shape.moveTo(-half + corner, -half)
  shape.lineTo(half - corner, -half).quadraticCurveTo(half, -half, half, -half + corner)
  shape.lineTo(half, half - corner).quadraticCurveTo(half, half, half - corner, half)
  shape.lineTo(-half + corner, half).quadraticCurveTo(-half, half, -half, half - corner)
  shape.lineTo(-half, -half + corner).quadraticCurveTo(-half, -half, -half + corner, -half)
  return shape
}

const discPlate = () => new Shape().absarc(0, 0, 1.75, 0, 2 * Math.PI, false) as Shape

function gearPlate() {
  const teeth = 12
  const shape = new Shape()
  for (let step = 0; step <= teeth * 4; step++) {
    const angle = (step / (teeth * 4)) * 2 * Math.PI
    const radius = step % 4 < 2 ? 1.78 : 1.52
    const [x, y] = [radius * Math.cos(angle), radius * Math.sin(angle)]
    if (step) shape.lineTo(x, y)
    else shape.moveTo(x, y)
  }
  return shape
}

export const PLATE_HEIGHT = 0.36

export const plates = () =>
  [squarePlate(), discPlate(), gearPlate()].map((shape) => {
    const geometry = new ExtrudeGeometry(withHole(shape), {
      depth: PLATE_HEIGHT - 0.1,
      bevelSize: 0.05,
      bevelOffset: -0.05,
      bevelThickness: 0.05,
      bevelSegments: 3,
      curveSegments: 48,
    })
    return geometry.rotateX(-Math.PI / 2).translate(0, 0.05 - PLATE_HEIGHT, 0)
  })
