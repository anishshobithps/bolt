import type { ReactNode } from "react"
import { NavDrawer } from "@/components/docs/nav-drawer"
import { NavLinks } from "@/components/docs/nav-links"
import { SchemeToggle } from "@/components/docs/scheme-toggle"
import { Search } from "@/components/docs/search"
import { SiteNav } from "@/components/site-nav"
import { source } from "@/lib/source"

export default function DocsLayout({ children }: { children: ReactNode }) {
  const tree = source.getPageTree()
  return (
    <>
      <a
        href="#content"
        className="sr-only focus:not-sr-only focus:fixed focus:start-4 focus:top-4 focus:z-50 focus:rounded-lg focus:bg-primary focus:px-4 focus:py-2 focus:text-primary-foreground"
      >
        Skip to content
      </a>
      <SiteNav start={<NavDrawer tree={tree} />} search={<Search />} end={<SchemeToggle />} />
      <div className="lg:rail lg:grid lg:grid-cols-[16rem_minmax(0,1fr)]">
        <div className="sticky top-18 hidden h-[calc(100dvh-4.5rem)] overflow-y-auto pt-8 pb-10 [scrollbar-gutter:stable] lg:block">
          <NavLinks tree={tree} />
        </div>
        {children}
      </div>
    </>
  )
}
