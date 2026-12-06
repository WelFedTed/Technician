// Email relay for the PC audit report (a Cloudflare Worker)
// ------------------------------------------------------------------------------------------------
// The report's "Email report" button posts here: who to send it to, the subject, a summary, the report
// itself (attached as an HTML file) and the passcode. This checks the passcode, then sends the email
// through a mail account (a free GMX account by default) over SMTP. The account's password and the
// passcode are kept as Worker secrets, so neither is on the USB, in GitHub or in any report.
// Setup: see README.md.
//
// Secrets (npx wrangler secret put NAME):
//   SMTP_USER        the mail account's address, eg. yourname.pcaudit@gmx.com
//   SMTP_PASS        its password (or an app password, if it has two-factor sign-in turned on)
//   RELAY_PASSCODE   the passcode typed in the report (make it long: 20+ characters)
// Settings (wrangler.toml [vars]):
//   FROM_NAME        the name the emails are from, eg. "PC Audit"
//   REPLY_TO         optional: where replies go
//   ALLOWED_TO       optional: the only addresses or domains it sends to, comma-separated
//   SMTP_HOST, SMTP_PORT  the mail server (default mail.gmx.com, 465; it must use TLS from the start)

import { connect } from 'cloudflare:sockets';
import { handle } from './relay.js';

export default {
  fetch(request, env) {
    return handle(request, env, connect);
  },
};
