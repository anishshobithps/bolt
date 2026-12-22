export type ShellKind = "command" | "action" | "flag" | "string" | "path" | "operator" | "plain"
export type ShellToken = { kind: ShellKind; text: string }

const PIECES = /("[^"]*"|'[^']*'|\s+|&&|\|\||[|;]|[^\s"'|;&]+)/g
const WRAPPERS = new Set(["sudo"])

const isPath = (text: string) => /^(https?:\/\/|\.{0,2}\/|\.env)|\w\/\w/.test(text)

function fixedKind(text: string): ShellKind | undefined {
  if (/^\s+$/.test(text)) return "plain"
  if (/^(&&|\|\||[|;])$/.test(text)) return "operator"
  if (/^["']/.test(text)) return "string"
  if (/^-/.test(text)) return "flag"
}

export function shellTokens(line: string): ShellToken[] {
  let expected: ShellKind = "command"
  return (line.match(PIECES) ?? []).map((text) => {
    const fixed = fixedKind(text)
    if (fixed === "operator") expected = "command"
    if (fixed) return { kind: fixed, text }
    const kind = expected === "command" ? "command" : isPath(text) ? "path" : expected
    if (kind === "command" && !WRAPPERS.has(text)) expected = "action"
    else if (kind === "action") expected = "plain"
    return { kind, text }
  })
}
