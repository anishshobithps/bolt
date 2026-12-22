import type { Song } from "./songs"

const RATE = 44_100
const BARS = 4
const STEPS = 16

type Note = { at: number; length: number; frequency: number; level: number }

const toFrequency = (note: number) => 440 * 2 ** ((note - 69) / 12)

function envelope(context: BaseAudioContext, { at, length, level }: Omit<Note, "frequency">, attack = 0.005) {
  const gain = context.createGain()
  gain.gain.setValueAtTime(0, at)
  gain.gain.linearRampToValueAtTime(level, at + attack)
  gain.gain.exponentialRampToValueAtTime(0.0001, at + length)
  return gain
}

function tone(context: BaseAudioContext, note: Note, type: OscillatorType, cutoff: number, attack?: number) {
  const oscillator = new OscillatorNode(context, { type, frequency: note.frequency })
  const filter = new BiquadFilterNode(context, { type: "lowpass", frequency: cutoff })
  oscillator
    .connect(filter)
    .connect(envelope(context, note, attack))
    .connect(context.destination)
  oscillator.start(note.at)
  oscillator.stop(note.at + note.length)
}

function kick(context: BaseAudioContext, at: number) {
  const oscillator = new OscillatorNode(context, { frequency: 140 })
  oscillator.frequency.setValueAtTime(140, at)
  oscillator.frequency.exponentialRampToValueAtTime(46, at + 0.11)
  oscillator.connect(envelope(context, { at, length: 0.32, level: 0.75 }, 0.002)).connect(context.destination)
  oscillator.start(at)
  oscillator.stop(at + 0.32)
}

function noise(context: BaseAudioContext) {
  const buffer = context.createBuffer(1, RATE / 4, RATE)
  const samples = buffer.getChannelData(0)
  for (let index = 0; index < samples.length; index++) samples[index] = Math.random() * 2 - 1
  return buffer
}

function hat(context: BaseAudioContext, buffer: AudioBuffer, at: number) {
  const source = new AudioBufferSourceNode(context, { buffer })
  const filter = new BiquadFilterNode(context, { type: "highpass", frequency: 7500 })
  source
    .connect(filter)
    .connect(envelope(context, { at, length: 0.07, level: 0.16 }, 0.001))
    .connect(context.destination)
  source.start(at)
}

const hits = (pattern: string) => [...pattern].flatMap((mark, step) => (mark === "x" ? [step] : []))

function playBar(context: BaseAudioContext, song: Song, bar: number, step: number, hiss: AudioBuffer) {
  const start = bar * STEPS * step
  for (const hit of hits(song.kick)) kick(context, start + hit * step)
  for (const hit of hits(song.hat)) hat(context, hiss, start + hit * step)
  for (const beat of [0, 3, 6, 10, 12]) {
    const frequency = toFrequency(song.root + song.bass[bar] - (song.bass[bar] > 7 ? 12 : 0))
    tone(context, { at: start + beat * step, length: step * 2.4, frequency, level: 0.34 }, "sawtooth", 420)
  }
  for (const note of song.chords[bar]) {
    const frequency = toFrequency(song.root + note)
    tone(context, { at: start, length: step * STEPS, frequency, level: 0.07 }, "triangle", 1800, 0.06)
    tone(context, { at: start + step * 6, length: step * 3, frequency, level: 0.05 }, "square", 1300)
  }
  song.lead.forEach((note, index) => {
    if (note === null || (bar % 2 === 1 && index > 8)) return
    const frequency = toFrequency(song.root + note)
    tone(context, { at: start + index * step, length: step * 2.6, frequency, level: 0.09 }, "square", 3200)
  })
}

export async function renderSong(song: Song) {
  const step = 60 / song.tempo / 4
  const context = new OfflineAudioContext(1, Math.round(step * STEPS * BARS * RATE), RATE)
  const hiss = noise(context)
  for (let bar = 0; bar < BARS; bar++) playBar(context, song, bar, step, hiss)
  return context.startRendering()
}
