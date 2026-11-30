You have access to my Fastmail account through MCP. I want my Inbox cleaned up with **fixed, deterministic rules: no judgment calls**. Anything the rules don't clearly match stays in the Inbox; I'll handle that part separately later.

## The rules (apply exactly, in this order)

A message is **automated** if ANY of these hold:
- it has a `List-Unsubscribe` or `List-Id` header
- its `Precedence` header contains `bulk`, `list` or `junk`
- it has an `Auto-Submitted` header whose value isn't `no`
- the local part of the From address (the bit before @) starts with one of: `noreply`, `no-reply`, `donotreply`, `do-not-reply`, `notification`, `notify`, `alert`, `update`, `mailer-daemon`, `postmaster`, `bounce`, `automated`, `system`

Not automated → **personal: leave it in the Inbox.**

Automated messages go to the first matching folder:
1. **Receipts**: subject contains (case-insensitive) any of: `receipt`, `invoice`, `your order`, `order confirmation`, `order confirmed`, `order #`, `order number`, `payment received`, `payment confirmation`, `payment successful`, `has shipped`, `shipping confirmation`, `out for delivery`, `was delivered`, `refund`
2. **Notifications**: has the `Auto-Submitted` header (not `no`) or the no-reply style sender above
3. **Newsletters**: everything else that's automated

## Steps

1. **Check your tools.** Tell me which Fastmail operations you have: list mailboxes, search/query, read message headers, move messages, create mailboxes, and manage Sieve/filter rules. If you **can't read raw headers** (List-Unsubscribe, List-Id, Precedence, Auto-Submitted), say so and stop. Don't guess from sender names or subjects alone.
2. **Folders.** Create top-level `Receipts`, `Notifications` and `Newsletters` if they don't exist. Don't create or touch anything else.
3. **Dry run (no moves yet).** Classify **every message in the Inbox only** (read or unread). Report:
   - total scanned, and the count per folder plus the count staying in the Inbox
   - for each folder: the top 15 senders by count, and 5 example subjects
   - any sender whose mail splits across several folders
   Then **stop and wait for my go-ahead.** I may name senders to keep in the Inbox (VIPs); exclude those from every move.
4. **Move in batches of 100** after I approve. After each batch, report the running totals. Keep a log of message IDs moved per batch (so it can be undone) and give it to me at the end. If anything errors, stop and tell me; don't retry blindly.
5. **Server rule for new mail.** If you can manage Sieve or filter rules, show me the script below (with any VIP lines added at the top) and install it only after I confirm. If you can't, just tell me and I'll paste it into Settings → Filters & Rules myself.

## Hard limits

- Only move messages **out of the Inbox into these three folders**. Never delete, archive elsewhere, mark read/unread, flag, reply, send, or unsubscribe.
- Don't touch other folders, Sent, Drafts, or any existing rules unless I say so.
- Ask before any bulk action. When unsure about a message, it stays in the Inbox.

## Final report

Counts moved per folder, what stayed, the undo log, and two short lists for me to decide on: **possible VIPs** (personal-looking senders that landed in a folder) and **top unsubscribe candidates** (highest-volume senders in Newsletters).

## Sieve script for step 5

```sieve
require ["fileinto", "mailbox"];

if anyof (
  exists "List-Unsubscribe",
  exists "List-Id",
  header :contains "Precedence" ["bulk", "list", "junk"],
  allof (exists "Auto-Submitted", not header :is "Auto-Submitted" "no"),
  address :localpart :matches "from" ["noreply*", "no-reply*", "donotreply*", "do-not-reply*",
    "notification*", "notify*", "alert*", "update*", "mailer-daemon*", "postmaster*",
    "bounce*", "automated*", "system*"]
) {
  if header :contains "subject" ["receipt", "invoice", "your order", "order confirmation",
      "order confirmed", "order #", "order number", "payment received",
      "payment confirmation", "payment successful", "has shipped",
      "shipping confirmation", "out for delivery", "was delivered", "refund"] {
    fileinto :create "INBOX.Receipts";
    stop;
  }
  if anyof (
    allof (exists "Auto-Submitted", not header :is "Auto-Submitted" "no"),
    address :localpart :matches "from" ["noreply*", "no-reply*", "donotreply*", "do-not-reply*",
      "notification*", "notify*", "alert*", "update*", "mailer-daemon*", "postmaster*",
      "bounce*", "automated*", "system*"]
  ) {
    fileinto :create "INBOX.Notifications";
    stop;
  }
  fileinto :create "INBOX.Newsletters";
  stop;
}
```
