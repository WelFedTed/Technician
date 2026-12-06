// The relay's work: check what the report posted (passcode, address, subject, the report), then send the email
// through the mail account (see smtp.js). connect is Cloudflare's connect(), passed in by worker.js.

import { buildMessage, sendMail, MailError } from './smtp.js';

const MAX_BODY = 20 * 1024 * 1024; // the most it takes in one post (the report is attached as base64)
const MAX_TEXT = 200 * 1024; // the summary in the email's text

const CORS = {
  // reports are opened from files (origin "null"), so any origin may post; the passcode is what protects it
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type',
  'Access-Control-Max-Age': '86400',
};

function reply(status, message, extra) {
  return new Response(JSON.stringify(Object.assign({ ok: status === 200, message }, extra || {})), {
    status,
    headers: Object.assign({ 'Content-Type': 'application/json' }, CORS),
  });
}

// compares two strings in a time that doesn't depend on where they differ (so the passcode can't be
// guessed a character at a time)
async function sameSecret(a, b) {
  const enc = new TextEncoder();
  const [x, y] = await Promise.all([
    crypto.subtle.digest('SHA-256', enc.encode(String(a))),
    crypto.subtle.digest('SHA-256', enc.encode(String(b))),
  ]);
  const p = new Uint8Array(x), q = new Uint8Array(y);
  let diff = 0;
  for (let i = 0; i < p.length; i++) diff |= p[i] ^ q[i];
  return diff === 0;
}

const EMAIL = /^[^\s@<>()",;:\\[\]]+@[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?)+$/;

function allowedTo(to, list) {
  if (!list || !String(list).trim()) return true;
  const addr = to.toLowerCase(), domain = addr.split('@')[1];
  return String(list).split(',').map((s) => s.trim().toLowerCase()).filter(Boolean)
    .some((a) => (a.includes('@') ? a === addr : a.replace(/^@/, '') === domain));
}

export async function handle(request, env, connect) {
  if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
  if (request.method !== 'POST') return reply(405, 'This only sends audit reports (POST).');
  if (!env.SMTP_USER || !env.SMTP_PASS || !env.RELAY_PASSCODE) {
    return reply(500, "The email relay isn't set up yet (SMTP_USER, SMTP_PASS and RELAY_PASSCODE are needed).");
  }
  const size = Number(request.headers.get('Content-Length') || 0);
  if (size > MAX_BODY) return reply(413, 'The report is too big to send.');

  let d;
  try {
    const raw = await request.text();
    if (raw.length > MAX_BODY) return reply(413, 'The report is too big to send.');
    d = JSON.parse(raw);
  } catch (e) {
    return reply(400, "That isn't a report from the audit.");
  }
  if (!d || typeof d !== 'object') return reply(400, "That isn't a report from the audit.");

  if (!(await sameSecret(d.passcode || '', env.RELAY_PASSCODE))) return reply(401, 'Wrong passcode.');

  const to = String(d.to || '').trim();
  if (to.length > 254 || !EMAIL.test(to)) return reply(400, "That email address doesn't look right.");
  if (!allowedTo(to, env.ALLOWED_TO)) return reply(403, "This relay isn't allowed to send to that address.");

  const subject = String(d.subject || '').replace(/[\r\n\t]+/g, ' ').trim().slice(0, 200);
  if (!subject) return reply(400, 'The subject is empty.');
  const text = String(d.text || '').slice(0, MAX_TEXT) || 'The PC audit report is attached.';

  let attachment = null;
  if (d.report) {
    const content = String(d.report);
    if (!/^[A-Za-z0-9+/]+={0,2}$/.test(content)) return reply(400, "The attached report couldn't be read.");
    let filename = String(d.filename || 'Audit report.html').replace(/[^\w.\- ()]+/g, '_').slice(0, 120);
    if (!/\.html?$/i.test(filename)) filename += '.html';
    attachment = { filename, base64: content };
  }

  const from = String(env.SMTP_USER).trim();
  const message = buildMessage({
    from, fromName: env.FROM_NAME || 'PC Audit', to, replyTo: env.REPLY_TO || '', subject, text, attachment,
  });
  try {
    await sendMail(connect, {
      host: env.SMTP_HOST || 'mail.gmx.com', port: Number(env.SMTP_PORT || 465),
      user: from, pass: String(env.SMTP_PASS), to, message,
    });
  } catch (e) {
    if (e instanceof MailError && e.step === 'sign-in') {
      // (with the mail server's own reply, which says why: eg. a wrong password, or the account blocked)
      return reply(502, "The mail account wouldn't let the relay sign in. Check SMTP_USER and SMTP_PASS, and that POP3 & IMAP access is on in the mail account's settings. The mail server said: " + e.message);
    }
    if (e instanceof MailError && e.step === 'to') return reply(502, 'The mail account turned down that address: ' + e.message);
    return reply(502, "Couldn't send it through the mail account: " + (e && e.message ? e.message : String(e)));
  }
  return reply(200, 'Sent to ' + to + '.');
}
