import Link from "fumadocs-core/link"
import type { MDXComponents } from "mdx/types"
import type { ComponentProps } from "react"
import { Callout } from "./callout"
import { CodeBlock } from "./code-block"
import { LookupFlow } from "./diagrams/lookup-flow"
import { PlaySequence } from "./diagrams/play-sequence"
import { ServiceMap } from "./diagrams/service-map"
import { Part, Parts, Steps } from "./overview"

type HeadingProps = ComponentProps<"h2">

const heading = (Tag: "h2" | "h3" | "h4") =>
  function Heading({ id, children, ...props }: HeadingProps) {
    return (
      <Tag id={id} {...props}>
        <a href={`#${id}`} className="heading-link">
          {children}
        </a>
      </Tag>
    )
  }

function Table(props: ComponentProps<"table">) {
  return (
    <section aria-label="Table" tabIndex={0} className="table-scroll">
      <table {...props} />
    </section>
  )
}

export const mdxComponents: MDXComponents = {
  a: Link,
  h2: heading("h2"),
  h3: heading("h3"),
  h4: heading("h4"),
  pre: CodeBlock,
  table: Table,
  LookupFlow,
  PlaySequence,
  ServiceMap,
  Callout,
  Part,
  Parts,
  Steps,
}
