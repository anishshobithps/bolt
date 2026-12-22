import { Headline } from "@/components/brand/headline"
import { SoundDesk } from "./sound-desk"
import { lead, sectionSpace, sectionTitle } from "./styles"

export function Untouched() {
  return (
    <section
      data-tone="oxide"
      className={`gutter relative isolate overflow-hidden ${sectionSpace} [--glyph:var(--nylon)]`}
    >
      <Headline text="Don't touch that knob" className={`max-w-[11ch] ${sectionTitle}`} />
      <p className={`${lead} mt-6`}>
        Play a YouTube song at 100% and Bolt passes it along exactly as it came, so nothing gets lost on the
        way. Turn the knob and you'll hear it start to change the sound.
      </p>
      <div data-rise="" className="mt-10 md:mt-12">
        <SoundDesk />
      </div>
    </section>
  )
}
