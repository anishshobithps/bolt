"use client"

import { MoonIcon, SunIcon } from "@phosphor-icons/react"
import { Button } from "@ui-sdk/react/button"
import { colorScheme } from "@/lib/color-scheme"

const flipScheme = () => colorScheme.set(colorScheme.get().resolved === "dark" ? "light" : "dark")

export function SchemeToggle() {
  return (
    <Button onClick={flipScheme} className="nav-icon">
      <span className="dark:hidden">
        <MoonIcon className="size-5" />
        <span className="sr-only">Switch to dark theme</span>
      </span>
      <span className="hidden dark:inline">
        <SunIcon className="size-5" />
        <span className="sr-only">Switch to light theme</span>
      </span>
    </Button>
  )
}
