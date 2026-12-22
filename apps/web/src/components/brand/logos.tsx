import Image from "next/image"
import type { CSSProperties } from "react"
import { type SimpleIcon, siGithub, siGnubash, siGo, siRust } from "simple-icons"

export type LogoName = "elixir" | "rust" | "go" | "bash" | "github"

type LogoProps = { name: LogoName; className?: string }

const onAnyTheme: CSSProperties = { color: "var(--foreground)" }
const brandColor = (icon: SimpleIcon): CSSProperties => ({ color: `#${icon.hex}` })

const icons = {
  rust: { path: siRust.path, style: onAnyTheme },
  go: { path: siGo.path, style: brandColor(siGo) },
  bash: { path: siGnubash.path, style: brandColor(siGnubash) },
  github: { path: siGithub.path, style: undefined },
}

export function Logo({ name, className }: LogoProps) {
  if (name === "elixir") {
    return <Image src="/brand/elixir.svg" alt="" width={32} height={32} unoptimized className={className} />
  }
  const { path, style } = icons[name]
  return (
    <svg viewBox="0 0 24 24" fill="currentColor" aria-hidden="true" className={className} style={style}>
      <path d={path} />
    </svg>
  )
}
