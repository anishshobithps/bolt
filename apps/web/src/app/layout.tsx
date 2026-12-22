import type { Metadata, Viewport } from "next"
import { Anybody, Atkinson_Hyperlegible_Mono, Atkinson_Hyperlegible_Next } from "next/font/google"
import type { ReactNode } from "react"
import { AppPreferences } from "@/components/app-preferences"
import { site } from "@/lib/site"
import "./globals.css"

const heading = Anybody({
  subsets: ["latin"],
  axes: ["wdth"],
  variable: "--font-heading",
  adjustFontFallback: false,
})
const text = Atkinson_Hyperlegible_Next({
  subsets: ["latin"],
  variable: "--font-text",
  adjustFontFallback: false,
})
const code = Atkinson_Hyperlegible_Mono({
  subsets: ["latin"],
  variable: "--font-code",
  preload: false,
  adjustFontFallback: false,
})

export const metadata: Metadata = {
  metadataBase: new URL(site.url),
  title: { default: "Bolt, a Discord music bot you run yourself", template: "%s · Bolt" },
  description: site.description,
}

export const viewport: Viewport = { viewportFit: "cover" }

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html
      lang="en"
      className={`${heading.variable} ${text.variable} ${code.variable}`}
      suppressHydrationWarning
    >
      <body>
        <AppPreferences>{children}</AppPreferences>
      </body>
    </html>
  )
}
