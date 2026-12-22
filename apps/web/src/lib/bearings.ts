const BOLT = 0.059

const bearings: Record<string, number> = {
  A: 0.03,
  B: 0.045,
  C: 0.02,
  D: 0.045,
  G: 0.03,
  N: 0.045,
  S: 0.03,
  T: 0.04,
  W: 0.02,
  a: 0.03,
  b: 0.045,
  c: 0.02,
  d: 0.03,
  f: 0.01,
  i: 0.06,
  j: -0.08,
  k: 0.045,
  l: 0.065,
  o: BOLT,
  r: 0.045,
  s: 0.04,
  t: 0.01,
  w: 0.025,
}

export const flushStart = (word: string) => ({ marginInlineStart: `${-(bearings[word[0]] ?? 0)}em` })
