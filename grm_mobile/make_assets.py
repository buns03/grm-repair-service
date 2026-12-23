import math, struct, wave, os
from PIL import Image

os.makedirs("assets/icon", exist_ok=True)
os.makedirs("assets/sounds", exist_ok=True)

logo = Image.open("assets/grm-logo.png").convert("RGBA")

def padded(box, bg=None, size=1024):
    w, h = logo.size
    s = box / max(w, h)
    img = logo.resize((round(w * s), round(h * s)), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), bg or (255, 255, 255, 0))
    canvas.paste(img, ((size - img.width) // 2, (size - img.height) // 2), img)
    return canvas

padded(560).save("assets/icon/logo_padded.png")   # icon foreground + Android 12 splash
padded(860).save("assets/icon/logo_splash.png")   # splash
padded(760, bg=(255, 255, 255, 255)).convert("RGB").save("assets/icon/app_icon.png")  # white-bg icon

def make_wav(path, notes, kind, total, rate=44100):
    buf = [0.0] * int(total * rate)
    for f, st, du in notes:
        n0 = int(st * rate)
        for i in range(int(du * rate)):
            if n0 + i >= len(buf):
                break
            t = i / rate
            ph = 2 * math.pi * f * t
            s = math.sin(ph) if kind == "sine" else (2 / math.pi) * math.asin(math.sin(ph))
            buf[n0 + i] += s * min(1.0, t / 0.015) * math.exp(-5 * t / du)
    peak = max(1e-9, max(abs(x) for x in buf))
    with wave.open(path, "w") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(rate)
        w.writeframes(b"".join(struct.pack("<h", int(x / peak * 0.8 * 32767)) for x in buf))

make_wav("assets/sounds/chat.wav", [(880, 0, .12), (1175, .11, .2)], "sine", 0.5)
make_wav("assets/sounds/taken.wav", [(330, 0, .16), (440, .15, .16), (554, .3, .16), (740, .45, .5)], "tri", 1.0)
print("done")