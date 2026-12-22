import { source } from "../source"

export type Art = "bolt" | "gateway" | "engine" | "resolver" | "stack" | "cli"
type Preview = { path: string[]; title: string; description: string; art: Art; branded: boolean }

const artFor: Record<string, Art> = {
  docker: "stack",
  architecture: "stack",
  "wire-protocol": "stack",
  gateway: "gateway",
  commands: "gateway",
  "owner-tools": "gateway",
  engine: "engine",
  resolver: "resolver",
  "ip-rotation": "resolver",
  cli: "cli",
  operations: "cli",
  configuration: "cli",
}

export const homePreview: Preview = {
  path: ["home.png"],
  title: "Bolt",
  description: "The Discord music bot you run yourself",
  art: "bolt",
  branded: false,
}

export const docsPreviewPath = (slugs: string[]) => ["docs", `${slugs.join("-") || "index"}.png`]

export const previews = (): Preview[] => [
  homePreview,
  ...source.getPages().map(({ slugs, data }) => ({
    path: docsPreviewPath(slugs),
    title: data.title,
    description: data.description ?? "",
    art: artFor[slugs[0]] ?? "bolt",
    branded: true,
  })),
]
