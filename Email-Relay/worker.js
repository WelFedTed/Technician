// Email relay for the PC audit report (a Cloudflare Worker)
// ------------------------------------------------------------------------------------------------
// The report's "Email report" button posts here: who to send it to, the subject, a summary, the report
// itself (attached as an HTML file) and the passcode. This checks the passcode, then sends the email
// through Resend (resend.com). The Resend key and the passcode are kept as Worker secrets, so neither
// is on the USB or in any report. Setup: see README.md.
//
// Settings (wrangler.toml [vars], or the Worker's Settings > Variables):
//   FROM_ADDRESS     who the email is from, eg. "PC Audit <audit@example.com>" (a domain verified in Resend)
//   REPLY_TO         optional: where replies go
//   ALLOWED_TO       optional: the only addresses or domains it sends to, comma-separated,
//                    eg. "me@example.com, example.org" (leave it out to allow any address)
// Secrets (npx wrangler secret put NAME):
//   RESEND_API_KEY   the Resend API key
//   RELAY_PASSCODE   the passcode typed in the report (make it long: 20+ characters)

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

export default {
  async fetch(request, env) {
    if (request.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
    if (request.method !== 'POST') return reply(405, 'This only sends audit reports (POST).');
    if (!env.RESEND_API_KEY || !env.RELAY_PASSCODE || !env.FROM_ADDRESS) {
      return reply(500, "The email relay isn't set up yet (RESEND_API_KEY, RELAY_PASSCODE and FROM_ADDRESS are needed).");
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
    const text = String(d.text || '').slice(0, MAX_TEXT);

    const email = { from: env.FROM_ADDRESS, to: [to], subject, text: text || 'The PC audit report is attached.' };
    if (env.REPLY_TO) email.reply_to = env.REPLY_TO;
    if (d.report) {
      const content = String(d.report);
      if (!/^[A-Za-z0-9+/]+={0,2}$/.test(content)) return reply(400, "The attached report couldn't be read.");
      let filename = String(d.filename || 'Audit report.html').replace(/[^\w.\- ()]+/g, '_').slice(0, 120);
      if (!/\.html?$/i.test(filename)) filename += '.html';
      email.attachments = [{ filename, content }];
    }

    let res;
    try {
      res = await fetch('https://api.resend.com/emails', {
        method: 'POST',
        headers: { Authorization: 'Bearer ' + env.RESEND_API_KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify(email),
      });
    } catch (e) {
      return reply(502, "Couldn't reach the email service (Resend). Try again in a minute.");
    }
    let out = {};
    try { out = await res.json(); } catch (e) { /* (no details) */ }
    if (!res.ok) return reply(502, 'The email service turned it down: ' + (out.message || out.name || ('error ' + res.status)));
    return reply(200, 'Sent to ' + to + '.', { id: out.id || '' });
  },
};
