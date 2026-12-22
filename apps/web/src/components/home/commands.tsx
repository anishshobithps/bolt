import Link from "next/link"
import { Headline } from "@/components/brand/headline"
import { commands } from "@/lib/commands"
import { CommandArt } from "./command-art"
import { LoudArt } from "./loud-art"
import { lead, sectionSpace } from "./styles"

export function Commands() {
  return (
    <section data-tone="oxide" className={`gutter relative isolate overflow-clip ${sectionSpace}`}>
      <div className="grid items-center gap-8 lg:grid-cols-[6fr_7fr] lg:gap-10">
        <div>
          <Headline
            text="Short commands, loud results"
            className={`max-w-[11ch] text-[clamp(2.9rem,13vw,4.5rem)] lg:text-[clamp(3.25rem,5.4vw,5.5rem)]`}
          />
          <p className={`${lead} mt-6`}>
            These are the ones you'll use most, and the docs have{" "}
            <Link
              href="/docs/commands"
              className="text-foreground underline decoration-bolt underline-offset-4"
            >
              every command
            </Link>
          </p>
        </div>
        <LoudArt />
      </div>
      <ul className="mt-10 grid gap-x-6 gap-y-5 md:mt-14 md:grid-cols-2 md:gap-y-12 lg:grid-cols-3">
        {commands.map(({ name, usage, text }) => (
          <li key={name} data-loop="" className="flex items-center gap-5 md:block">
            <div className="w-[44%] shrink-0 overflow-hidden rounded-2xl bg-graphite md:w-full md:rounded-3xl">
              <CommandArt name={name} />
            </div>
            <div className="md:mt-5">
              <h3 className="font-bold font-mono text-lg md:text-2xl">
                <span className="text-bolt">/</span>
                {usage}
              </h3>
              <p className="mt-1 text-pretty text-muted-foreground md:text-lg">{text}</p>
            </div>
          </li>
        ))}
      </ul>
    </section>
  )
}
