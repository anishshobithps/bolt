"use client"

import { AnchorProvider, type TOCItemType, useActiveAnchor } from "fumadocs-core/toc"
import { useEffect, useRef } from "react"
import { Mark } from "@/components/brand/mark"
import { cn } from "@/lib/cn"

const TURN_PER_ITEM = 120

function useNut(active: string | undefined, toc: TOCItemType[]) {
  const list = useRef<HTMLUListElement>(null)
  useEffect(() => {
    const index = Math.max(
      toc.findIndex((item) => item.url === `#${active}`),
      0,
    )
    const item = list.current?.children[index]
    if (!(item instanceof HTMLElement) || !list.current) return
    list.current.style.setProperty("--nut-y", `${item.offsetTop + item.offsetHeight / 2}px`)
    list.current.style.setProperty("--nut-turn", `${index * TURN_PER_ITEM}deg`)
  }, [active, toc])
  return list
}

function Rod({ toc }: { toc: TOCItemType[] }) {
  const active = useActiveAnchor()
  const list = useNut(active, toc)
  return (
    <div className="relative">
      <span aria-hidden="true" className="thread absolute inset-y-0 start-[0.4375rem] w-2.5 rounded-full" />
      <ul ref={list} className="relative">
        {toc.map((item) => {
          const current = item.url === `#${active}`
          return (
            <li key={item.url}>
              <a
                href={item.url}
                aria-current={current ? "location" : undefined}
                className={cn(
                  "block py-1.5 text-muted-foreground text-sm transition-colors duration-150 aria-[current]:text-foreground fine:hover:text-foreground",
                  item.depth > 2 ? "ps-13" : "ps-9",
                )}
              >
                {item.title}
              </a>
            </li>
          )
        })}
        <li aria-hidden="true" className="nut">
          <Mark className="nut-turn size-6 text-primary" />
        </li>
      </ul>
    </div>
  )
}

export function TableOfContents({ toc }: { toc: TOCItemType[] }) {
  if (toc.length < 2) return null
  return (
    <AnchorProvider toc={toc} single>
      <nav aria-labelledby="toc-title">
        <p id="toc-title" className="mb-4 font-semibold text-sm">
          On this page
        </p>
        <Rod toc={toc} />
      </nav>
    </AnchorProvider>
  )
}
