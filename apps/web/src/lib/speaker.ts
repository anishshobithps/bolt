import { headroom, type Preset, presets } from "./equalizer"
import { songById } from "./songs"
import { renderSong } from "./synth"

const MASTER = 0.32
const RAMP = 0.03

type Sound = { song: string; playing: boolean; volume: number; preset: Preset }

export class Speaker {
  private readonly context = new AudioContext()
  private readonly input = new GainNode(this.context)
  private readonly output = new GainNode(this.context, { gain: 0 })
  private readonly loops = new Map<string, Promise<AudioBuffer>>()
  private filters: BiquadFilterNode[] = []
  private source?: AudioBufferSourceNode
  private song = ""
  private preset?: Preset

  constructor() {
    this.output.connect(new DynamicsCompressorNode(this.context)).connect(this.context.destination)
  }

  async play({ song, playing, volume, preset }: Sound) {
    if (preset !== this.preset) this.equalize(preset)
    this.output.gain.setTargetAtTime(playing ? (MASTER * volume) / 100 : 0, this.context.currentTime, RAMP)
    if (!playing) return
    await this.context.resume()
    if (song !== this.song) await this.load(song)
  }

  private equalize(preset: Preset) {
    const { bands } = presets[preset]
    this.preset = preset
    for (const node of [this.input, ...this.filters]) node.disconnect()
    this.filters = bands.map(
      ({ shape, frequency, gain }) =>
        new BiquadFilterNode(this.context, {
          type: shape,
          frequency,
          gain,
          Q: shape === "peaking" ? Math.SQRT1_2 : 1,
        }),
    )
    this.input.gain.value = headroom(bands)
    const last = this.filters.reduce<AudioNode>((from, filter) => from.connect(filter), this.input)
    last.connect(this.output)
  }

  private async load(song: string) {
    this.song = song
    const loop = this.loops.get(song) ?? renderSong(songById(song))
    this.loops.set(song, loop)
    const buffer = await loop
    if (song !== this.song) return
    this.source?.stop()
    this.source = new AudioBufferSourceNode(this.context, { buffer, loop: true })
    this.source.connect(this.input)
    this.source.start()
  }

  close() {
    this.source?.stop()
    void this.context.close()
  }
}
