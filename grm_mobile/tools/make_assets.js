const sharp = require("sharp");
const fs = require("fs");
const path = require("path");

const root = path.join(__dirname, "..");
const A = (...p) => path.join(root, "assets", ...p);
fs.mkdirSync(A("icon"), { recursive: true });
fs.mkdirSync(A("sounds"), { recursive: true });

async function padded(box, out, white) {
  const logo = await sharp(A("grm-logo.png"))
    .resize(box, box, { fit: "inside", background: { r: 0, g: 0, b: 0, alpha: 0 } })
    .png()
    .toBuffer();
  let img = sharp({
    create: {
      width: 1024,
      height: 1024,
      channels: 4,
      background: white ? { r: 255, g: 255, b: 255, alpha: 1 } : { r: 255, g: 255, b: 255, alpha: 0 },
    },
  }).composite([{ input: logo, gravity: "center" }]);
  if (white) img = img.flatten({ background: "#ffffff" });
  await img.png().toFile(out);
}

function makeWav(file, notes, kind, total, rate = 44100) {
  const n = Math.floor(total * rate);
  const buf = new Float64Array(n);
  for (const [f, st, du] of notes) {
    const n0 = Math.floor(st * rate);
    for (let i = 0; i < Math.floor(du * rate); i++) {
      if (n0 + i >= n) break;
      const t = i / rate;
      const ph = 2 * Math.PI * f * t;
      const s = kind === "sine" ? Math.sin(ph) : (2 / Math.PI) * Math.asin(Math.sin(ph));
      buf[n0 + i] += s * Math.min(1, t / 0.015) * Math.exp((-5 * t) / du);
    }
  }
  let peak = 1e-9;
  for (const x of buf) peak = Math.max(peak, Math.abs(x));
  const data = Buffer.alloc(n * 2);
  for (let i = 0; i < n; i++) data.writeInt16LE(Math.round((buf[i] / peak) * 0.8 * 32767), i * 2);
  const h = Buffer.alloc(44);
  h.write("RIFF", 0);
  h.writeUInt32LE(36 + data.length, 4);
  h.write("WAVE", 8);
  h.write("fmt ", 12);
  h.writeUInt32LE(16, 16);
  h.writeUInt16LE(1, 20);
  h.writeUInt16LE(1, 22);
  h.writeUInt32LE(rate, 24);
  h.writeUInt32LE(rate * 2, 28);
  h.writeUInt16LE(2, 32);
  h.writeUInt16LE(16, 34);
  h.write("data", 36);
  h.writeUInt32LE(data.length, 40);
  fs.writeFileSync(file, Buffer.concat([h, data]));
}

(async () => {
  if (!fs.existsSync(A("grm-logo.png"))) {
    console.error("Missing grm_mobile/assets/grm-logo.png");
    process.exit(1);
  }
  await padded(560, A("icon", "logo_padded.png"), false); // icon foreground + Android 12 splash
  await padded(860, A("icon", "logo_splash.png"), false); // splash
  await padded(760, A("icon", "app_icon.png"), true); // white-background icon
  makeWav(A("sounds", "chat.wav"), [[880, 0, 0.12], [1175, 0.11, 0.2]], "sine", 0.5);
  makeWav(
    A("sounds", "taken.wav"),
    [[330, 0, 0.16], [440, 0.15, 0.16], [554, 0.3, 0.16], [740, 0.45, 0.5]],
    "tri",
    1.0
  );
  console.log("done");
})();