import Link from "fumadocs-core/link"
import type { ReactNode } from "react"
import { Logo, type LogoName } from "@/components/brand/logos"

type PartProps = {
  name: string
  language: string
  logo: LogoName
  href: string
  children: ReactNode
}

export function Parts({ children }: { children: ReactNode }) {
  return <div className="grid gap-3 sm:grid-cols-2">{children}</div>
}

export function Part({ name, language, logo, href, children }: PartProps) {
  return (
    <Link
      href={href}
      className="group flex flex-col gap-3 rounded-2xl border bg-card p-5 transition-colors duration-150 fine:hover:border-muted-foreground"
    >
      <span className="flex items-center gap-3">
        <span className="grid size-12 shrink-0 place-items-center rounded-xl border bg-background">
          <Logo name={logo} className="size-7" />
        </span>
        <span className="display grow text-2xl">{name}</span>
        <span className="font-mono text-muted-foreground text-sm">{language}</span>
      </span>
      <span className="text-muted-foreground">{children}</span>
    </Link>
  )
}

export function Steps({ children }: { children: ReactNode }) {
  return <div className="steps">{children}</div>
}
