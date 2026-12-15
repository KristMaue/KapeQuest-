// Sends real account emails while KapeQuest runs on the Firebase emulators.
// The Auth emulator never sends email: it only keeps each link. This script
// asks the emulator for new links every few seconds and emails them from a
// Gmail account, with the link pointing at this PC's Tailscale address so it
// opens on testers' phones.
//
//   - Verification emails link straight to the emulator, which verifies the
//     address when the link is opened.
//   - Password-reset emails link to a small page this script serves, because
//     the emulator's own reset link has no form for a new password.
//
// Setup (see docs/SETUP.md):
//   1. Copy functions/email-relay.env.example to functions/email-relay.env.local
//      and fill in GMAIL_USER, GMAIL_APP_PASSWORD and LINK_HOST.
//   2. Start the emulators, then: npm --prefix functions run email-relay
//
// Only links created after the script starts are emailed.

import { readFileSync } from "node:fs";
import { createServer } from "node:http";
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
const project = env.PROJECT_ID || JSON.parse(readFileSync(new URL("../../.firebaserc", import.meta.url))).projects.default;
const authHost = env.AUTH_EMULATOR || "127.0.0.1:9099";
const intervalMs = Number(env.POLL_MS || 3000);
const resetPort = Number(env.RESET_PORT || 9180);

if (!gmailUser || !appPassword || !linkHost) {
  console.error("Set GMAIL_USER, GMAIL_APP_PASSWORD and LINK_HOST in email-relay.env.local.");
  process.exit(1);
}

const transport = nodemailer.createTransport({
  service: "gmail",
  auth: { user: gmailUser, pass: appPassword },
});

const codesUrl = `http://${authHost}/emulator/v1/projects/${project}/oobCodes`;
const resetApi = `http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:resetPassword?key=emulator`;
const relayed = new Set(["VERIFY_EMAIL", "PASSWORD_RESET"]);

async function fetchCodes() {
  const res = await fetch(codesUrl);
  if (!res.ok) throw new Error(`Auth emulator answered ${res.status}`);
  const body = await res.json();
  return (body.oobCodes ?? []).filter((c) => relayed.has(c.requestType));
}

// ---------------------------------------------------------------- emails

const colors = { ink: "#1C1C19", brown: "#3D210E", cream: "#FAF6F2", muted: "#6B5E55" };

function escapeHtml(s) {
  return String(s).replace(/[&<>"']/g, (ch) => `&#${ch.charCodeAt(0)};`);
}

/** Points the emulator's 127.0.0.1 link at the PC's Tailscale address. */
function verifyLink(link) {
  const url = new URL(link);
  url.host = `${linkHost}:${url.port || "9099"}`;
  return url.toString();
}

function resetLink(oobCode) {
  return `http://${linkHost}:${resetPort}/reset?oobCode=${encodeURIComponent(oobCode)}`;
}

function email({ to, subject, heading, intro, button, link, ignore }) {
  const text = [heading, "", intro, link, "", "The link only opens on a phone with Tailscale turned on.", ignore].join("\n");
  const html = `
    <div style="font-family:Arial,sans-serif;max-width:480px;margin:auto;color:${colors.ink}">
      <h2 style="color:${colors.brown}">${heading}</h2>
      <p>${intro}</p>
      <p><a href="${link}" style="display:inline-block;background:${colors.brown};color:${colors.cream};padding:12px 22px;border-radius:24px;text-decoration:none">${button}</a></p>
      <p style="font-size:13px;color:${colors.muted}">The link only opens on a phone with Tailscale turned on.<br>${ignore}</p>
    </div>`;
  return { from: `KapeQuest <${gmailUser}>`, to, subject, text, html };
}

function messageFor(code) {
  if (code.requestType === "PASSWORD_RESET") {
    return email({
      to: code.email,
      subject: "Reset your KapeQuest password",
      heading: "Reset your password",
      intro: "Tap the button to choose a new password for your KapeQuest account.",
      button: "Choose a new password",
      link: resetLink(code.oobCode),
      ignore: "If you didn't ask to reset your password, you can ignore this email.",
    });
  }
  return email({
    to: code.email,
    subject: "Verify your KapeQuest email",
    heading: "Welcome to KapeQuest!",
    intro: "Tap the button to verify your email, then go back to the app and tap the button to continue.",
    button: "Verify my email",
    link: verifyLink(code.oobLink),
    ignore: "If you didn't create a KapeQuest account, you can ignore this email.",
  });
}

// ------------------------------------------------------- reset page

/** Same rules as Validators.password in the app. */
function passwordProblem(p) {
  if (!p) return "Enter a password.";
  if (p.length < 8) return "Use at least 8 characters.";
  if (!/[A-Za-z]/.test(p) || !/\d/.test(p)) return "Mix letters and at least one number.";
  return null;
}

/** Calls the emulator's resetPassword. Without newPassword it only checks the code. */
async function callReset(oobCode, newPassword) {
  const res = await fetch(resetApi, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(newPassword ? { oobCode, newPassword } : { oobCode }),
  });
  const body = await res.json().catch(() => ({}));
  if (!res.ok) throw new Error(body?.error?.message || `Auth emulator answered ${res.status}`);
  return body;
}

function friendlyError(message) {
  if (/OOB_CODE/.test(message)) return "This link has expired or was already used. Ask for a new one from the app.";
  if (/WEAK_PASSWORD/.test(message)) return "That password is too weak. Try a longer one.";
  if (/USER_DISABLED/.test(message)) return "This account has been disabled.";
  return "Something went wrong. Try the link again, or ask for a new one from the app.";
}

function page(title, body) {
  return `<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>${escapeHtml(title)} · KapeQuest</title>
<style>
  body{margin:0;font-family:system-ui,Arial,sans-serif;background:${colors.cream};color:${colors.ink}}
  main{max-width:420px;margin:0 auto;padding:40px 24px}
  h1{color:${colors.brown};font-size:24px;margin:0 0 8px}
  p{line-height:1.5}
  .muted{color:${colors.muted};font-size:14px}
  label{display:block;font-weight:600;margin:18px 0 6px}
  input{box-sizing:border-box;width:100%;padding:12px 14px;font-size:16px;border:1px solid #CDBFB4;border-radius:12px;background:#fff}
  button{margin-top:24px;width:100%;padding:14px;font-size:16px;border:0;border-radius:24px;background:${colors.brown};color:${colors.cream}}
  .error{background:#FBE9E7;color:#8C1D18;padding:10px 14px;border-radius:12px;margin-top:16px}
</style></head>
<body><main>${body}</main></body></html>`;
}

function resetForm(oobCode, email, error) {
  return page(
    "Choose a new password",
    `<h1>Choose a new password</h1>
     <p class="muted">For ${escapeHtml(email)}</p>
     ${error ? `<p class="error">${escapeHtml(error)}</p>` : ""}
     <form method="post" action="/reset">
       <input type="hidden" name="oobCode" value="${escapeHtml(oobCode)}">
       <label for="p">New password</label>
       <input id="p" name="password" type="password" autocomplete="new-password" required minlength="8">
       <label for="c">Confirm new password</label>
       <input id="c" name="confirm" type="password" autocomplete="new-password" required minlength="8">
       <p class="muted">At least 8 characters, with letters and at least one number.</p>
       <button type="submit">Save new password</button>
     </form>`,
  );
}

const message = (title, text) => page(title, `<h1>${escapeHtml(title)}</h1><p>${escapeHtml(text)}</p>`);

function readForm(req) {
  return new Promise((resolve, reject) => {
    let data = "";
    req.on("data", (chunk) => {
      data += chunk;
      if (data.length > 10_000) reject(new Error("Form too large"));
    });
    req.on("end", () => resolve(new URLSearchParams(data)));
    req.on("error", reject);
  });
}

async function handle(req, res) {
  const send = (status, html) => {
    res.writeHead(status, { "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store" });
    res.end(html);
  };
  const url = new URL(req.url, `http://${req.headers.host || "localhost"}`);
  if (url.pathname !== "/reset") return send(404, message("Not found", "This page doesn't exist."));

  if (req.method === "GET") {
    const oobCode = url.searchParams.get("oobCode") || "";
    try {
      const { email } = await callReset(oobCode);
      return send(200, resetForm(oobCode, email));
    } catch (e) {
      return send(400, message("Link not valid", friendlyError(e.message)));
    }
  }

  if (req.method === "POST") {
    const form = await readForm(req);
    const oobCode = form.get("oobCode") || "";
    const password = form.get("password") || "";
    let email = "";
    try {
      ({ email } = await callReset(oobCode));
    } catch (e) {
      return send(400, message("Link not valid", friendlyError(e.message)));
    }
    const problem = passwordProblem(password) || (password !== form.get("confirm") ? "Passwords don’t match." : null);
    if (problem) return send(400, resetForm(oobCode, email, problem));
    try {
      await callReset(oobCode, password);
      console.log(`${new Date().toLocaleTimeString()}  password reset for ${email}`);
      return send(200, message("Password changed", "Go back to KapeQuest and sign in with your new password."));
    } catch (e) {
      return send(400, resetForm(oobCode, email, friendlyError(e.message)));
    }
  }

  res.writeHead(405, { Allow: "GET, POST" });
  res.end();
}

function startResetPage() {
  return new Promise((resolve) => {
    const server = createServer((req, res) =>
      handle(req, res).catch((e) => {
        console.error(`Reset page error: ${e.message}`);
        if (!res.headersSent) res.writeHead(500);
        res.end();
      }),
    );
    server.on("error", (e) => {
      console.error(`Couldn't open the reset page on ${linkHost}:${resetPort}: ${e.message}`);
      console.error("Check LINK_HOST is this PC's Tailscale IP and Tailscale is on, or set RESET_PORT to a free port.");
      process.exit(1);
    });
    // Listen only on the Tailscale address, so only devices in the tailnet can open it.
    server.listen(resetPort, linkHost, resolve);
  });
}

// ---------------------------------------------------------------- main

const seen = new Set();

async function main() {
  await transport.verify().catch((e) => {
    console.error(`Gmail sign-in failed: ${e.message}`);
    console.error("Check GMAIL_USER and GMAIL_APP_PASSWORD (an app password, not your normal password).");
    process.exit(1);
  });
  await startResetPage();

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
  console.log(
    `Email relay running: sending verification and password-reset emails from ${gmailUser}; ` +
      `reset page at http://${linkHost}:${resetPort}/reset.`,
  );

  for (;;) {
    try {
      for (const c of await fetchCodes()) {
        if (seen.has(c.oobCode)) continue;
        seen.add(c.oobCode);
        const kind = c.requestType === "PASSWORD_RESET" ? "password-reset" : "verification";
        try {
          await transport.sendMail(messageFor(c));
          console.log(`${new Date().toLocaleTimeString()}  sent ${kind} email to ${c.email}`);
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
