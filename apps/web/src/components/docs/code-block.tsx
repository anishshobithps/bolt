import { FileTextIcon, GearSixIcon } from "@phosphor-icons/react/ssr"
import type { ComponentProps, ReactNode } from "react"
import { isValidElement } from "react"
import { Logo } from "@/components/brand/logos"
import { CopyButton } from "@/components/copy-button"
import { Shell } from "@/components/shell"
import { htmlText } from "@/lib/html-text"

type CodeBlockProps = ComponentProps<"pre"> & { icon?: unknown }
type Labelled = { label: string; icon: ReactNode }

const iconSize = "size-4.5"
const fileIcon = <FileTextIcon aria-hidden="true" weight="fill" className={iconSize} />

const labels: Record<string, Labelled> = {
  bash: { label: "Terminal", icon: <Logo name="bash" className={iconSize} /> },
  ini: { label: "Config", icon: <GearSixIcon aria-hidden="true" weight="fill" className={iconSize} /> },
  plaintext: { label: "Output", icon: fileIcon },
}

type CodeElement = { children?: ReactNode; className?: string; dangerouslySetInnerHTML?: { __html: string } }

function textOf(node: ReactNode): string {
  if (typeof node === "string" || typeof node === "number") return String(node)
  if (Array.isArray(node)) return node.map(textOf).join("")
  if (!isValidElement<CodeElement>(node)) return ""
  const { children, dangerouslySetInnerHTML: inlined } = node.props
  return inlined ? htmlText(inlined.__html) : textOf(children)
}

const languageOf = (node: ReactNode) =>
  (isValidElement<CodeElement>(node) && node.props.className?.match(/language-(\S+)/)?.[1]) || "plaintext"

export function CodeBlock({ children, title }: CodeBlockProps) {
  const text = textOf(children).trimEnd()
  const language = languageOf(children)
  const { label, icon } = labels[language] ?? { label: language, icon: fileIcon }
  return (
    <figure className="code-block">
      <div className="flex items-center gap-2.5 border-b bg-muted ps-4 pe-1.5">
        <span className="text-primary">{icon}</span>
        <figcaption className="grow py-2 font-semibold text-sm">{title ?? label}</figcaption>
        <CopyButton text={text} label={`Copy ${title ?? label}`} className="text-muted-foreground" />
      </div>
      <pre tabIndex={0} className="overflow-x-auto p-4 font-mono text-[0.9375rem] leading-relaxed">
        {language === "bash" ? <Shell text={text} /> : children}
      </pre>
    </figure>
  )
}
