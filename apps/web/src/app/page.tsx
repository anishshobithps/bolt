import type { Metadata } from "next"
import { Ask } from "@/components/home/ask"
import { Commands } from "@/components/home/commands"
import { Hero } from "@/components/home/hero"
import { Install } from "@/components/home/install"
import { Loose } from "@/components/home/loose"
import { Rod } from "@/components/home/rod"
import { SiteFooter } from "@/components/home/site-footer"
import { SiteHeader } from "@/components/home/site-header"
import { Sound } from "@/components/home/sound"
import { Story } from "@/components/home/story"
import { Untouched } from "@/components/home/untouched"
import { Experience } from "@/components/signature/experience"
import { previewMetadata } from "@/lib/og/metadata"
import { homePreview } from "@/lib/og/pages"
import { site } from "@/lib/site"

const title = "Bolt, a Discord music bot you run yourself"

export const metadata: Metadata = {
  ...previewMetadata({ title, description: site.description, url: "/", image: homePreview.path }),
  title: { absolute: title },
}

export default function Home() {
  return (
    <Experience>
      <Sound />
      <SiteHeader />
      <main data-always-dark="">
        <Hero />
        <Ask />
        <Rod />
        <Untouched />
        <Story />
        <Rod />
        <Loose />
        <Commands />
        <Rod />
        <Install />
      </main>
      <SiteFooter />
    </Experience>
  )
}
