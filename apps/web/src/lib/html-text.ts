const named: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'" }

function decode(entity: string, body: string) {
  if (body.startsWith("#x")) return String.fromCodePoint(Number.parseInt(body.slice(2), 16))
  if (body.startsWith("#")) return String.fromCodePoint(Number(body.slice(1)))
  return named[body] ?? entity
}

export const htmlText = (html: string) => html.replace(/<[^>]+>/g, "").replace(/&(#?\w+);/g, decode)
