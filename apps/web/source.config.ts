import { defineConfig } from "fumadocs-mdx/config"
import { codeTheme } from "./src/lib/code-theme"

export default defineConfig({
  mdxOptions: {
    rehypeCodeOptions: { theme: codeTheme, addLanguageClass: true },
  },
})
