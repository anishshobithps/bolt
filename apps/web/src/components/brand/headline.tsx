import type { CSSProperties } from "react"
import { flushStart } from "@/lib/bearings"
import { cn } from "@/lib/cn"
import { Mark } from "./mark"

type HeadlineProps = { as?: "h1" | "h2" | "p"; text: string; className?: string }

const beatOf = (index: number) =>
  ({ "--beat": `${13 + ((index * 1.618) % 1) * 9}s`, "--delay": `${-index * 2.7}s` }) as CSSProperties

function Word({ word, offset }: { word: string; offset: number }) {
  return (
    <span className="inline-block whitespace-nowrap" style={flushStart(word)}>
      {[...word].map((letter, index) =>
        letter === "o" ? (
          <Mark key={offset + index} className="headline-glyph" style={beatOf(offset + index)} />
        ) : (
          letter
        ),
      )}
    </span>
  )
}

export function Headline({ as: Tag = "h2", text, className }: HeadlineProps) {
  const words = text.split(" ")
  return (
    <Tag className={cn("display", className)} data-loop="">
      <span className="sr-only">{text}</span>
      <span aria-hidden="true">
        {words.map((word, index) => (
          <span key={`${word}-${index}`}>
            <Word word={word} offset={index * 7} />{" "}
          </span>
        ))}
      </span>
    </Tag>
  )
}
