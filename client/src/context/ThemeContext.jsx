import { createContext, useCallback, useContext, useEffect, useMemo, useState } from "react";

export const DEFAULT_ACCENT = "#C9A227"; // logo gold

export const PRESETS = [
  { name: "Gold", color: "#C9A227" },
  { name: "Amber", color: "#F59E0B" },
  { name: "Bronze", color: "#B8863B" },
  { name: "Copper", color: "#C8693A" },
  { name: "Emerald", color: "#12A36B" },
  { name: "Ocean", color: "#2F6FDB" },
  { name: "Violet", color: "#7C5CFF" },
  { name: "Rose", color: "#E5487A" },
];

const read = (k, d) => {
  try { return localStorage.getItem(k) || d; } catch { return d; }
};
const write = (k, v) => {
  try { localStorage.setItem(k, v); } catch { /* ignore */ }
};

function rgb(hex) {
  const n = parseInt(hex.slice(1), 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}
const toHex = (r, g, b) =>
  "#" + [r, g, b].map((v) => Math.max(0, Math.min(255, Math.round(v))).toString(16).padStart(2, "0")).join("");
// move a color toward black (target 0) or white (target 255)
function mix(hex, target, t) {
  const [r, g, b] = rgb(hex);
  return toHex(r + (target - r) * t, g + (target - g) * t, b + (target - b) * t);
}
function lum(hex) {
  const [r, g, b] = rgb(hex).map((v) => {
    v /= 255;
    return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
  });
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}
// text color that reads well on top of this color
export const readableOn = (hex) => (lum(hex) > 0.25 ? "#14110d" : "#ffffff");

const systemDark = () => window.matchMedia("(prefers-color-scheme: dark)").matches;

function apply(mode, accent, colorNav) {
  const dark = mode === "dark" || (mode === "system" && systemDark());
  if (dark && lum(accent) < 0.05) accent = "#F4F4F5"; // near-black custom color
  const root = document.documentElement;
  const l = lum(accent);
  root.dataset.theme = dark ? "dark" : "light";
  root.dataset.nav = colorNav ? "color" : "plain";
  root.style.setProperty("--accent", accent);
  root.style.setProperty("--accent-strong", mix(accent, 0, 0.18));
  root.style.setProperty(
    "--accent-text",
    dark ? (l < 0.3 ? mix(accent, 255, 0.4) : accent) : l > 0.25 ? mix(accent, 0, 0.4) : accent
  );
  root.style.setProperty("--on-accent", readableOn(accent));
}

const Ctx = createContext(null);
export const useTheme = () => useContext(Ctx);

export function ThemeProvider({ children }) {
  const [mode, setModeState] = useState(() => read("grm-mode", "system"));
  const [accent, setAccentState] = useState(() => read("grm-accent", DEFAULT_ACCENT));
  const [colorNav, setColorNavState] = useState(() => read("grm-color-nav", "0") === "1");
  const [sysDark, setSysDark] = useState(systemDark);

  useEffect(() => {
    const mq = window.matchMedia("(prefers-color-scheme: dark)");
    const on = () => setSysDark(mq.matches);
    mq.addEventListener("change", on);
    return () => mq.removeEventListener("change", on);
  }, []);

  useEffect(() => {
    apply(mode, accent, colorNav);
  }, [mode, accent, colorNav, sysDark]);

  const setMode = useCallback((m) => {
    setModeState(m);
    write("grm-mode", m);
  }, []);
  const setAccent = useCallback((c) => {
    setAccentState(c);
    write("grm-accent", c);
  }, []);
  const setColorNav = useCallback((v) => {
    setColorNavState(v);
    write("grm-color-nav", v ? "1" : "0");
  }, []);

  const value = useMemo(
    () => ({
      mode, setMode, accent, setAccent, colorNav, setColorNav,
      resetAccent: () => setAccent(DEFAULT_ACCENT),
      isDark: mode === "dark" || (mode === "system" && sysDark),
    }),
    [mode, accent, colorNav, sysDark, setMode, setAccent, setColorNav]
  );

  return <Ctx.Provider value={value}>{children}</Ctx.Provider>;
}