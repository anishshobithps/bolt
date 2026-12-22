import { ArrowLeftIcon, ArrowRightIcon } from "@phosphor-icons/react/ssr"
import Link from "fumadocs-core/link"
import type { Item } from "fumadocs-core/page-tree"

const card =
  "group flex min-h-16 flex-1 items-center gap-3 rounded-xl border bg-card px-5 py-3 transition-colors duration-150 fine:hover:border-primary"
const arrow = "size-5 shrink-0 text-primary rtl:-scale-x-100"

export function Pager({ previous, next }: { previous?: Item; next?: Item }) {
  return (
    <nav aria-label="Previous and next page" className="mt-16 flex flex-col gap-3 sm:flex-row">
      {previous && (
        <Link href={previous.url} rel="prev" className={card}>
          <ArrowLeftIcon className={arrow} />
          <span>
            <span className="block text-muted-foreground text-sm">Previous</span>
            <span className="font-semibold">{previous.name}</span>
          </span>
        </Link>
      )}
      {next && (
        <Link href={next.url} rel="next" className={`${card} justify-end text-end`}>
          <span>
            <span className="block text-muted-foreground text-sm">Next</span>
            <span className="font-semibold">{next.name}</span>
          </span>
          <ArrowRightIcon className={arrow} />
        </Link>
      )}
    </nav>
  )
}
