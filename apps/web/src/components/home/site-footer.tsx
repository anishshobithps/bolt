import Link from "next/link"
import { Grooves } from "@/components/brand/grooves"
import { Mark } from "@/components/brand/mark"
import { flushStart } from "@/lib/bearings"
import { site } from "@/lib/site"

const groups = [
  {
    title: "Start",
    links: [
      { label: "Set it up", href: "/docs/getting-started" },
      { label: "Use Docker", href: "/docs/docker" },
      { label: "Commands", href: "/docs/commands" },
    ],
  },
  {
    title: "Go deeper",
    links: [
      { label: "How it works", href: "/docs/architecture" },
      { label: "Settings", href: "/docs/configuration" },
      { label: "Fix a busy bot", href: "/docs/ip-rotation" },
    ],
  },
  {
    title: "Join in",
    links: [
      { label: "GitHub", href: site.repository },
      { label: "Help build it", href: "/docs/contributing" },
      { label: "Report a problem", href: `${site.repository}/issues` },
    ],
  },
]

function LinkGroup({ title, links }: (typeof groups)[number]) {
  return (
    <div>
      <h3 className="text-muted-foreground">{title}</h3>
      <ul className="mt-2">
        {links.map(({ label, href }) => (
          <li key={href}>
            <Link
              href={href}
              className="inline-flex min-h-11 items-center font-bold text-lg decoration-2 decoration-bolt underline-offset-4 md:text-xl fine:hover:underline"
            >
              {label}
            </Link>
          </li>
        ))}
      </ul>
    </div>
  )
}

function GiantWordmark() {
  return (
    <div aria-hidden="true" className="footer-mark">
      <p className="display" style={flushStart("B")}>
        B<Mark className="headline-glyph footer-bolt" />
        lt
      </p>
    </div>
  )
}

export function SiteFooter() {
  return (
    <footer data-tone="oxide" className="gutter relative isolate overflow-clip border-t pt-14 md:pt-20">
      <Grooves className="-end-[30vw] -bottom-[45vw] -z-10 w-[110vw] max-md:w-[220vw]" />
      <div className="grid gap-12 lg:grid-cols-[5fr_7fr]">
        <div>
          <p className="display text-4xl md:text-5xl" style={flushStart("R")}>
            Righty tighty
          </p>
          <p className="mt-3 max-w-[34ch] text-pretty text-lg text-muted-foreground">
            The code is public, so you can see exactly how it all holds together.
          </p>
        </div>
        <nav aria-label="Footer" className="grid grid-cols-2 gap-x-6 gap-y-8 sm:grid-cols-3">
          {groups.map((group) => (
            <LinkGroup key={group.title} {...group} />
          ))}
        </nav>
      </div>
      <GiantWordmark />
    </footer>
  )
}
