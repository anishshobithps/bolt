import { Grooves } from "@/components/brand/grooves"
import { Headline } from "@/components/brand/headline"
import { Mark } from "@/components/brand/mark"
import { lead, sectionSpace } from "./styles"

const troubles = [
  {
    trouble: "Part of Bolt crashes",
    answer: "If you keep a spare running, it takes over and the song carries on from the same spot.",
  },
  {
    trouble: "The song finder stops answering",
    answer: "Your queue stays put while Bolt tries again every 3 seconds.",
  },
  {
    trouble: "A song won't load",
    answer: "Bolt skips it and plays the next one, so it never gets stuck.",
  },
  {
    trouble: "Saving stops working",
    answer: "The music keeps going while Bolt holds on to your changes and saves them when it can.",
  },
  {
    trouble: "Someone outside the channel hits skip",
    answer: "Nothing happens, because only the people listening can control the music.",
  },
  {
    trouble: "You restart the bot",
    answer: "With saving turned on, every queue comes back.",
  },
]

export function Loose() {
  return (
    <section data-tone="graphite" className={`gutter relative isolate overflow-clip ${sectionSpace}`}>
      <Grooves className="-start-[46vw] -bottom-[40vw] -z-10 w-[105vw] max-md:w-[210vw]" />
      <div className="grid gap-10 lg:grid-cols-[6fr_7fr] lg:gap-16">
        <div className="self-start lg:sticky lg:top-28">
          <Headline
            text="When something works loose"
            className="max-w-[10ch] text-[clamp(2.9rem,13vw,4.5rem)] lg:text-[clamp(3.25rem,5.4vw,5.5rem)]"
          />
          <p className={`${lead} mt-5`}>
            Things break, usually mid-chorus, so keep scrolling and watch Bolt tighten each one back up.
          </p>
        </div>
        <ul>
          {troubles.map(({ trouble, answer }) => (
            <li
              key={trouble}
              className="tighten-row flex items-center gap-5 border-t py-6 last:border-b md:gap-7"
            >
              <Mark className="tighten size-14 shrink-0 text-bolt md:size-18" />
              <div>
                <h3 className="text-balance font-bold text-2xl leading-tight md:text-[1.75rem]">{trouble}</h3>
                <p className="mt-1.5 max-w-[44ch] text-pretty text-lg text-muted-foreground">{answer}</p>
              </div>
            </li>
          ))}
        </ul>
      </div>
    </section>
  )
}
