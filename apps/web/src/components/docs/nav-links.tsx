"use client"

import Link from "fumadocs-core/link"
import type { Node, Root } from "fumadocs-core/page-tree"
import { usePathname } from "next/navigation"
import { Mark } from "@/components/brand/mark"
import { BoltRings } from "@/components/brand/selected"

type NavLinksProps = { tree: Root; onNavigate?: () => void }

function NavNode({ node, pathname, onNavigate }: { node: Node; pathname: string; onNavigate?: () => void }) {
  if (node.type === "separator") {
    return (
      <li className="px-(--inset) pt-6 pb-1.5 font-semibold text-foreground text-sm first:pt-0">
        {node.name}
      </li>
    )
  }
  if (node.type === "folder") {
    return node.children.map((child) => (
      <NavNode key={child.$id} node={child} pathname={pathname} onNavigate={onNavigate} />
    ))
  }
  const current = node.url === pathname
  return (
    <li>
      <Link
        href={node.url}
        onClick={onNavigate}
        aria-current={current ? "page" : undefined}
        className="group flex min-h-9 overflow-clip items-center gap-2.5 rounded-lg px-(--inset) text-muted-foreground transition-colors duration-150 aria-[current]:bg-muted aria-[current]:text-foreground fine:hover:text-foreground max-lg:min-h-11"
      >
        <span className="grow">{node.name}</span>
        <span className="relative">
          {current && (
            <BoltRings className="absolute start-1/2 top-1/2 size-14 -translate-x-1/2 -translate-y-1/2 text-primary rtl:translate-x-1/2" />
          )}
          <Mark className="size-3.5 rotate-90 text-primary opacity-0 transition-[rotate,opacity] duration-300 ease-out group-aria-[current]:rotate-0 group-aria-[current]:opacity-100 motion-reduce:transition-none" />
        </span>
      </Link>
    </li>
  )
}

export function NavLinks({ tree, onNavigate }: NavLinksProps) {
  const pathname = usePathname()
  return (
    <nav aria-label="Documentation">
      <ul>
        {tree.children.map((node, index) => (
          <NavNode key={node.$id ?? index} node={node} pathname={pathname} onNavigate={onNavigate} />
        ))}
      </ul>
    </nav>
  )
}
