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

export const metadata: Metadata = { alternates: { canonical: "/" } }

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
