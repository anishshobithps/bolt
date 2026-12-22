export type Song = {
  id: string
  title: string
  artist: string
  seconds: number
  tempo: number
  root: number
  chords: number[][]
  bass: number[]
  kick: string
  hat: string
  lead: (number | null)[]
}

export const songs: Song[] = [
  {
    id: "loose-screws",
    title: "Loose Screws",
    artist: "The Washers",
    seconds: 194,
    tempo: 112,
    root: 45,
    chords: [
      [12, 15, 19],
      [8, 12, 15],
      [3, 7, 10],
      [10, 14, 17],
    ],
    bass: [0, 8, 3, 10],
    kick: "x...x...x...x.x.",
    hat: "..x...x...x...xx",
    lead: [24, null, null, 27, null, 22, null, null, 24, null, 19, null, null, 22, null, null],
  },
  {
    id: "thread-count",
    title: "Thread Count",
    artist: "Nylon Insert",
    seconds: 227,
    tempo: 84,
    root: 41,
    chords: [
      [12, 16, 19, 23],
      [9, 12, 16, 19],
      [5, 9, 12, 16],
      [7, 11, 14, 17],
    ],
    bass: [0, 9, 5, 7],
    kick: "x.....x.x.......",
    hat: "..x.x.x...x.x.x.",
    lead: [null, null, 28, null, null, 26, null, 23, null, null, null, 24, null, null, null, null],
  },
  {
    id: "torque-of-the-town",
    title: "Torque of the Town",
    artist: "Allen & the Keys",
    seconds: 168,
    tempo: 126,
    root: 43,
    chords: [
      [12, 15, 19, 22],
      [12, 15, 19, 22],
      [5, 8, 12, 15],
      [7, 10, 14, 17],
    ],
    bass: [0, 0, 5, 7],
    kick: "x...x...x...x...",
    hat: "..x...x...x...x.",
    lead: [24, null, 24, null, 22, null, null, 19, null, 22, null, null, 24, null, null, 27],
  },
]

export const songById = (id: string) => songs.find((song) => song.id === id) ?? songs[0]
