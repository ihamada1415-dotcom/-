"""يولّد أصوات راوي بالكود (بدون أي ملفات خارجية أو حقوق).

  python3 tools/audio/make_sounds.py --out assets/sounds

الأصوات الخلفية تتكرر بدون قطع (نهايتها تذوب في بدايتها)، وتنحفظ MP3 (تشتغل على iOS وأندرويد والويب) لو ffmpeg
موجود (أصغر بكثير)، وإلا WAV.
"""

import argparse
import os
import shutil
import subprocess
import wave

import numpy as np

ap = argparse.ArgumentParser()
ap.add_argument("--out", default="assets/sounds")
args = ap.parse_args()
os.makedirs(args.out, exist_ok=True)

SR = 32000
rng = np.random.default_rng(7)


def lowpass(x, cutoff):
    """فلتر تمرير منخفض بسيط (أول درجة)."""
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    xs = (1 - a) * x
    for i in range(len(x)):
        acc = xs[i] + a * acc
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def loopify(x, fade_s=1.5):
    """يخلي النهاية تذوب في البداية عشان التكرار ما يبان."""
    n = int(fade_s * SR)
    head, tail = x[:n], x[-n:]
    t = np.linspace(0, 1, n)
    mixed = tail * np.cos(t * np.pi / 2) + head * np.sin(t * np.pi / 2)
    return np.concatenate([x[n:-n], mixed])


def norm(x, peak=0.8):
    return x / (np.max(np.abs(x)) + 1e-9) * peak


def save(name, x, stereo_width=0.0):
    x = np.clip(x, -1, 1)
    if stereo_width:
        d = int(0.011 * SR)
        r = np.roll(x, d)
        data = np.stack([x, x * (1 - stereo_width) + r * stereo_width], axis=1)
    else:
        data = np.stack([x, x], axis=1)
    pcm = (data * 32767).astype("<i2")
    wav = os.path.join(args.out, name + ".wav")
    with wave.open(wav, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    if shutil.which("ffmpeg"):
        out = os.path.join(args.out, name + ".mp3")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libmp3lame", "-b:a", "96k", out], check=True)
        os.remove(wav)
        print(name, os.path.getsize(out) // 1024, "KB")
    else:
        print(name, os.path.getsize(wav) // 1024, "KB (wav)")


def env(n, attack, decay):
    t = np.arange(n) / SR
    return np.minimum(t / max(attack, 1e-4), 1) * np.exp(-t / decay)


# ── مطر: هسهسة ناعمة + قطرات ──
def rain(sec=24):
    n = sec * SR
    base = highpass(lowpass(rng.normal(size=n), 5200), 300)
    # تموج بطيء بالشدة
    t = np.arange(n) / SR
    base *= 0.75 + 0.25 * np.sin(2 * np.pi * t / 7.3) * np.sin(2 * np.pi * t / 3.1 + 1)
    drops = np.zeros(n)
    for _ in range(sec * 55):
        i = rng.integers(0, n - 4000)
        L = rng.integers(300, 1600)
        f = rng.uniform(1800, 5200)
        tt = np.arange(L) / SR
        drops[i:i + L] += np.sin(2 * np.pi * f * tt * (1 - tt * 8)) * env(L, 0.0005, 0.006) * rng.uniform(0.1, 0.5)
    rumble = lowpass(rng.normal(size=n), 120) * 1.5
    return norm(loopify(base * 0.6 + drops * 0.5 + rumble), 0.6)


# ── نار مدفأة: طقطقة + هدير ──
def fire(sec=20):
    n = sec * SR
    roar = lowpass(rng.normal(size=n), 400)
    t = np.arange(n) / SR
    roar *= 0.7 + 0.3 * np.abs(np.sin(2 * np.pi * t / 2.3)) * np.abs(np.sin(2 * np.pi * t / 5.7))
    crackle = np.zeros(n)
    for _ in range(sec * 18):
        i = rng.integers(0, n - 2000)
        L = rng.integers(60, 900)
        burst = rng.normal(size=L) * env(L, 0.0002, rng.uniform(0.001, 0.01))
        crackle[i:i + L] += burst * rng.uniform(0.2, 1.0)
    crackle = highpass(crackle, 900)
    return norm(loopify(roar * 2.5 + crackle * 0.9), 0.7)


# ── جو مكتبة: همهمة غرفة + ساعة تتك + قلب صفحة أحيانًا ──
def library(sec=30):
    n = sec * SR
    tone = lowpass(rng.normal(size=n), 260) * 2.2
    tick = np.zeros(n)
    for k in range(sec):
        i = int(k * SR)
        L = 500
        tt = np.arange(L) / SR
        tick[i:i + L] += np.sin(2 * np.pi * (2400 if k % 2 else 2000) * tt) * env(L, 0.0003, 0.004) * 0.25
    pages = np.zeros(n)
    for start in (6.0, 17.5, 26.0):
        i = int(start * SR)
        L = int(0.45 * SR)
        rustle = highpass(rng.normal(size=L), 1500) * np.sin(np.linspace(0, np.pi, L)) ** 2
        pages[i:i + L] += rustle * 0.35
    return norm(loopify(tone + tick + pages), 0.5)


# ── ضوضاء بنية: هدوء للتركيز ──
def brown(sec=20):
    n = sec * SR
    x = np.cumsum(rng.normal(size=n))
    x = highpass(x, 25)
    return norm(loopify(x), 0.55)


# ── مؤثرات قصيرة ──
def chime(freqs, dur=1.6, decay=0.5):
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for k, f in enumerate(freqs):
        d = int(k * 0.09 * SR)
        tt = t[: n - d]
        tone = (np.sin(2 * np.pi * f * tt) + 0.3 * np.sin(2 * np.pi * f * 2.01 * tt)) * env(n - d, 0.004, decay)
        out[d:] += tone
    return norm(out, 0.7)


def whoosh(dur=1.1):
    n = int(dur * SR)
    noise = rng.normal(size=n)
    t = np.linspace(0, 1, n)
    # الفلتر يفتح ويقفل
    y = np.zeros(n)
    acc = 0.0
    for i in range(n):
        c = 200 + 2800 * np.sin(np.pi * t[i]) ** 2
        a = np.exp(-2 * np.pi * c / SR)
        acc = (1 - a) * noise[i] + a * acc
        y[i] = acc
    y *= np.sin(np.pi * t) ** 1.5
    low = np.sin(2 * np.pi * 70 * t * (1 - 0.4 * t)) * np.exp(-t * 3) * 0.6
    return norm(y + low, 0.7)


save("rain", rain(), stereo_width=0.5)
save("fire", fire(), stereo_width=0.4)
save("library", library(), stereo_width=0.3)
save("brown", brown(), stereo_width=0.2)
save("sit", chime([523.25, 659.25], dur=1.2, decay=0.35))
save("success", chime([523.25, 659.25, 783.99, 1046.5], dur=2.2, decay=0.6))
save("burn", whoosh())
