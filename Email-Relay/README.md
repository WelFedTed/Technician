# Email relay for the PC audit report

The audit report's **Email report** button asks who to send the report to, the subject and a passcode, then posts
the report here. This small Cloudflare Worker checks the passcode and sends the email through a mail account (a free
GMX account) over SMTP: a summary (what to do, what needs attention, the summary tiles) with the full report
attached.

The mail account's password and the passcode are kept as Worker secrets: they're never on the USB, in GitHub (this
repo is public) or in any report. The passcode is typed each time and isn't saved.

Files: `worker.js` (the Worker), `relay.js` (checks what the report sends), `smtp.js` (sends the email),
`wrangler.toml` (its settings).

## What you need

- A free GMX account just for this (eg. `yourname.pcaudit@gmx.com`), so your own account's never involved.
- A free Cloudflare account.
- Node.js on the PC you set it up from (`Node.js.cmd` on the USB installs it).

## 1. The GMX account

1. Make the new account at <https://www.gmx.com> (a `@gmx.com` address).
2. Sign in, open **Settings > POP3 & IMAP**, and turn on access through other programs (it's off to start with).
   GMX turns it off again after a long time unused: if sending stops working, turn it back on there.
3. Its password is what the relay signs in with. If you turn on two-factor sign-in for the account, make an
   application-specific password in its security settings and use that instead.

For a `@gmx.net` or `@gmx.de` account, set `SMTP_HOST` to `mail.gmx.net` in `wrangler.toml`.

## 2. Put the relay online

In this folder (`Email-Relay`):

1. Sign in to Cloudflare (a browser window opens to allow it):

   ```powershell
   npx wrangler login
   ```

2. Put the Worker online. If it asks to register a `workers.dev` subdomain, pick a name:

   ```powershell
   npx wrangler deploy
   ```

   It prints the Worker's address, eg. `https://audit-email-relay.<your-name>.workers.dev`.
3. Add the three secrets. Each asks for the value; type or paste it there (it isn't shown or saved anywhere else):

   ```powershell
   npx wrangler secret put SMTP_USER
   ```

   (the GMX address)

   ```powershell
   npx wrangler secret put SMTP_PASS
   ```

   (its password)

   ```powershell
   npx wrangler secret put RELAY_PASSCODE
   ```

   (a long passcode, 20+ characters, that you'll type in reports; a password manager can make one)

## 3. Tell the audit where it is

Put the Worker's address in `USB-Tool_Scripts\_Data\Scripts\audit-email.txt`, on a line of its own. Reports made
after that have a working Email report button (earlier reports don't know the address).

## Changing things

- The passcode: `npx wrangler secret put RELAY_PASSCODE` again.
- The name emails are from, who replies go to, or only allowing some addresses: `FROM_NAME`, `REPLY_TO` and
  `ALLOWED_TO` in `wrangler.toml`, then `npx wrangler deploy`.
- Another mail account: `SMTP_HOST` and `SMTP_PORT` in `wrangler.toml` (it must use TLS from the start, like
  port 465), then `npx wrangler deploy`, and its address and password as `SMTP_USER` and `SMTP_PASS`. Gmail
  (`smtp.gmail.com`, with an app password) and Yahoo (`smtp.mail.yahoo.com`, with an app password) work this way;
  Outlook.com and Hotmail accounts no longer allow it.

## Good to know

- The mail account may keep a copy of each email it sends, with the report attached: keep its password safe.
- Free accounts have a daily sending limit; plenty for this, but bulk sending would get it blocked.
- If it stops sending, sign in to the GMX account: check that POP3 & IMAP access is still on, and look for a
  security message. If you change its password, run `npx wrangler secret put SMTP_PASS` again.
- Anyone with the passcode can send reports through it to any address, unless `ALLOWED_TO` is set. Keep the passcode
  off the USB and change it if it gets out.
- The report has to be opened on a PC that's online to send it.
