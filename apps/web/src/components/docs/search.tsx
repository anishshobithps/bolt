"use client"

import { MagnifyingGlassIcon } from "@phosphor-icons/react"
import { Command, CommandEmpty, CommandInput, CommandItem, CommandList } from "@ui-sdk/react/command"
import {
  Dialog,
  DialogBackdrop,
  DialogContent,
  DialogShortcut,
  DialogTitle,
  DialogTrigger,
} from "@ui-sdk/react/dialog"
import {
  type SearchResultItem,
  type SearchResultRecord,
  useFetchSearch,
  useHighlightQuery,
} from "fumadocs-core/search/client"
import Link from "next/link"
import { useState } from "react"
import { cn } from "@/lib/cn"
import { hastText } from "@/lib/hast-text"

const recordsOf = (item: SearchResultItem) => (item.type === "table" ? item.rows : [item])

function Result({ record, onSelect }: { record: SearchResultRecord; onSelect: () => void }) {
  const isPage = record.type === "page"
  return (
    <CommandItem
      value={record.id}
      render={<Link href={record.url} onClick={onSelect} />}
      className={cn(
        "result block scroll-my-2 rounded-lg px-4 py-2.5 data-highlighted:bg-muted",
        isPage ? "font-semibold" : "ms-4 text-muted-foreground text-sm data-highlighted:text-foreground",
      )}
    >
      <span className="line-clamp-2">{hastText(record.hastContent)}</span>
    </CommandItem>
  )
}

const hints = [
  { keys: ["↑", "↓"], text: "move" },
  { keys: ["↵"], text: "open" },
  { keys: ["esc"], text: "close" },
]

function KeyHints() {
  return (
    <p
      aria-hidden="true"
      className="flex gap-5 border-t bg-muted px-5 py-3 text-muted-foreground text-sm max-md:hidden"
    >
      {hints.map(({ keys, text }) => (
        <span key={text} className="flex items-center gap-1.5">
          {keys.map((name) => (
            <kbd key={name} className="kbd">
              {name}
            </kbd>
          ))}
          {text}
        </span>
      ))}
    </p>
  )
}

function emptyMessage(search: string, isLoading: boolean, failed: boolean) {
  if (failed) return "Search didn't answer. Try again in a moment."
  if (!search) return "Try “crossfade”, “tunnel” or “BOLT_REDIS_URL”."
  return isLoading ? "Searching…" : `Nothing matches “${search}”. Try a shorter word.`
}

function SearchPanel({ onSelect }: { onSelect: () => void }) {
  const { search, onSearchChange, isLoading, data, error } = useFetchSearch()
  const highlight = useHighlightQuery(data?.query ?? "")
  const records = search ? (data?.items.flatMap(recordsOf) ?? []) : []
  return (
    <Command filter={false} query={search} onQueryChange={onSearchChange} className="flex min-h-0 flex-col">
      <div className="flex items-center gap-3 border-b px-5">
        <MagnifyingGlassIcon className="size-5 shrink-0 text-primary" />
        <CommandInput
          aria-label="Search the docs"
          placeholder="Search the docs"
          className="h-14 w-full bg-transparent text-base outline-none placeholder:text-muted-foreground"
        />
      </div>
      <CommandEmpty className="px-5 py-8 text-muted-foreground not-data-empty:hidden">
        {emptyMessage(search, isLoading, Boolean(error))}
      </CommandEmpty>
      <div ref={highlight} key={data?.query} className="min-h-0 overflow-y-auto overscroll-contain">
        <CommandList className="p-2 empty:hidden">
          {records.map((record) => (
            <Result key={record.id} record={record} onSelect={onSelect} />
          ))}
        </CommandList>
      </div>
      <KeyHints />
    </Command>
  )
}

export function Search() {
  const [open, setOpen] = useState(false)
  return (
    <Dialog open={open} onOpenChange={setOpen}>
      <DialogTrigger
        shortcut="mod+k"
        className="flex h-10 items-center gap-2.5 rounded-xl border bg-background px-3 text-muted-foreground transition-colors duration-150 max-md:size-11 max-md:justify-center max-md:border-transparent max-md:bg-transparent md:w-56 fine:hover:text-foreground"
      >
        <MagnifyingGlassIcon className="size-5 md:size-4" />
        <span className="grow text-start max-md:sr-only">Search</span>
        <DialogShortcut className="kbd max-md:hidden" />
      </DialogTrigger>
      <DialogBackdrop className="fixed inset-0 bg-oxide/75 transition-opacity duration-200 data-ending-style:opacity-0 data-starting-style:opacity-0" />
      <DialogContent className="fixed inset-x-0 top-[max(1rem,12dvh)] mx-auto flex max-h-[min(34rem,76dvh)] w-[min(40rem,calc(100vw-2rem))] flex-col overflow-hidden rounded-2xl border bg-card text-card-foreground shadow-2xl transition-[opacity,scale] duration-200 ease-out data-ending-style:scale-[0.97] data-starting-style:scale-[0.97] data-ending-style:opacity-0 data-starting-style:opacity-0 motion-reduce:transition-opacity">
        <DialogTitle className="sr-only">Search the docs</DialogTitle>
        <SearchPanel onSelect={() => setOpen(false)} />
      </DialogContent>
    </Dialog>
  )
}
