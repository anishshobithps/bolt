import { ArrowRightIcon } from "@phosphor-icons/react/ssr"
import Link from "next/link"
import { Headline } from "@/components/brand/headline"
import { Mark } from "@/components/brand/mark"
import { site } from "@/lib/site"
import { PauseButton } from "./pause-button"
import { lead, primaryButton, secondaryButton } from "./styles"

export function Hero() {
  return (
    <section data-tone="oxide" data-scene="hero" className="relative -mt-18">
      <div className="gutter grid min-h-svh grid-rows-[minmax(11rem,1fr)_auto] gap-5 pt-24 pb-6 sm:grid-cols-[minmax(0,11fr)_minmax(0,10fr)] sm:grid-rows-none sm:items-center sm:gap-8 md:pb-10">
        <div data-slot-3d="" className="relative h-full sm:order-last">
          <Mark className="poster absolute inset-[15%] size-[70%] rotate-12 text-bolt" />
        </div>
        <div>
          <Headline
            as="h1"
            text="Good sound, bolted down"
            className="max-w-[9.5ch] text-[clamp(3rem,15.2vw,5.5rem)] sm:text-[clamp(3rem,8.4vw,8.5rem)]"
          />
          <p className={`${lead} mt-5 md:mt-8`}>
            Run your own music bot for Discord, ask it for a song, and hear it play in your voice channel.
          </p>
          <div className="mt-6 flex flex-wrap gap-3 max-sm:*:flex-1 md:mt-10">
            <Link href="/docs/getting-started" className={primaryButton}>
              Set it up
              <ArrowRightIcon weight="bold" className="size-5 rtl:-scale-x-100" />
            </Link>
            <a href={site.repository} className={secondaryButton}>
              See the code
            </a>
          </div>
          <div className="mt-3 md:mt-4">
            <PauseButton />
          </div>
        </div>
      </div>
    </section>
  )
}
