#!/usr/bin/env node
// Saves the running emulators' data to emulator-data/ every few minutes, so a
// crash, restart or closed terminal loses at most that much. The emulators'
// own --export-on-exit only runs on a clean Ctrl+C.
//
//   npm --prefix functions run emulator-autosave              # every 10 minutes
//   npm --prefix functions run emulator-autosave -- --every 5
//   npm --prefix functions run emulator-autosave -- --once    # save now and stop
//
// Start it after the emulators, in a second terminal. While the emulators are
// down it waits and skips those saves. Each save goes to a temporary folder
// first and replaces emulator-data/ only once it is complete, so a crash in
// the middle of a save never leaves a broken copy behind.

import { spawn } from "node:child_process";
import { existsSync, readFileSync, renameSync, rmSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { join } from "node:path";

const root = fileURLToPath(new URL("../../", import.meta.url));
const target = join(root, "emulator-data");
const temp = join(root, "emulator-data.saving");
const previous = join(root, "emulator-data.previous");
const project = JSON.parse(readFileSync(join(root, ".firebaserc"), "utf8")).projects.default;
const HUB = process.env.FIREBASE_EMULATOR_HUB || "127.0.0.1:4400";

const args = process.argv.slice(2);
const once = args.includes("--once");
const i = args.indexOf("--every");
const minutes = i >= 0 ? Number(args[i + 1]) : 10;
if (!(minutes >= 1 && minutes <= 120)) {
  console.error("--every takes a number of minutes from 1 to 120.");
  process.exit(1);
}

const time = () => new Date().toLocaleTimeString("en-PH", { hour12: false });

async function emulatorsRunning() {
  try {
    const res = await fetch(`http://${HUB}/emulators`, { signal: AbortSignal.timeout(3000) });
    return res.ok && "firestore" in (await res.json());
  } catch {
    return false;
  }
}

function exportTo(dir) {
  return new Promise((resolve, reject) => {
    // One command string through the shell, so Windows finds firebase.cmd.
    const child = spawn(`firebase emulators:export "${dir}" --project ${project} --force`, {
      cwd: root, shell: true, stdio: ["ignore", "pipe", "pipe"],
    });
    let out = "";
    child.stdout.on("data", (d) => (out += d));
    child.stderr.on("data", (d) => (out += d));
    child.on("error", reject);
    child.on("close", (code) => {
      // On Windows the CLI sometimes crashes while closing, after the export
      // has finished, so trust a complete export over the exit code.
      const complete = out.includes("Export complete") && existsSync(join(dir, "firebase-export-metadata.json"));
      if (code === 0 || complete) resolve();
      else reject(new Error(out.trim().split("\n").slice(-3).join("\n")));
    });
  });
}

async function save() {
  if (!(await emulatorsRunning())) {
    console.log(`${time()}  Emulators aren't running; skipped this save.`);
    return false;
  }
  rmSync(temp, { recursive: true, force: true });
  await exportTo(temp);
  // Swap in the new copy; the old one is kept until the swap has worked.
  rmSync(previous, { recursive: true, force: true });
  if (existsSync(target)) renameSync(target, previous);
  try {
    renameSync(temp, target);
  } catch (e) {
    if (existsSync(previous)) renameSync(previous, target);
    throw e;
  }
  rmSync(previous, { recursive: true, force: true });
  console.log(`${time()}  Saved emulator data to emulator-data/.`);
  return true;
}

let busy = false;

async function saveSafely() {
  if (busy) return false; // the last save is still running
  busy = true;
  try {
    return await save();
  } catch (e) {
    console.error(`${time()}  Save failed; emulator-data/ was left as it was.\n${e.message}`);
    return false;
  } finally {
    busy = false;
  }
}

if (once) {
  process.exit((await saveSafely()) ? 0 : 1);
}

console.log(`Saving ${project} emulator data every ${minutes} minutes. Press Ctrl+C to stop.`);
await saveSafely();
setInterval(saveSafely, minutes * 60_000);
