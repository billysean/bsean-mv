// Supabase Edge Function: foodtruck-order
// The order form calls this. It checks the order, saves it to public.foodtruck_orders,
// and emails the customer an automatic "we've received your order" confirmation
// from your Spacemail mailbox.
//
// Deploy with "Verify JWT" turned OFF (the site's publishable key is not a JWT).
//
// Secrets to set in Supabase → Edge Functions → Secrets:
//   SMTP_HOST   mail.spacemail.com
//   SMTP_PORT   465   (Supabase blocks ports 25 and 587)
//   SMTP_USER   bsean@buildmomentum.xyz
//   SMTP_PASS   that mailbox's password
//   ORDER_EMAIL_FROM  (optional) sender name/address — defaults to "Food Truck <SMTP_USER>"
//   ORDER_EMAIL_BCC   (optional) also send yourself a copy of every confirmation, e.g. bsean@buildmomentum.xyz
// SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are provided by Supabase automatically.
//
// Visitors give an email, a WhatsApp number, or both. The confirmation email is only sent
// when there's an email; WhatsApp-only orders are just saved (reply from the admin panel).
//
// Anti-abuse: because this emails whatever address a visitor types, the email never repeats
// the visitor's free-text notes, only lists dishes that really exist on your menu, and is
// rate-limited (3 per address per 10 minutes, 30 in total per hour).

import { SMTPClient } from "https://deno.land/x/denomailer@1.6.0/mod.ts";

const env = (k: string): string | undefined =>
  (globalThis as any).Deno?.env.get(k) ?? (globalThis as any).process?.env[k];

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...CORS, "Content-Type": "application/json" } });

const esc = (s: unknown) =>
  String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));

const EMAIL_RE = /^[^\s@<>,;]+@[^\s@<>,;]+\.[^\s@<>,;]+$/;

type Order = { name: string; email: string | null; whatsapp: string | null; dishes: string[]; message: string };
type Menu = { names: string[]; emoji: Record<string, string>; chef: string };
type Mail = { from: string; to: string; bcc?: string; replyTo: string; subject: string; text: string; html: string };

// ---------- Database (server-side key, never in the page) ----------
function db(path: string, init: RequestInit = {}) {
  const url = env("SUPABASE_URL"), key = env("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) throw new Error("SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY missing");
  return fetch(`${url}/rest/v1/${path}`, {
    ...init,
    headers: { apikey: key, Authorization: `Bearer ${key}`, "Content-Type": "application/json", ...(init.headers ?? {}) },
  });
}

export async function loadMenu(): Promise<Menu> {
  const [dishes, profile] = await Promise.all([
    db("foodtruck_dishes?select=name,emoji").then((r) => (r.ok ? r.json() : [])),
    db("foodtruck_profile?select=name&limit=1").then((r) => (r.ok ? r.json() : [])),
  ]);
  return {
    names: dishes.map((d: any) => d.name),
    emoji: Object.fromEntries(dishes.map((d: any) => [d.name, d.emoji])),
    chef: profile[0]?.name || "The Chef",
  };
}

export async function saveOrder(o: Order): Promise<{ id: unknown }> {
  const r = await db("foodtruck_orders", { method: "POST", headers: { Prefer: "return=representation" }, body: JSON.stringify(o) });
  if (!r.ok) throw new Error(`Save failed: ${r.status} ${await r.text()}`);
  return (await r.json())[0];
}

async function count(query: string): Promise<number> {
  const r = await db(`foodtruck_orders?select=id&${query}`);
  return r.ok ? (await r.json()).length : 0;
}
export async function tooMany(o: Pick<Order, "email" | "whatsapp">): Promise<boolean> {
  const tenMin = new Date(Date.now() - 10 * 60e3).toISOString(), hour = new Date(Date.now() - 60 * 60e3).toISOString();
  const who = o.email ? `email=eq.${encodeURIComponent(o.email)}` : `whatsapp=eq.${encodeURIComponent(o.whatsapp ?? "")}`;
  const [mine, all] = await Promise.all([
    count(`${who}&created_at=gte.${tenMin}`),
    count(`created_at=gte.${hour}`),
  ]);
  return mine >= 3 || all >= 30;
}

// ---------- Order checks ----------
export function validate(input: any, menu: Menu): string | Order {
  if (!input || typeof input !== "object") return "Invalid request";
  if (input._gotcha) return "spam";
  const name = String(input.name ?? "").replace(/\s+/g, " ").trim();
  const email = String(input.email ?? "").trim();
  const waRaw = String(input.whatsapp ?? "").trim(), waDigits = waRaw.replace(/\D/g, "");
  const message = String(input.message ?? "").trim();
  const picked = Array.isArray(input.dishes) ? input.dishes.map((d: unknown) => String(d).trim()) : [];
  const dishes = menu.names.length ? picked.filter((d: string) => menu.names.includes(d)) : picked.slice(0, 5).map((d: string) => d.slice(0, 60));
  if (!name || name.length > 80) return "Please enter your name (up to 80 characters).";
  if (!email && !waRaw) return "Please add your email or WhatsApp number so we can reach you.";
  if (email && (!EMAIL_RE.test(email) || email.length > 254)) return "Please enter a valid email.";
  if (waRaw && (waDigits.length < 8 || waDigits.length > 15 || /[^\d\s()+.-]/.test(waRaw)))
    return "Please enter a valid WhatsApp number, with country code.";
  if (!message || message.length > 5000) return "Please add some order notes (up to 5000 characters).";
  return { name, email: email || null, whatsapp: waRaw ? `+${waDigits}` : null, message, dishes: [...new Set(dishes)] as string[] };
}

// ---------- The confirmation email ----------
export function buildConfirmation(o: Order, id: unknown, menu: Menu): Mail {
  const user = env("SMTP_USER") ?? "";
  const firstName = o.name.split(" ")[0];
  const dishes = o.dishes.length ? o.dishes : ["Chef’s choice"];
  const list = dishes.map((d) => `${menu.emoji[d] ?? "🍽️"} ${d}`);
  const ref = `#${String(id).padStart(4, "0")}`;
  return {
    from: env("ORDER_EMAIL_FROM") || `Food Truck <${user}>`,
    to: o.email!,
    bcc: env("ORDER_EMAIL_BCC") || undefined,
    replyTo: user,
    subject: `Order ${ref} received — we're firing up the grill 🔥`,
    text:
      `Hi ${firstName},\n\n` +
      `Thanks for your order! We've received it and started preparing:\n\n` +
      list.map((l) => `  • ${l}`).join("\n") +
      `\n\nWe'll be in touch at this email address soon. Just reply to this email if you'd like to add anything.\n\n` +
      `— ${menu.chef}\nOrder ${ref}\n`,
    html: `
<div style="background:#1a1030;padding:24px 12px">
  <div style="font-family:Georgia,serif;max-width:520px;margin:auto;background:#f2e2c0;border:10px solid #7a4a24;border-radius:4px;padding:28px 26px;color:#3a2a1c">
    <p style="margin:0;font:12px 'Courier New',monospace;letter-spacing:.14em;text-transform:uppercase;border-bottom:2px solid #b5352b;padding-bottom:6px">🛎️ Order ${esc(ref)} · Received</p>
    <h1 style="margin:18px 0 6px;font-size:30px;line-height:1.1">Thanks, ${esc(firstName)}!</h1>
    <p style="margin:0 0 18px;font-size:16px;line-height:1.5">We've got your order and the grill is fired up. We've started preparing:</p>
    <table role="presentation" style="width:100%;border-collapse:collapse;margin:0 0 18px">
      ${list.map((l) => `<tr><td style="padding:8px 0;border-bottom:1px dashed #b89a6e;font-size:18px">${esc(l)}</td></tr>`).join("")}
    </table>
    <p style="margin:0 0 18px;font-size:16px;line-height:1.5">We'll be in touch at this email address soon. Want to add anything? Just reply to this email.</p>
    <p style="margin:0;font-size:18px;font-style:italic;color:#2f4f8a">— ${esc(menu.chef)}</p>
  </div>
  <p style="text-align:center;margin:14px 0 0;font:12px Arial,sans-serif;color:#bfa985">Good food · Good mood · Together</p>
</div>`,
  };
}

export async function sendMail(m: Mail): Promise<void> {
  const client = new SMTPClient({
    connection: {
      hostname: env("SMTP_HOST") || "mail.spacemail.com",
      port: Number(env("SMTP_PORT") || 465),
      tls: true,
      auth: { username: env("SMTP_USER")!, password: env("SMTP_PASS")! },
    },
  });
  try {
    await client.send({
      from: m.from, to: m.to, ...(m.bcc ? { bcc: m.bcc } : {}), replyTo: m.replyTo,
      subject: m.subject, content: m.text, html: m.html,
    });
  } finally {
    await client.close();
  }
}

// ---------- Request handler ----------
export async function handler(req: Request, deps = { loadMenu, saveOrder, tooMany, sendMail }): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return json(405, { error: "POST only" });

  let input: unknown;
  try { input = await req.json(); } catch { return json(400, { error: "Invalid JSON" }); }

  let menu: Menu;
  try { menu = await deps.loadMenu(); } catch (e) { console.error(e); menu = { names: [], emoji: {}, chef: "The Chef" }; }

  const order = validate(input, menu);
  if (order === "spam") return json(200, { saved: false, emailed: false });   // quietly ignore bots
  if (typeof order === "string") return json(400, { error: order });

  if (await deps.tooMany(order)) return json(429, { error: "Too many orders right now — please try again in a few minutes." });

  let row;
  try { row = await deps.saveOrder(order); }
  catch (e) { console.error(e); return json(500, { error: "Could not save the order" }); }

  // WhatsApp-only order: nothing to email.
  if (!order.email) return json(200, { saved: true, emailed: false, id: row.id });

  // The order is saved even if the email fails; the visitor still sees a success message.
  try {
    await deps.sendMail(buildConfirmation(order, row.id, menu));
    return json(200, { saved: true, emailed: true, id: row.id });
  } catch (e) {
    console.error("SMTP error:", e);
    return json(200, { saved: true, emailed: false, id: row.id });
  }
}

if ((globalThis as any).Deno?.serve) (globalThis as any).Deno.serve((req: Request) => handler(req));
