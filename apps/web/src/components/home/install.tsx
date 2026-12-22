import { ArrowRightIcon } from "@phosphor-icons/react/ssr"
import Link from "next/link"
import { Grooves } from "@/components/brand/grooves"
import { Headline } from "@/components/brand/headline"
import { CopyButton } from "@/components/copy-button"
import { Shell } from "@/components/shell"
import { site } from "@/lib/site"
import { lead, primaryButton, sectionSpace, sectionTitle } from "./styles"

const steps = [
  { title: "Download Bolt", command: `git clone ${site.repository} && cd bolt` },
  { title: "Install what it needs", command: "mise install && mise run setup" },
  { title: "Make a settings file, then paste in your bot token", command: "cp .env.example .env" },
  { title: "Start it", command: "mise run dev" },
]

export function Install() {
  return (
    <section data-tone="graphite" className={`gutter relative isolate overflow-hidden ${sectionSpace}`}>
      <Grooves className="-z-10 -start-[30vw] top-[10%] w-[90vw] max-md:w-[200vw]" />
      <div className="grid gap-14 max-lg:grid-cols-[minmax(0,1fr)] lg:grid-cols-[5fr_minmax(0,6fr)] lg:gap-20">
        <div>
          <Headline text="Now bolt it on" className={`max-w-[7ch] ${sectionTitle}`} />
          <p className={`${lead} mt-6`}>
            You need a Discord bot token and a tool called mise, which installs everything else for you.
          </p>
          <Link href="/docs/getting-started" className={`${primaryButton} mt-8`}>
            Follow the full guide
            <ArrowRightIcon weight="bold" className="size-5 rtl:-scale-x-100" />
          </Link>
        </div>
        <ol data-rise="" className="grid min-w-0 content-start gap-3 [&>li]:min-w-0">
          {steps.map(({ title, command }) => (
            <li key={title} className="rounded-2xl border bg-card py-3 ps-5 pe-2">
              <div className="flex items-center justify-between">
                <h3 className="font-semibold">{title}</h3>
                <CopyButton text={command} label={`Copy: ${title}`} className="text-muted-foreground" />
              </div>
              <pre className="overflow-x-auto pe-3 pb-1.5 font-mono text-[0.9375rem] text-muted-foreground">
                <Shell text={command} />
              </pre>
            </li>
          ))}
        </ol>
      </div>
    </section>
  )
}
