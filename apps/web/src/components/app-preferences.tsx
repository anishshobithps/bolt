"use client"

import { Preferences } from "@ui-sdk/react/preferences"
import { NextProvider } from "fumadocs-core/framework/next"
import type { ReactNode } from "react"
import { colorScheme } from "@/lib/color-scheme"

export function AppPreferences({ children }: { children: ReactNode }) {
  return (
    <NextProvider>
      <Preferences preferences={[colorScheme]}>{children}</Preferences>
    </NextProvider>
  )
}
