import {
  Color,
  DirectionalLight,
  Group,
  type Material,
  MathUtils,
  Mesh,
  MeshStandardMaterial,
  NeutralToneMapping,
  PCFShadowMap,
  PerspectiveCamera,
  PMREMGenerator,
  Raycaster,
  Scene,
  SRGBColorSpace,
  Vector2,
  WebGLRenderer,
} from "three"
import { RoomEnvironment } from "three/examples/jsm/environments/RoomEnvironment.js"
import { director } from "./director"
import { type SceneName, storyAt, type View } from "./scenes"
import { headHalf, plates, shank, slotFloor } from "./shapes"

const { damp } = MathUtils
const IDLE_AFTER = 3000
const ACTIVE_INTERVAL = 0
const SMOOTH_FRAME = 1 / 60
const IDLE_INTERVAL = 1 / 31
const RECORD_SPEED = (33.3 / 60) * 2 * Math.PI
const TAP_SPIN = 26
const MAX_RATIO = 1.75
const MIN_RATIO = 0.6
const RATIO_STEP = 0.7
const PIXEL_BUDGET = 4_000_000
const SNAP = 1e6
const SETTLE_FRAMES = 30

const HALF_VIEW = Math.tan(MathUtils.degToRad(15))

type Extent = { width: number; height: number }

const extents: Record<SceneName, Extent> = {
  hero: { width: 3.1, height: 3.1 },
  story: { width: 4.5, height: 5.3 },
}

function readColor(token: string) {
  const color = new Color()
  const context = document.createElement("canvas").getContext("2d", { willReadFrequently: true })
  if (!context) return color
  context.fillStyle = getComputedStyle(document.documentElement).getPropertyValue(token)
  context.fillRect(0, 0, 1, 1)
  const [red, green, blue] = context.getImageData(0, 0, 1, 1).data
  return color.setRGB(red / 255, green / 255, blue / 255, SRGBColorSpace)
}

const hasGpu = () =>
  document.createElement("canvas").getContext("webgl2", { failIfMajorPerformanceCaveat: true }) !== null

export class Engine {
  private readonly renderer: WebGLRenderer
  private readonly camera = new PerspectiveCamera(30, 1, 0.5, 200)
  private readonly stage = new Scene()
  private readonly rig = new Group()
  private readonly bolt = new Group()
  private readonly plates: Mesh<ReturnType<typeof plates>[number], MeshStandardMaterial>[]
  private readonly metals = ["--nylon", "--brass", "--zinc"].map(readColor)
  private readonly cold = readColor("--steel")
  private readonly raycaster = new Raycaster()
  private readonly pointer = new Vector2()
  private readonly lean = new Vector2()
  private readonly gpu = hasGpu()
  private ratio = this.gpu ? Math.min(devicePixelRatio, MAX_RATIO) : MIN_RATIO
  private impulse = 0
  private squash = 0
  private spin = 0.35
  private clock = 0
  private touchedAt = -Infinity
  private slow = 0
  private slotTop = 0
  private left = 0
  private drawn = ""
  private unsettled = SETTLE_FRAMES
  interval = ACTIVE_INTERVAL

  constructor(private readonly options: { canvas: HTMLCanvasElement; still: boolean }) {
    this.renderer = new WebGLRenderer({
      canvas: options.canvas,
      alpha: true,
      antialias: this.gpu,
      preserveDrawingBuffer: options.still,
      powerPreference: "high-performance",
    })
    this.renderer.toneMapping = NeutralToneMapping
    this.renderer.shadowMap.enabled = true
    this.renderer.shadowMap.type = PCFShadowMap
    this.plates = this.buildPlates()
    this.buildBolt()
    this.light()
    this.rig.add(this.bolt, ...this.plates)
    this.stage.add(this.rig)
    this.resize()
  }

  private buildBolt() {
    const paint = new MeshStandardMaterial({ color: readColor("--bolt"), roughness: 0.55 })
    const oxide = new MeshStandardMaterial({ color: readColor("--steel"), roughness: 0.42, metalness: 0.6 })
    const half = headHalf()
    const other = new Mesh(half, paint)
    other.rotation.y = Math.PI
    this.bolt.add(new Mesh(half, paint), other, new Mesh(slotFloor(), oxide), new Mesh(shank(), oxide))
    this.bolt.traverse(castShadow)
  }

  private buildPlates() {
    return plates().map((geometry) => {
      const material = new MeshStandardMaterial({ color: this.cold, roughness: 0.68, metalness: 0.15 })
      const plate = new Mesh(geometry, material)
      castShadow(plate)
      return plate
    })
  }

  private light() {
    const generator = new PMREMGenerator(this.renderer)
    this.stage.environment = generator.fromScene(new RoomEnvironment(), 0.04).texture
    this.stage.environmentIntensity = 0.42
    generator.dispose()
    const key = new DirectionalLight(0xffffff, 1.55)
    key.position.set(-4, 8, 6)
    key.castShadow = true
    key.shadow.mapSize.setScalar(this.gpu ? 1024 : 512)
    key.shadow.radius = 5
    key.shadow.normalBias = 0.03
    Object.assign(key.shadow.camera, { left: -5, right: 5, top: 6, bottom: -6 })
    const rim = new DirectionalLight(readColor("--bolt"), 5)
    rim.position.set(6, -1, -3)
    const fill = new DirectionalLight(0xffffff, 1.1)
    fill.position.set(-6, -2, 4)
    this.stage.add(key, rim, fill)
  }

  async prepare() {
    await this.renderer.compileAsync(this.stage, this.camera)
    this.camera.position.z = 20
    this.renderer.render(this.stage, this.camera)
  }

  resize() {
    const { clientWidth, clientHeight, offsetLeft } = this.options.canvas
    this.left = offsetLeft
    const affordable = Math.sqrt(PIXEL_BUDGET / (clientWidth * clientHeight))
    this.renderer.setPixelRatio(Math.min(this.ratio, affordable))
    this.renderer.setSize(clientWidth, clientHeight, false)
    this.camera.aspect = clientWidth / clientHeight
    this.unsettled = SETTLE_FRAMES
  }

  point(x: number, y: number) {
    this.pointer.set((x / innerWidth) * 2 - 1, 1 - (y / innerHeight) * 2)
    this.touchedAt = this.clock
  }

  poke() {
    const { clientWidth } = this.options.canvas
    const x = (((this.pointer.x + 1) / 2) * innerWidth - this.left) / clientWidth
    this.raycaster.setFromCamera(new Vector2(x * 2 - 1, this.pointer.y), this.camera)
    if (this.frozen || !this.raycaster.intersectObject(this.bolt).length) return
    this.impulse += TAP_SPIN
    this.squash = 1
  }

  frame(delta: number, view: View) {
    if (this.frozen && !this.changed(view)) return
    this.watchSpeed(delta)
    this.advance(delta, view)
    this.renderer.render(this.stage, this.camera)
  }

  private get frozen() {
    return this.options.still || director.paused
  }

  private changed({ name, progress, slot }: View) {
    const key = [name, progress.toFixed(3), slot.y.toFixed(), slot.width.toFixed()].join()
    if (key !== this.drawn) this.unsettled = SETTLE_FRAMES
    this.drawn = key
    this.unsettled = Math.max(this.unsettled - 1, 0)
    return this.unsettled > 0
  }

  private advance(delta: number, view: View) {
    const step = this.frozen ? 0 : Math.min(delta, 0.05)
    this.clock += delta * 1000
    if (view.slot.y !== this.slotTop) this.touchedAt = this.clock
    this.slotTop = view.slot.y
    this.interval = this.clock - this.touchedAt > IDLE_AFTER ? IDLE_INTERVAL : ACTIVE_INTERVAL
    this.followPointer(step)
    this.fitInto(view.slot, extents[view.name])
    if (view.name === "hero") this.showHero(step)
    else this.showStory(view.progress)
  }

  private followPointer(step: number) {
    const lambda = this.options.still ? SNAP : 5
    this.lean.x = damp(this.lean.x, this.options.still ? 0 : this.pointer.x, lambda, step)
    this.lean.y = damp(this.lean.y, this.options.still ? 0 : this.pointer.y, lambda, step)
    this.impulse = damp(this.impulse, 0, 1.7, step)
    this.squash = damp(this.squash, 0, 7, step)
  }

  private fitInto(slot: DOMRect, extent: Extent) {
    const { clientWidth: width, clientHeight: height } = this.options.canvas
    const pixelsPerUnit = Math.max(Math.min(slot.width / extent.width, slot.height / extent.height), 1)
    const x = width / 2 - (slot.x - this.left + slot.width / 2)
    const y = height / 2 - (slot.y + slot.height / 2)
    this.camera.position.set(0, 0, height / (2 * HALF_VIEW * pixelsPerUnit))
    this.camera.setViewOffset(width, height, x, y, width, height)
  }

  private showHero(step: number) {
    this.spin -= (RECORD_SPEED * 0.3 + this.impulse) * step
    for (const plate of this.plates) plate.visible = false
    this.rig.rotation.set(0.98 - this.lean.y * 0.28, this.lean.x * 0.12, 0.5 - this.lean.x * 0.24)
    this.rig.position.set(-0.17, 0.2 + Math.sin(this.clock / 1400) * 0.05, 0)
    this.bolt.position.y = 0
    this.bolt.rotation.y = this.spin
    this.bolt.scale.set(1 + this.squash * 0.06, 1 - this.squash * 0.14, 1 + this.squash * 0.06)
  }

  private showStory(progress: number) {
    const story = storyAt(progress)
    this.rig.rotation.set(0.42 - this.lean.y * 0.06, -0.5 + this.lean.x * 0.14, 0)
    this.rig.position.set(0, 0.5, 0)
    this.bolt.scale.setScalar(1)
    this.bolt.position.y = story.height
    this.bolt.rotation.y = story.turn + 0.3
    this.plates.forEach((plate, index) => {
      plate.visible = true
      plate.position.y = story.plate(index)
      plate.material.color.lerpColors(this.cold, this.metals[index], story.lit(index))
    })
  }

  private watchSpeed(delta: number) {
    const late = delta > Math.max(this.interval, SMOOTH_FRAME) + 0.009
    this.slow = damp(this.slow, late ? 1 : 0, 1.2, Math.min(delta, 0.2))
    if (this.slow < 0.7 || this.ratio <= MIN_RATIO) return
    this.slow = 0
    this.ratio = Math.max(MIN_RATIO, this.ratio * RATIO_STEP)
    this.resize()
  }

  dispose() {
    this.stage.environment?.dispose()
    this.stage.traverse((node) => {
      if (!(node instanceof Mesh)) return
      node.geometry.dispose()
      ;(node.material as Material).dispose()
    })
    this.renderer.dispose()
  }
}

function castShadow(node: { castShadow: boolean; receiveShadow: boolean }) {
  node.castShadow = true
  node.receiveShadow = true
}
