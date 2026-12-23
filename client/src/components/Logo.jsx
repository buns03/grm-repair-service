import { useState } from "react";

// Uses /grm-logo.png (put your file in client/public/).
// `size` is the logo's HEIGHT. The width follows the image. No background box.
export default function Logo({ size = 40 }) {
  const [failed, setFailed] = useState(false);

  if (!failed) {
    return (
      <span className="logo-box" style={{ height: size }}>
        <img src="/grm-logo.png" alt="GRM" onError={() => setFailed(true)} />
      </span>
    );
  }

  return (
    <span className="logo-box fallback" style={{ width: size, height: size }}>
      <svg viewBox="0 0 48 48" width={size * 0.7} height={size * 0.7} aria-label="GRM">
        <text x="24" y="31" textAnchor="middle" fontFamily="Inter, Arial, sans-serif"
          fontWeight="900" fontSize="19" letterSpacing="-0.5"
          style={{ fill: "var(--on-accent)" }}>GRM</text>
      </svg>
    </span>
  );
}