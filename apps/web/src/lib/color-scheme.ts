import { createColorScheme, createLocalStorage } from "@ui-sdk/core"

export const colorScheme = createColorScheme({
  defaultValue: "dark",
  storage: createLocalStorage("bolt-color-scheme"),
  global: true,
})
