import { createMDX } from "fumadocs-mdx/next"

const withMDX = createMDX({ macro: { include: ["src/lib/**/*.ts"] } })

export default withMDX({
  reactStrictMode: true,
  serverExternalPackages: ["takumi-js"],
  turbopack: { root: import.meta.dirname },
})
