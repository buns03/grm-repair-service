import { useState } from "react";
import { Check, MessageCircle, Monitor, Moon, RotateCcw, Sun, UserCheck, Volume2 } from "lucide-react";
import { PRESETS, readableOn, useTheme } from "../context/ThemeContext";
import { getSoundPrefs, playSound, setSoundPrefs } from "../utils/sounds";

const MODES = [
  ["light", "Light", Sun],
  ["dark", "Dark", Moon],
  ["system", "System", Monitor],
];

export default function Appearance() {
const { mode, setMode, accent, setAccent, resetAccent, colorNav, setColorNav } = useTheme();
  const [snd, setSnd] = useState(getSoundPrefs);

  function update(patch) {
    const next = { ...snd, ...patch };
    setSnd(next);
    setSoundPrefs(next);
  }

  const isPreset = PRESETS.some((p) => p.color.toLowerCase() === accent.toLowerCase());

  return (
    <div className="ap-wrap">
      <div className="toolbar">
        <h2 className="page-title">Appearance</h2>
      </div>

      <div className="card ap-card">
        <h4>Mode</h4>
        <p className="muted small">System follows your phone or computer setting.</p>
        <div className="mode-options">
          {MODES.map(([key, label, Icon]) => (
            <button key={key} type="button" className={`mode-opt ${mode === key ? "on" : ""}`} onClick={() => setMode(key)}>
              <Icon size={22} />
              {label}
            </button>
          ))}
        </div>
      </div>

      <div className="card ap-card">
        <h4>Main color</h4>
        <p className="muted small">Buttons, highlights and charts follow this color in both light and dark mode.</p>

        <div className="swatches">
          {PRESETS.map((p) => {
            const on = p.color.toLowerCase() === accent.toLowerCase();
            return (
              <button key={p.name} type="button" className={`swatch ${on ? "on" : ""}`} onClick={() => setAccent(p.color)}>
                <span className="swatch-dot" style={{ background: p.color }}>
                  {on && <Check size={20} strokeWidth={3} color={readableOn(p.color)} />}
                </span>
                {p.name}
              </button>
            );
          })}
        </div>

        <div className="custom-row">
          <input
            className="color-input"
            type="color"
            value={accent}
            onChange={(e) => setAccent(e.target.value)}
            aria-label="Pick a custom color"
          />
          <div>
            <strong style={{ color: "var(--ink)" }}>Custom color</strong>
            <div className="small muted">{isPreset ? "Pick any color you like" : `Using ${accent.toUpperCase()}`}</div>
          </div>
          <button type="button" className="btn btn-sm btn-icon" onClick={resetAccent}>
            <RotateCcw size={15} /> Reset to gold
          </button>
        </div>
        {/* ADD THIS */}
        <label className="nav-check">
          <input type="checkbox" checked={colorNav} onChange={(e) => setColorNav(e.target.checked)} />
          Color the entire navigation
        </label>
      </div>

      <div className="card ap-card">
        <h4>Notification sounds</h4>
        <p className="muted small">
          Plays while the app is open. Your own actions never make a sound. Your browser needs one tap or click on the page first.
        </p>

        <div className="sound-row">
          <span className="sound-label"><Volume2 size={18} /> Sounds on</span>
          <label className="switch">
            <input type="checkbox" checked={snd.on} onChange={(e) => update({ on: e.target.checked })} />
            <span />
          </label>
        </div>

        <div className="sound-row">
          <span className="sound-label">Volume</span>
          <input
            type="range" min="0.1" max="1" step="0.05"
            value={snd.volume}
            onChange={(e) => update({ volume: Number(e.target.value) })}
            style={{ maxWidth: 220 }}
          />
        </div>

        <div className="sound-row">
          <span className="sound-label"><MessageCircle size={18} /> Someone chatted on a task</span>
          <button type="button" className="btn btn-sm" onClick={() => playSound("chat", true)}>Play</button>
        </div>

        <div className="sound-row">
          <span className="sound-label"><UserCheck size={18} /> Someone took a task</span>
          <button type="button" className="btn btn-sm" onClick={() => playSound("taken", true)}>Play</button>
        </div>
      </div>
    </div>
  );
}