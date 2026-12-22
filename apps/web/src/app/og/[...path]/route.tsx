import { readFile } from "node:fs/promises"
import { join } from "node:path"
import { notFound } from "next/navigation"
import { ImageResponse } from "takumi-js/response"
import { Card } from "@/lib/og/card"
import { type Art, previews } from "@/lib/og/pages"
import { CARD } from "@/lib/og/size"

export const dynamic = "force-static"
export const dynamicParams = false

export const generateStaticParams = () => previews().map(({ path }) => ({ path }))

const asset = (...parts: string[]) => readFile(join(process.cwd(), "src/assets", ...parts))

const loadFonts = async () => [
  { name: "Anybody", weight: 800, data: await asset("fonts", "anybody-heading.ttf") },
  { name: "Atkinson", weight: 500, data: await asset("fonts", "atkinson-text.ttf") },
]

const artSource = async (art: Art) =>
  `data:image/png;base64,${(await asset("og", `${art}.png`)).toString("base64")}`

type RouteProps = { params: Promise<{ path: string[] }> }

export async function GET(_request: Request, { params }: RouteProps) {
  const path = (await params).path.join("/")
  const preview = previews().find((candidate) => candidate.path.join("/") === path)
  if (!preview) notFound()
  const { title, description, art, branded } = preview
  return new ImageResponse(
    <Card title={title} description={description} art={await artSource(art)} branded={branded} />,
    {
      ...CARD,
      format: "png",
      fonts: await loadFonts(),
    },
  )
}
