// Sends real verification emails while KapeQuest runs on the Firebase
// emulators. The Auth emulator never sends email: it only keeps each link.
// This script asks the emulator for new verification links every few
// seconds and emails them from a Gmail account, with the link pointing at
// this PC's Tailscale address so it opens on testers' phones.
//
// Setup (see docs/SETUP.md):
//   1. Copy functions/email-relay.env.example to functions/email-relay.env.local
//      and fill in GMAIL_USER, GMAIL_APP_PASSWORD and LINK_HOST.
//   2. Start the emulators, then: npm --prefix functions run email-relay
//
// Only links created after the script starts are emailed.

import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import nodemailer from "nodemailer";

const envPath = fileURLToPath(new URL("../email-relay.env.local", import.meta.url));

function loadEnv(path) {
  let text;
  try {
    text = readFileSync(path, "utf8");
  } catch {
    console.error(`Missing ${path}. Copy email-relay.env.example to email-relay.env.local and fill it in.`);
    process.exit(1);
  }
  const env = {};
  for (const line of text.split(/\r?\n/)) {
    const m = line.match(/^\s*([A-Z_]+)\s*=\s*(.*?)\s*$/);
    if (m) env[m[1]] = m[2].replace(/^["']|["']$/g, "");
  }
  return env;
}

const env = loadEnv(envPath);
const gmailUser = env.GMAIL_USER;
const appPassword = (env.GMAIL_APP_PASSWORD ?? "").replace(/\s+/g, "");
const linkHost = env.LINK_HOST;
const project = env.PROJECT_ID || "demo-kapequest";
const authHost = env.AUTH_EMULATOR || "127.0.0.1:9099";
const intervalMs = Number(env.POLL_MS || 3000);

if (!gmailUser || !appPassword || !linkHost) {
  console.error("Set GMAIL_USER, GMAIL_APP_PASSWORD and LINK_HOST in email-relay.env.local.");
  process.exit(1);
}

const transport = nodemailer.createTransport({
  service: "gmail",
  auth: { user: gmailUser, pass: appPassword },
});

const codesUrl = `http://${authHost}/emulator/v1/projects/${project}/oobCodes`;

async function fetchCodes() {
  const res = await fetch(codesUrl);
  if (!res.ok) throw new Error(`Auth emulator answered ${res.status}`);
  const body = await res.json();
  return (body.oobCodes ?? []).filter((c) => c.requestType === "VERIFY_EMAIL");
}

/** Points the emulator's 127.0.0.1 link at the PC's Tailscale address. */
function phoneLink(link) {
  const url = new URL(link);
  url.host = `${linkHost}:${url.port || "9099"}`;
  return url.toString();
}

function message(to, link) {
  const text = [
    "Welcome to KapeQuest!",
    "",
    "Tap the link below to verify your email, then go back to the app and tap the button to continue:",
    link,
    "",
    "The link only opens on a phone with Tailscale turned on.",
    "If you didn't create a KapeQuest account, you can ignore this email.",
  ].join("\n");
  const html = `
    <div style="font-family:Arial,sans-serif;max-width:480px;margin:auto;color:#1C1C19">
      <h2 style="color:#3D210E">Welcome to KapeQuest!</h2>
      <p>Tap the button to verify your email, then go back to the app and tap the button to continue.</p>
      <p><a href="${link}" style="display:inline-block;background:#3D210E;color:#FAF6F2;padding:12px 22px;border-radius:24px;text-decoration:none">Verify my email</a></p>
      <p style="font-size:13px;color:#6B5E55">The link only opens on a phone with Tailscale turned on.<br>
      If you didn't create a KapeQuest account, you can ignore this email.</p>
    </div>`;
  return {
    from: `KapeQuest <${gmailUser}>`,
    to,
    subject: "Verify your KapeQuest email",
    text,
    html,
  };
}

const seen = new Set();

async function main() {
  await transport.verify().catch((e) => {
    console.error(`Gmail sign-in failed: ${e.message}`);
    console.error("Check GMAIL_USER and GMAIL_APP_PASSWORD (an app password, not your normal password).");
    process.exit(1);
  });

  // Links that already exist were made before this run: don't email them.
  for (;;) {
    try {
      for (const c of await fetchCodes()) seen.add(c.oobCode);
      break;
    } catch (e) {
      console.log(`Waiting for the Auth emulator at ${authHost} (${e.message})…`);
      await new Promise((r) => setTimeout(r, 5000));
    }
  }
  console.log(`Email relay running: sending verification links from ${gmailUser} with links to ${linkHost}.`);

  for (;;) {
    try {
      for (const c of await fetchCodes()) {
        if (seen.has(c.oobCode)) continue;
        seen.add(c.oobCode);
        try {
          await transport.sendMail(message(c.email, phoneLink(c.oobLink)));
          console.log(`${new Date().toLocaleTimeString()}  sent verification email to ${c.email}`);
        } catch (e) {
          console.error(`Couldn't email ${c.email}: ${e.message}`);
        }
      }
    } catch (e) {
      console.error(`Can't reach the Auth emulator: ${e.message}`);
    }
    await new Promise((r) => setTimeout(r, intervalMs));
  }
}

main();
