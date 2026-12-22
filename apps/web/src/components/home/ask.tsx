import { Grooves } from "@/components/brand/grooves"
import { Headline } from "@/components/brand/headline"
import { PlayerCard } from "./player-card"
import { SongRequest } from "./song-request"
import { lead, sectionSpace, sectionTitle } from "./styles"

export function Ask() {
  return (
    <section data-tone="graphite" className={`gutter relative isolate overflow-hidden ${sectionSpace}`}>
      <Grooves className="-z-10 -top-[30vw] -end-[38vw] w-[110vw] max-md:-end-[90vw] max-md:w-[200vw]" />
      <Headline text="Ask for a song" className={sectionTitle} />
      <p className={`${lead} mt-6`}>
        Type a name or paste a link, and Bolt joins your voice channel with a player like this one. The
        buttons here work, so turn your speakers up.
      </p>
      <div data-rise="" className="mt-10 grid items-start gap-4 md:mt-12 lg:grid-cols-[5fr_7fr] lg:gap-6">
        <SongRequest />
        <PlayerCard />
      </div>
    </section>
  )
}
