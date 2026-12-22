import type { MetadataRoute } from "next"
import { site } from "@/lib/site"

const icon = (size: number) => ({
  src: `/brand/app-${size}.png`,
  sizes: `${size}x${size}`,
  type: "image/png",
  purpose: "maskable" as const,
})

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: "Bolt",
    description: site.description,
    start_url: "/",
    display: "browser",
    background_color: "#0f0e0e",
    theme_color: "#0f0e0e",
    icons: [icon(192), icon(512)],
  }
}
