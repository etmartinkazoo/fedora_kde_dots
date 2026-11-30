# Fastmail server-side sorting: same deterministic rules as the
# batch-lownoise Thunderbird extension (files/thunderbird/batch-lownoise).
# Paste into Fastmail: Settings -> Filters & Rules -> Edit custom Sieve code.
# Personal mail is never moved; only automated mail is sorted.
# VIP senders: add an `if address :is "from" ["a@b.com"] { keep; stop; }` above.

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
