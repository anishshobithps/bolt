export type CommandName = "play" | "skip" | "loop" | "shuffle" | "filters" | "crossfade"

export const commands: { name: CommandName; usage: string; text: string }[] = [
  { name: "play", usage: "play", text: "Type a song and hear it start" },
  { name: "skip", usage: "skip", text: "Jump straight to the next song" },
  { name: "loop", usage: "loop", text: "Keep a song or the whole queue going round" },
  { name: "shuffle", usage: "queue shuffle", text: "Mix up what's coming next" },
  { name: "filters", usage: "sound filters", text: "Add bass or bring the voice forward" },
  { name: "crossfade", usage: "sound crossfade", text: "Let one song melt into the next" },
]
