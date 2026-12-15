import { defineConfig } from "vitest/config";

// `npm test`: fast unit tests with no emulator. Tests that need the
// emulators live in test/emulator and run with `npm run test:emulator`.
export default defineConfig({
  test: {
    include: ["test/**/*.test.ts"],
    exclude: ["test/emulator/**", "node_modules/**"],
  },
});
