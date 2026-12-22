import { ArrowRightIcon } from "@phosphor-icons/react/ssr"
import Link from "next/link"
import { Headline } from "@/components/brand/headline"
import { Mark } from "@/components/brand/mark"
import { secondaryButton } from "./styles"

const jobs = [
  {
    metal: "[--metal:var(--nylon)]",
    title: "It listens",
    text: "Type a song name in Discord and Bolt picks it up, even when a few servers ask at once.",
  },
  {
    metal: "[--metal:var(--brass)]",
    title: "It searches",
    text: "Bolt looks it up for you and remembers it, so asking again is quicker.",
  },
  {
    metal: "[--metal:var(--zinc)]",
    title: "It plays",
    text: "Bolt joins your voice channel and plays the song for everyone in it.",
  },
]

type Job = (typeof jobs)[number]

function JobRow({ metal, title, text }: Job) {
  return (
    <li className={`job ${metal}`}>
      <Mark className="job-mark size-9 md:size-13" />
      <div className="min-w-0">
        <h3 className="display text-2xl md:text-3xl lg:text-4xl">{title}</h3>
        <div className="job-text">
          <p className="max-w-[40ch] text-pretty text-muted-foreground md:text-lg">{text}</p>
        </div>
      </div>
    </li>
  )
}

export function Story() {
  return (
    <section data-tone="oxide" data-scene="story" className="relative h-[260svh]">
      <div className="gutter sticky top-0 grid h-svh grid-rows-[minmax(0,1fr)_auto] gap-3 pt-22 pb-6 sm:grid-cols-[minmax(0,9fr)_minmax(0,11fr)] sm:grid-rows-none sm:items-center sm:gap-8">
        <div data-slot-3d="" className="relative h-full min-h-0 sm:order-last">
          <img
            src="/brand/stack.webp"
            alt=""
            width={1027}
            height={914}
            loading="lazy"
            className="still-stack absolute inset-x-[6%] top-1/4 h-[66%] w-[88%] object-contain"
          />
        </div>
        <div>
          <Headline
            text="Three jobs, one bolt"
            className="leading-[1.16] text-[clamp(2.5rem,11vw,4rem)] sm:text-[clamp(2.25rem,4.9vw,4.5rem)]"
          />
          <ol className="job-list mt-4 grid">
            {jobs.map((job) => (
              <JobRow key={job.title} {...job} />
            ))}
          </ol>
          <Link href="/docs/architecture" className={`${secondaryButton} mt-3 md:mt-8`}>
            See how it works
            <ArrowRightIcon weight="bold" className="size-5 rtl:-scale-x-100" />
          </Link>
        </div>
      </div>
    </section>
  )
}
