import { type ShellKind, shellTokens } from "@/lib/shell"

const colors: Record<ShellKind, string> = {
  command: "text-code-command font-semibold",
  action: "text-code-action",
  flag: "text-code-flag",
  string: "text-code-string",
  path: "text-code-string",
  operator: "text-muted-foreground",
  plain: "",
}

function ShellLine({ line }: { line: string }) {
  return (
    <span className="shell-line">
      {shellTokens(line).map(({ kind, text }, index) => (
        <span key={`${index}-${text}`} className={colors[kind]}>
          {text}
        </span>
      ))}
      {"\n"}
    </span>
  )
}

export function Shell({ text }: { text: string }) {
  return (
    <code>
      {text.split("\n").map((line) => (
        <ShellLine key={line} line={line} />
      ))}
    </code>
  )
}
