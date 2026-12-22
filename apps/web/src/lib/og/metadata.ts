import type { Metadata } from "next"
import { CARD } from "./size"

const release = process.env.VERCEL_GIT_COMMIT_SHA?.slice(0, 7)
const freshness = release ? `?v=${release}` : ""

type Shared = { title: string; description: string; url: string; image: string[] }

export function previewMetadata({ title, description, url, image }: Shared): Metadata {
  const picture = {
    url: `/og/${image.join("/")}${freshness}`,
    ...CARD,
    alt: `${title}, beside a vermilion hex bolt`,
  }
  return {
    title,
    description,
    alternates: { canonical: url },
    openGraph: { type: "website", siteName: "Bolt", title, description, url, images: [picture] },
    twitter: { card: "summary_large_image", title, description, images: [picture] },
  }
}
