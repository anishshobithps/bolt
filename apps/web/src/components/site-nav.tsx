"use client"

import Link from "next/link"
import { usePathname } from "next/navigation"
import type { ReactNode } from "react"
import { Logo } from "@/components/brand/logos"
import { Mark } from "@/components/brand/mark"
import { TabThread } from "@/components/brand/selected"
import { Wordmark } from "@/components/brand/wordmark"
import { NavArt } from "@/components/nav-art"
import { site } from "@/lib/site"

const links = [
  { href: "/docs", label: "Docs" },
  { href: "/docs/commands", label: "Commands" },
  { href: "/docs/architecture", label: "How it works" },
]

const currentHref = (pathname: string) =>
  links.findLast(({ href }) => pathname === href || pathname.startsWith(`${href}/`))?.href

type SiteNavProps = { start?: ReactNode; search?: ReactNode; end?: ReactNode }

export function SiteNav({ start, search, end }: SiteNavProps) {
  const current = currentHref(usePathname())
  return (
    <header className="site-nav">
      <div className="site-nav-bar">
        {start}
        <Link href="/" aria-label="Bolt home" className="rounded-md text-[1.75rem]">
          <Wordmark className="max-sm:hidden" />
          <Mark className="size-8 text-bolt sm:hidden" />
        </Link>
        <nav aria-label="Main" className="ms-3 flex items-center gap-1 max-md:hidden">
          {links.map(({ href, label }) => (
            <Link
              key={href}
              href={href}
              aria-current={href === current ? "page" : undefined}
              className="nav-link"
            >
              {href === current && <TabThread />}
              {label}
            </Link>
          ))}
        </nav>
        <NavArt />
        <div className="ms-auto flex items-center gap-1">
          {search}
          <a href={site.repository} aria-label="Bolt on GitHub" className="nav-icon">
            <Logo name="github" className="size-5" />
          </a>
          {end}
        </div>
      </div>
    </header>
  )
}
