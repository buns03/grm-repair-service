const KEY = "grm-sound";
let ctx = null;

export function getSoundPrefs() {
  try {
    return { on: true, volume: 0.7, ...JSON.parse(localStorage.getItem(KEY) || "{}") };
  } catch {
    return { on: true, volume: 0.7 };
  }
}
export function setSoundPrefs(p) {
  try { localStorage.setItem(KEY, JSON.stringify(p)); } catch { /* ignore */ }
}

function audio() {
  const AC = window.AudioContext || window.webkitAudioContext;
  if (!AC) return null;
  if (!ctx) ctx = new AC();
  if (ctx.state === "suspended") ctx.resume().catch(() => {});
  return ctx;
}

// browsers only allow sound after a tap/click, so this is called on the first one
export function unlockAudio() {
  audio();
}

function note(c, freq, start, dur, type, vol) {
  const o = c.createOscillator();
  const g = c.createGain();
  const t = c.currentTime + start;
  o.type = type;
  o.frequency.value = freq;
  g.gain.setValueAtTime(0.0001, t);
  g.gain.exponentialRampToValueAtTime(Math.max(vol, 0.0002), t + 0.015);
  g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
  o.connect(g).connect(c.destination);
  o.start(t);
  o.stop(t + dur + 0.05);
}

const SOUNDS = {
  // someone chatted on a task: two quick high pings
  chat: (c, v) => {
    note(c, 880, 0, 0.12, "sine", v);
    note(c, 1175, 0.11, 0.2, "sine", v);
  },
  // someone took a task: slower, lower, rising chime
  taken: (c, v) => {
    note(c, 330, 0, 0.16, "triangle", v);
    note(c, 440, 0.15, 0.16, "triangle", v);
    note(c, 554, 0.3, 0.16, "triangle", v);
    note(c, 740, 0.45, 0.5, "triangle", v);
  },
};

export function playSound(kind, force = false) {
  const p = getSoundPrefs();
  if (!p.on && !force) return;
  const c = audio();
  if (!c) return;
  SOUNDS[kind]?.(c, 0.3 * p.volume);
}