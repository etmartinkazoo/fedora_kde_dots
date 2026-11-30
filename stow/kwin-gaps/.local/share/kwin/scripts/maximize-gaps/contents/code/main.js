// Maximize with gaps: a maximized window is resized so the visible gap between it
// and the screen edges / panel equals the floating panel's own gap from the
// screen edge, and the panel stays floating. Maximizing a gapped window again
// restores its previous size.
//
// On Wayland, maximize state changes are asynchronous (they complete when the
// client acks), and KWin won't resize a window while it's maximized. So when a
// window becomes maximized we ask KWin to unmaximize it, and once that has
// completed we place it in the gapped rectangle.
const FALLBACK_GAP = readConfig("Gap", 8); // used when there is no floating panel
const OUTLINE = 1; // Breeze draws a 1px outline just outside the window frame
const pending = new Map(); // window -> "gap" | "restore"
const saved = new Map();   // gapped window -> geometry to restore to
const mode = new Map();    // gapped window -> "max" | "left" | "right"

function copy(r) { return { x: r.x, y: r.y, width: r.width, height: r.height }; }

function gapRect(w) {
  const s = w.output.geometry;
  const a = workspace.clientArea(KWin.MaximizeArea, w);
  const docks = workspace.windowList().filter(d => d.dock && d.output === w.output);

  // A floating panel's window is thicker than the strut it reserves by its
  // floating margin on both sides; use that margin as the gap.
  let gap = FALLBACK_GAP;
  for (const d of docks) {
    const f = d.frameGeometry;
    let pad = 0;
    if (f.y + f.height >= s.y + s.height) pad = (f.height - (s.y + s.height - (a.y + a.height))) / 2;
    else if (f.y <= s.y) pad = (f.height - (a.y - s.y)) / 2;
    else if (f.x <= s.x) pad = (f.width - (a.x - s.x)) / 2;
    else if (f.x + f.width >= s.x + s.width) pad = (f.width - (s.x + s.width - (a.x + a.width))) / 2;
    if (pad > 0) { gap = pad; break; }
  }

  const inset = gap + OUTLINE;
  let left = a.x + inset, top = a.y + inset;
  let right = a.x + a.width - inset, bottom = a.y + a.height - inset;

  // Stay clear of each panel's whole window (including its floating margin),
  // otherwise Plasma treats the window as touching and the panel stops floating.
  // The panel's margin already provides the gap on that side.
  for (const d of docks) {
    const f = d.frameGeometry;
    if (f.width >= f.height) {
      if (f.y + f.height >= s.y + s.height) bottom = Math.min(bottom, f.y - OUTLINE);
      else if (f.y <= s.y) top = Math.max(top, f.y + f.height + OUTLINE);
    } else {
      if (f.x <= s.x) left = Math.max(left, f.x + f.width + OUTLINE);
      else if (f.x + f.width >= s.x + s.width) right = Math.min(right, f.x - OUTLINE);
    }
  }
  return { x: left, y: top, width: right - left, height: bottom - top, gap };
}

// The gapped rect for a target: the whole area, or its left/right half with the
// same visible gap between the halves (each window has a 1px outline).
function rectFor(w, target) {
  const g = gapRect(w);
  if (target === "max") return { x: g.x, y: g.y, width: g.width, height: g.height };
  const half = Math.floor((g.width - g.gap - 2 * OUTLINE) / 2);
  if (target === "left") return { x: g.x, y: g.y, width: half, height: g.height };
  const x = g.x + half + g.gap + 2 * OUTLINE;
  return { x, y: g.y, width: g.x + g.width - x, height: g.height };
}

function onMaximizedChanged(w) {
  if (!w.normalWindow || w.fullScreen || !w.resizeable) return;
  if (w.maximizeMode === 3 && !pending.has(w)) {
    pending.set(w, mode.get(w) === "max" ? "restore" : "gap");
    w.setMaximize(false, false);
  } else if (w.maximizeMode === 0 && pending.has(w)) {
    const action = pending.get(w);
    pending.delete(w);
    if (action === "gap") {
      // KWin has just restored the pre-maximize geometry
      if (!saved.has(w)) saved.set(w, copy(w.frameGeometry));
      mode.set(w, "max");
      w.frameGeometry = rectFor(w, "max");
    } else {
      w.frameGeometry = saved.get(w);
      saved.delete(w);
      mode.delete(w);
    }
  }
}

function forget(w) { saved.delete(w); pending.delete(w); mode.delete(w); }

// Our own maximize / tile toggles: resize straight to the gapped rect in one
// step, without going through KWin's maximize or quick tiling (no flicker, and
// the same gaps everywhere). Pressing the same shortcut again restores.
function place(w, target) {
  if (!w || !w.normalWindow || w.fullScreen || !w.resizeable) return;
  if (w.maximizeMode !== 0) { w.setMaximize(false, false); return; }
  if (mode.get(w) === target) {
    w.frameGeometry = saved.get(w);
    saved.delete(w);
    mode.delete(w);
    return;
  }
  if (!saved.has(w)) saved.set(w, copy(w.frameGeometry));
  mode.set(w, target);
  w.frameGeometry = rectFor(w, target);
}

registerShortcut("MaximizeWithGaps", "Maximize Window (with gaps)", "Alt+M",
                 () => place(workspace.activeWindow, "max"));
registerShortcut("TileLeftWithGaps", "Tile Window Left (with gaps)", "Alt+A",
                 () => place(workspace.activeWindow, "left"));
registerShortcut("TileRightWithGaps", "Tile Window Right (with gaps)", "Alt+S",
                 () => place(workspace.activeWindow, "right"));

function setup(w) {
  w.maximizedChanged.connect(() => onMaximizedChanged(w));
  w.interactiveMoveResizeStarted.connect(() => { saved.delete(w); mode.delete(w); });
  w.closed.connect(() => forget(w));
  onMaximizedChanged(w);
}

// Firefox extension windows (Bitwarden's passkey/unlock popout, etc.) are normal
// toplevels titled just "Mozilla Firefox" when they appear; the real title
// ("Extension: (Bitwarden Password Manager) - ...") arrives ~100ms later. What
// does tell them apart up front is the minimum size: browser windows need room
// for the toolbar (500x120), toolbar-less popup windows report 150x150.
const isFirefox = w => /firefox/i.test(w.resourceClass);

// Apps that open centered at 75% of the screen (each dimension) instead of
// maximized, keyed by resource class (the Wayland app_id). Comma-separated in
// kwinrc: [Script-maximize-gaps] ScaledApps=app1,app2
const SCALE = 0.75;
const SCALED = String(readConfig("ScaledApps", "")).split(",").map(s => s.trim()).filter(Boolean);

function placeScaled(w) {
  const a = workspace.clientArea(KWin.MaximizeArea, w);
  const width = Math.max(Math.round(a.width * SCALE), w.minSize.width);
  const height = Math.max(Math.round(a.height * SCALE), w.minSize.height);
  w.frameGeometry = {
    x: Math.round(a.x + (a.width - width) / 2),
    y: Math.round(a.y + (a.height - height) / 2),
    width,
    height,
  };
}
const isExtensionCaption = c => /^Extension: \(/.test(c);
function isFirefoxPopupWindow(w) {
  return isFirefox(w) && (w.minSize.width < 400 || isExtensionCaption(w.caption));
}

// Backup for the check above: if a window we auto-maximized turns out to be an
// extension window, give it back the size it asked for. Only the first real
// title counts (a browser window later showing an extension page in a tab
// stays as it is).
function watchForExtensionCaption(w) {
  const onCaption = () => {
    if (w.caption === "" || w.caption === "Mozilla Firefox") return;
    w.captionChanged.disconnect(onCaption);
    if (isExtensionCaption(w.caption) && mode.get(w) === "max" && saved.has(w)) {
      w.frameGeometry = saved.get(w);
      saved.delete(w);
      mode.delete(w);
    }
  };
  w.captionChanged.connect(onCaption);
}

// New app windows open maximized (gapped). Dialogs, popups/transient windows,
// browser-extension windows and windows that can't grow that large are left
// alone. Alt+M restores the size the app asked for.
function autoMaximize(w) {
  if (!w.normalWindow || w.transient || w.skipTaskbar || w.fullScreen || !w.resizeable ||
      w.maximizeMode !== 0) return;
  if (SCALED.includes(w.resourceClass)) return placeScaled(w);
  if (isFirefox(w)) {
    if (isFirefoxPopupWindow(w)) return;
    watchForExtensionCaption(w);
  }
  const t = rectFor(w, "max");
  const max = w.maxSize;
  if (max && max.width > 0 && max.height > 0 && (max.width < t.width || max.height < t.height)) return;
  saved.set(w, copy(w.frameGeometry));
  mode.set(w, "max");
  w.frameGeometry = t;
}

workspace.windowList().forEach(setup);  // existing windows: track, don't resize
workspace.windowAdded.connect(w => { setup(w); autoMaximize(w); });
