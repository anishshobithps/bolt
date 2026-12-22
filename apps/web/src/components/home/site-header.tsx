import Link from "next/link"
import { SiteNav } from "@/components/site-nav"

export function SiteHeader() {
  return (
    <SiteNav
      end={
        <>
          <Link href="/docs" className="nav-link md:hidden">
            Docs
          </Link>
          <Link
            href="/docs/getting-started"
            className="ms-1 key inline-flex min-h-10 items-center whitespace-nowrap rounded-xl bg-primary px-5 font-bold text-lg text-primary-foreground fine:hover:bg-chalk"
          >
            Set it up
          </Link>
        </>
      }
    />
  )
}
