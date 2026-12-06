# Email relay for the PC audit report

The audit report's **Email report** button asks who to send the report to, the subject and a passcode, then posts
the report here. This small Cloudflare Worker checks the passcode and sends the email through
[Resend](https://resend.com): a summary (what to do, what needs attention, the summary tiles) with the full report
attached.

The Resend key and the passcode are kept as Worker secrets: neither is on the USB or in any report. The passcode is
typed each time and isn't saved.

## What you need

- A domain you own, to send from (eg. `audit@yourdomain.com`).
- A free Resend account, with that domain added and verified (Resend shows the DNS records to add).
  Until a domain is verified, Resend only sends test emails to your own account's address.
- A free Cloudflare account.
- Node.js on the PC you set it up from (`Node.js.cmd` on the USB installs it).

## Set it up

1. In Resend, make an API key with **Sending access** (for your domain only, if you like). Copy it.
2. In `wrangler.toml`, set `FROM_ADDRESS` to who the emails are from, eg. `PC Audit <audit@yourdomain.com>`.
   Optionally set `REPLY_TO`, and `ALLOWED_TO` to only allow sending to some addresses or domains.
3. In this folder, sign in to Cloudflare and put the Worker online:

   ```powershell
   npx wrangler login
   ```

   ```powershell
   npx wrangler deploy
   ```

   It prints the Worker's address, eg. `https://audit-email-relay.<your-name>.workers.dev`.
4. Add the two secrets (each asks for the value). Pick a long passcode (20+ characters; a password manager can make
   one):

   ```powershell
   npx wrangler secret put RESEND_API_KEY
   ```

   ```powershell
   npx wrangler secret put RELAY_PASSCODE
   ```

5. Put the Worker's address in `USB-Tool_Scripts\_Data\Scripts\audit-email.txt`, on a line of its own.
   Reports made after that have a working Email report button (earlier reports don't know the address).

To change the passcode later, run `npx wrangler secret put RELAY_PASSCODE` again.

## Good to know

- The report and its summary pass through Cloudflare and Resend, and Resend keeps a copy of each email it sends
  (see its dashboard).
- Anyone with the passcode can send reports through it to any address, unless `ALLOWED_TO` is set. Keep the passcode
  off the USB and change it if it gets out.
- The report has to be opened on a PC that's online to send it.
- Free plans of both are plenty for this; check their current limits if you send a lot.
