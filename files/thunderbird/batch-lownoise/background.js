"use strict";
// Batch & Low Noise: deterministic inbox rules. All tunables are in config.json.
//
// New inbox mail (unread, not from a VIP):
//   automated + receipt subject      -> Receipts
//   automated + no-reply/auto sender -> Notifications
//   other automated (bulk/list mail) -> Newsletters
//   personal                         -> Held, moved back to the Inbox at releaseTimes
// "Automated" means it has List-Unsubscribe / List-Id / Precedence: bulk|list,
// an Auto-Submitted header, or a no-reply style sender. Personal mail is never
// sorted away, only delayed. The toolbar button delivers held mail at once.

const TAG = "[batch-lownoise]";
const RELEASED_TTL_MS = 30 * 24 * 3600 * 1000;

// ---- config and state -------------------------------------------------------

let configPromise = null;
function getConfig() {
  configPromise ??= fetch(messenger.runtime.getURL("config.json")).then((r) => r.json());
  return configPromise;
}

async function getState() {
  const s = await messenger.storage.local.get(["lastRelease", "released"]);
  return { lastRelease: s.lastRelease ?? 0, released: s.released ?? {} };
}

async function saveReleased(released) {
  const cutoff = Date.now() - RELEASED_TTL_MS;
  for (const [id, ts] of Object.entries(released)) if (ts < cutoff) delete released[id];
  await messenger.storage.local.set({ released });
}

// Serialize all work so mail events, alarms and clicks never interleave.
let queue = Promise.resolve();
function enqueue(fn) {
  const run = queue.then(fn);
  queue = run.catch((e) => console.error(TAG, e));
  return run;
}

// ---- folders and messages ---------------------------------------------------

async function subFolders(folder) {
  return folder.subFolders ?? (await messenger.folders.getSubFolders(folder.id, false));
}

function isInbox(folder) {
  return folder.type === "inbox" || (folder.specialUse ?? []).includes("inbox");
}

async function findInbox(account) {
  const stack = [...(await subFolders(account.rootFolder))];
  while (stack.length) {
    const f = stack.shift();
    if (isInbox(f)) return f;
    stack.push(...(await subFolders(f)));
  }
  return null;
}

async function topLevelFolder(accountId, name, create) {
  const account = await messenger.accounts.get(accountId, false);
  const found = (await subFolders(account.rootFolder)).find((f) => f.name === name);
  if (found || !create) return found ?? null;
  console.info(TAG, `creating folder "${name}" in ${account.name}`);
  return messenger.folders.create(account.rootFolder.id, name);
}

async function listAll(folderId) {
  let page = await messenger.messages.list(folderId);
  const out = [...page.messages];
  while (page.id) {
    page = await messenger.messages.continueList(page.id);
    out.push(...page.messages);
  }
  return out;
}

async function moveGrouped(groups) {
  for (const { folder, ids } of groups.values()) {
    if (ids.length) await messenger.messages.move(ids, folder.id);
  }
}

// ---- classification ---------------------------------------------------------

function senderAddress(author) {
  const m = /<([^>]+)>/.exec(author ?? "");
  return (m ? m[1] : author ?? "").trim().toLowerCase();
}

function listMatches(addr, listId, entries) {
  return entries.some((raw) => {
    const e = raw.toLowerCase();
    if (e.startsWith("@")) return addr.endsWith(e);
    return addr === e || (listId && listId.includes(e));
  });
}

async function classify(msg, cfg) {
  const addr = senderAddress(msg.author);
  if (listMatches(addr, "", cfg.vip)) return "vip";

  const headers = (await messenger.messages.getFull(msg.id)).headers ?? {};
  const h = (name) => (headers[name] ?? []).join(" ").toLowerCase();
  const listId = h("list-id");
  if (listMatches(addr, listId, cfg.keepInInbox)) return "personal";

  const auto = h("auto-submitted");
  const noReply = new RegExp(cfg.notificationSender, "i").test(addr.split("@")[0]);
  const bulk = h("list-unsubscribe") !== "" || listId !== "" || /\b(bulk|list|junk)\b/.test(h("precedence"));
  const autoSent = (auto !== "" && auto !== "no") || noReply;

  if (!bulk && !autoSent) return "personal";
  if (new RegExp(cfg.receiptSubject, "i").test(msg.subject ?? "")) return "receipts";
  if (autoSent) return "notifications";
  return "newsletters";
}

// ---- new mail ---------------------------------------------------------------

async function processMessages(folder, messages) {
  if (!isInbox(folder) || !messages.length) return;
  const cfg = await getConfig();
  const { released } = await getState();
  const batching = cfg.releaseTimes.length > 0;
  const groups = new Map();
  const add = async (name, id) => {
    if (!groups.has(name)) {
      groups.set(name, { folder: await topLevelFolder(folder.accountId, name, true), ids: [] });
    }
    groups.get(name).ids.push(id);
  };

  for (const msg of messages) {
    if (released[msg.headerMessageId]) continue; // came back from Held: leave it
    const kind = await classify(msg, cfg);
    if (kind === "vip") continue;
    if (kind === "personal") {
      if (batching && !msg.read) await add(cfg.heldFolder, msg.id);
    } else {
      await add(cfg.folders[kind], msg.id);
    }
  }
  await moveGrouped(groups);
  const counts = [...groups].map(([n, g]) => `${n}: ${g.ids.length}`).join(", ");
  if (counts) console.info(TAG, counts);
  await updateBadge();
}

async function onNewMail(folder, messageList) {
  const messages = [...messageList.messages];
  let page = messageList;
  while (page.id) {
    page = await messenger.messages.continueList(page.id);
    messages.push(...page.messages);
  }
  await processMessages(folder, messages);
}

// Mail that arrived while Thunderbird was closed: unread inbox mail newer
// than the last delivery that wasn't itself delivered by us.
async function sweep() {
  const { lastRelease } = await getState();
  for (const account of await messenger.accounts.list(false)) {
    const inbox = await findInbox(account);
    if (!inbox) continue;
    const recent = (await listAll(inbox.id)).filter(
      (m) => !m.read && new Date(m.date).getTime() > lastRelease,
    );
    await processMessages(inbox, recent);
  }
}

// ---- delivery ---------------------------------------------------------------

async function release() {
  const cfg = await getConfig();
  const { released } = await getState();
  let total = 0;
  for (const account of await messenger.accounts.list(false)) {
    const held = await topLevelFolder(account.id, cfg.heldFolder, false);
    const inbox = held && (await findInbox(account));
    if (!inbox) continue;
    const msgs = await listAll(held.id);
    if (!msgs.length) continue;
    for (const m of msgs) released[m.headerMessageId] = Date.now();
    await saveReleased(released); // before moving, so the inbox listener skips them
    await messenger.messages.move(msgs.map((m) => m.id), inbox.id);
    total += msgs.length;
  }
  await messenger.storage.local.set({ lastRelease: Date.now() });
  console.info(TAG, `delivered ${total}`);
  if (total && cfg.notifyOnDelivery) {
    await messenger.notifications.create("delivered", {
      type: "basic",
      iconUrl: "icon.svg",
      title: "Mail delivered",
      message: `${total} message${total === 1 ? "" : "s"} moved to your inbox.`,
    });
  }
  await updateBadge();
}

// ---- schedule ---------------------------------------------------------------

function times(cfg) {
  return cfg.releaseTimes.map((t) => t.split(":").map(Number)).sort((a, b) => a[0] - b[0] || a[1] - b[1]);
}

function at(dayOffset, [h, m]) {
  const d = new Date();
  d.setDate(d.getDate() + dayOffset);
  d.setHours(h, m, 0, 0);
  return d.getTime();
}

function nextDue(cfg) {
  const now = Date.now();
  const candidates = [0, 1].flatMap((day) => times(cfg).map((t) => at(day, t)));
  return candidates.find((t) => t > now) ?? null;
}

function lastDue(cfg) {
  const now = Date.now();
  const candidates = [-1, 0].flatMap((day) => times(cfg).map((t) => at(day, t)));
  return candidates.filter((t) => t <= now).pop() ?? 0;
}

async function schedule() {
  const cfg = await getConfig();
  const next = nextDue(cfg);
  if (next) await messenger.alarms.create("release", { when: next });
  // Safety net for suspend/resume and missed alarms.
  await messenger.alarms.create("tick", { periodInMinutes: 15 });
}

async function catchUp() {
  const cfg = await getConfig();
  const { lastRelease } = await getState();
  if (cfg.releaseTimes.length && lastDue(cfg) > lastRelease) await release();
}

async function updateBadge() {
  const cfg = await getConfig();
  let held = 0;
  for (const account of await messenger.accounts.list(false)) {
    const f = await topLevelFolder(account.id, cfg.heldFolder, false);
    if (f) held += (await messenger.folders.getFolderInfo(f.id)).totalMessageCount ?? 0;
  }
  await messenger.action.setBadgeText({ text: held ? String(held) : "" });
  const next = nextDue(cfg);
  const when = next ? new Date(next).toTimeString().slice(0, 5) : "never";
  await messenger.action.setTitle({ title: `${held} held · next delivery ${when} · click to deliver now` });
}

// ---- wiring (top level, so the event page wakes for them) -------------------

messenger.messages.onNewMailReceived.addListener((folder, list) => enqueue(() => onNewMail(folder, list)));

messenger.alarms.onAlarm.addListener((alarm) =>
  enqueue(async () => {
    if (alarm.name === "release") await release();
    else await catchUp();
    await schedule();
    await updateBadge();
  }),
);

messenger.action.onClicked.addListener(() => enqueue(release));

messenger.runtime.onInstalled.addListener(({ reason }) =>
  enqueue(async () => {
    if (reason === "install") await messenger.storage.local.set({ lastRelease: Date.now() });
    await schedule();
    await sweep();
    await updateBadge();
  }),
);

messenger.runtime.onStartup.addListener(() =>
  enqueue(async () => {
    await sweep(); // sort/hold what arrived while closed first...
    await catchUp(); // ...then deliver if a delivery time passed meanwhile
    await schedule();
    await updateBadge();
  }),
);
