"use client"

import { ListIcon, XIcon } from "@phosphor-icons/react"
import {
  Drawer,
  DrawerBackdrop,
  DrawerClose,
  DrawerContent,
  DrawerTitle,
  DrawerTrigger,
} from "@ui-sdk/react/drawer"
import type { Root } from "fumadocs-core/page-tree"
import { useState } from "react"
import { NavLinks } from "./nav-links"

export function NavDrawer({ tree }: { tree: Root }) {
  const [open, setOpen] = useState(false)
  return (
    <Drawer side="start" open={open} onOpenChange={setOpen}>
      <DrawerTrigger aria-label="Open the docs menu" className="nav-icon lg:hidden">
        <ListIcon className="size-6" />
      </DrawerTrigger>
      <DrawerBackdrop className="bg-oxide/75" />
      <DrawerContent className="flex h-dvh w-[min(20rem,85vw)] flex-col bg-background text-foreground">
        <div className="flex items-center justify-between border-b py-2 ps-6 pe-3">
          <DrawerTitle className="font-semibold">Docs</DrawerTitle>
          <DrawerClose
            aria-label="Close the docs menu"
            className="grid size-11 place-items-center rounded-lg active:bg-muted"
          >
            <XIcon className="size-5" />
          </DrawerClose>
        </div>
        <div className="min-h-0 flex-1 overflow-y-auto px-3 py-6 pb-[max(1.5rem,env(safe-area-inset-bottom))]">
          <NavLinks tree={tree} onNavigate={() => setOpen(false)} />
        </div>
      </DrawerContent>
    </Drawer>
  )
}
