import { defineConfig } from "vitest/config";

/**
 * `npm run test:emulator`: runs the Cloud Functions code against the local
 * Firestore and Storage emulators (start them first). The tests use their
 * own project id, so they never touch the kapequest data in the emulator.
 */
const PROJECT = "demo-kapequest-test";

export default defineConfig({
  test: {
    include: ["test/emulator/**/*.test.ts"],
    // One emulator project is shared, so test files run one at a time.
    fileParallelism: false,
    testTimeout: 30_000,
    hookTimeout: 30_000,
    env: {
      GCLOUD_PROJECT: PROJECT,
      FIREBASE_CONFIG: JSON.stringify({ projectId: PROJECT, storageBucket: `${PROJECT}.appspot.com` }),
      FIRESTORE_EMULATOR_HOST: "127.0.0.1:8080",
      FIREBASE_STORAGE_EMULATOR_HOST: "127.0.0.1:9199",
      FIREBASE_AUTH_EMULATOR_HOST: "127.0.0.1:9099",
      // Never reach real Google services from a test.
      GOOGLE_APPLICATION_CREDENTIALS: "",
    },
  },
});
