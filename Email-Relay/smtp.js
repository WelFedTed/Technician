// Sends one email through an SMTP server over TLS (eg. GMX, mail.gmx.com port 465), signing in with a user name
// and password (the account's address and its password).
// connect is Cloudflare's connect() from 'cloudflare:sockets' (passed in, so this can be tested without Cloudflare).

const enc = new TextEncoder();
const dec = new TextDecoder();

export class MailError extends Error {
  constructor(message, step, code) {
    super(message);
    this.step = step;
    this.code = code;
  }
}

function b64(text) {
  const bytes = typeof text === 'string' ? enc.encode(text) : text;
  let bin = '';
  for (let i = 0; i < bytes.length; i += 32768) bin += String.fromCharCode.apply(null, bytes.subarray(i, i + 32768));
  return btoa(bin);
}
function wrap76(s) {
  return (s.match(/.{1,76}/g) || ['']).join('\r\n');
}
// a header value: as it is when it's plain ASCII, else encoded (RFC 2047), in pieces of up to 45 bytes (whole
// characters) so each encoded piece stays under 75 characters, one per line
function headerText(s) {
  if (/^[\x20-\x7e]*$/.test(s)) return s;
  const words = [];
  let cur = '';
  for (const ch of s) {
    if (enc.encode(cur + ch).length > 45) { words.push(cur); cur = ''; }
    cur += ch;
  }
  if (cur) words.push(cur);
  return words.map((w) => '=?UTF-8?B?' + b64(w) + '?=').join('\r\n ');
}
function displayName(name) {
  if (!/^[\x20-\x7e]*$/.test(name)) return headerText(name);
  return '"' + name.replace(/["\\]/g, '\\$&') + '"';
}

// the email itself: the text, and the report attached
export function buildMessage({ from, fromName, to, replyTo, subject, text, attachment }) {
  const boundary = 'audit-' + crypto.randomUUID();
  const domain = from.split('@')[1] || 'localhost';
  const head = [
    'From: ' + (fromName ? displayName(fromName) + ' ' : '') + '<' + from + '>',
    'To: <' + to + '>',
  ];
  if (replyTo) head.push('Reply-To: <' + replyTo + '>');
  head.push(
    'Subject: ' + headerText(subject),
    'Date: ' + new Date().toUTCString().replace(/GMT$/, '+0000'),
    'Message-ID: <' + crypto.randomUUID() + '@' + domain + '>',
    'MIME-Version: 1.0',
  );
  const textPart = ['Content-Type: text/plain; charset=utf-8', 'Content-Transfer-Encoding: base64', '', wrap76(b64(text))];
  if (!attachment) return head.concat(textPart).join('\r\n');
  return head.concat([
    'Content-Type: multipart/mixed; boundary="' + boundary + '"',
    '',
    '--' + boundary,
    ...textPart,
    '--' + boundary,
    'Content-Type: text/html; charset=utf-8; name="' + attachment.filename + '"',
    'Content-Disposition: attachment; filename="' + attachment.filename + '"',
    'Content-Transfer-Encoding: base64',
    '',
    wrap76(attachment.base64),
    '--' + boundary + '--',
    '',
  ]).join('\r\n');
}

export async function sendMail(connect, { host, port, user, pass, to, message, timeoutMs = 25000 }) {
  const socket = connect({ hostname: host, port }, { secureTransport: 'on', allowHalfOpen: false });
  const writer = socket.writable.getWriter();
  const reader = socket.readable.getReader();
  let buf = '';
  let timer;

  // one reply from the server: its lines up to the one with a space after the code ("250 OK")
  async function read() {
    for (;;) {
      const lines = buf.split('\r\n');
      for (let i = 0; i < lines.length - 1; i++) {
        if (/^\d{3}( |$)/.test(lines[i])) {
          buf = lines.slice(i + 1).join('\r\n');
          return { code: Number(lines[i].slice(0, 3)), text: lines.slice(0, i + 1).map((l) => l.slice(4)).join(' ').trim() };
        }
      }
      const { value, done } = await reader.read();
      if (done) throw new MailError('the mail server closed the connection', 'connect');
      buf += dec.decode(value, { stream: true });
    }
  }
  async function step(line, ok, name) {
    if (line !== null) await writer.write(enc.encode(line + '\r\n'));
    const r = await read();
    if (!ok.includes(r.code)) throw new MailError(r.code + ' ' + r.text, name, r.code);
    return r;
  }

  const talk = (async () => {
    await step(null, [220], 'connect');
    await step('EHLO audit-email-relay', [250], 'hello');
    await step('AUTH PLAIN ' + b64('\0' + user + '\0' + pass), [235], 'sign-in');
    await step('MAIL FROM:<' + user + '>', [250], 'from');
    await step('RCPT TO:<' + to + '>', [250, 251], 'to');
    await step('DATA', [354], 'data');
    // (a line starting with a dot gets another, as a lone dot ends the email)
    const body = message.replace(/\r?\n/g, '\r\n').replace(/^\./, '..').replace(/\r\n\./g, '\r\n..');
    await step(body + '\r\n.', [250], 'send');
    try { await step('QUIT', [221], 'quit'); } catch (e) { /* (it's sent; a missing goodbye doesn't matter) */ }
  })();
  talk.catch(() => {}); // (when it times out, what it was waiting for fails later: that's already been reported)
  const timeout = new Promise((_, reject) => {
    timer = setTimeout(() => reject(new MailError('the mail server took too long to answer', 'timeout')), timeoutMs);
  });
  try {
    await Promise.race([talk, timeout]);
  } finally {
    clearTimeout(timer);
    try { await socket.close(); } catch (e) { /* (already closed) */ }
  }
}
