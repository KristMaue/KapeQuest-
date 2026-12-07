/** Minimal RFC 4180 CSV reader/writer for admin import and export. */

export function parseCsv(text: string): string[][] {
  const rows: string[][] = [];
  let row: string[] = [];
  let field = "";
  let quoted = false;
  const s = text.replace(/^﻿/, "");
  for (let i = 0; i < s.length; i++) {
    const c = s[i];
    if (quoted) {
      if (c === '"') {
        if (s[i + 1] === '"') { field += '"'; i++; } else quoted = false;
      } else field += c;
    } else if (c === '"') quoted = true;
    else if (c === ",") { row.push(field); field = ""; }
    else if (c === "\n" || c === "\r") {
      if (c === "\r" && s[i + 1] === "\n") i++;
      row.push(field); field = "";
      if (row.some((f) => f.trim() !== "")) rows.push(row);
      row = [];
    } else field += c;
  }
  row.push(field);
  if (row.some((f) => f.trim() !== "")) rows.push(row);
  return rows;
}

export function toCsv(rows: unknown[][]): string {
  const cell = (v: unknown) => {
    const s = v == null ? "" : String(v);
    return /[",\r\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
  };
  return rows.map((r) => r.map(cell).join(",")).join("\r\n") + "\r\n";
}

const DAYS = ["mon", "tue", "wed", "thu", "fri", "sat", "sun"] as const;
export type Hours = Partial<Record<(typeof DAYS)[number], { open: string; close: string }>>;

/** "mon-fri=07:00-22:00;sat=08:00-23:00" -> hours map. Returns null if malformed. */
export function parseHours(text: string): Hours | null {
  const out: Hours = {};
  const t = text.trim();
  if (!t) return out;
  for (const part of t.split(";").map((p) => p.trim()).filter(Boolean)) {
    const m = /^([a-z]{3})(?:-([a-z]{3}))?=(\d{2}:\d{2})-(\d{2}:\d{2})$/i.exec(part);
    if (!m) return null;
    const a = DAYS.indexOf(m[1].toLowerCase() as (typeof DAYS)[number]);
    const b = m[2] ? DAYS.indexOf(m[2].toLowerCase() as (typeof DAYS)[number]) : a;
    if (a < 0 || b < 0 || b < a || !validTime(m[3]) || !validTime(m[4])) return null;
    for (let d = a; d <= b; d++) out[DAYS[d]] = { open: m[3], close: m[4] };
  }
  return out;
}

export function formatHours(h: Hours | undefined): string {
  if (!h) return "";
  return DAYS.filter((d) => h[d]).map((d) => `${d}=${h[d]!.open}-${h[d]!.close}`).join(";");
}

function validTime(t: string): boolean {
  const [hh, mm] = t.split(":").map(Number);
  return hh >= 0 && hh <= 24 && mm >= 0 && mm < 60 && !(hh === 24 && mm > 0);
}

export const AMENITIES = ["wifi", "quiet", "outlets"] as const;
