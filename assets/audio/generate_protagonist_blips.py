"""合成主角的原创 Dialogue Blips。仅使用 Python 标准库，无采样素材。"""

import argparse
import math
import random
import struct
import wave
from pathlib import Path

RATE = 44_100
OUT = Path(__file__).parent / "dialogue" / "protagonist"
# 时长、起音/重心/收音频率、双共振峰、气声比例、峰值。
TONES = {
    "neutral": (0.108, (440, 510, 478), (720, 1660), 0.064, 0.29),
    "question": (0.117, (455, 490, 591), (610, 1990), 0.058, 0.27),
    "happy": (0.102, (477, 605, 540), (690, 2050), 0.050, 0.30),
    "sad": (0.141, (432, 451, 374), (615, 1420), 0.105, 0.21),
    "angry": (0.091, (477, 508, 410), (800, 1720), 0.039, 0.31),
    "surprised": (0.122, (430, 624, 534), (805, 1910), 0.077, 0.29),
}


def smooth(value):
    value = min(1.0, max(0.0, value))
    return value * value * (3.0 - 2.0 * value)


def make_blip(tone, specification):
    duration, frequencies, formants, breath_amount, peak = specification
    start, center, end = frequencies
    rng = random.Random(tone)
    phase = low_air = slow_air = 0.0
    samples = []
    for index in range(round(duration * RATE)):
        time = index / RATE
        u = time / duration
        if u < 0.38:
            pitch = start + (center - start) * smooth(u / 0.38)
        else:
            pitch = center + (end - center) * smooth((u - 0.38) / 0.62)
        pitch += 2.0 * math.sin(math.tau * 13 * time)
        phase += math.tau * pitch / RATE

        # 音色从开口过渡到收口；共振峰随音节变化，保留一点元音感。
        f1 = formants[0] * (0.87 + 0.18 * smooth(time / 0.032))
        f2 = formants[1] * (1.08 - 0.27 * smooth((u - 0.2) / 0.8))
        voiced = 0.76 * math.sin(phase)
        for harmonic in range(2, 8):
            frequency = harmonic * pitch
            resonance = (
                0.92 * math.exp(-((frequency - f1) / 370.0) ** 2)
                + 0.70 * math.exp(-((frequency - f2) / 520.0) ** 2)
            )
            voiced += resonance / harmonic * math.sin(phase * harmonic - 0.22 * harmonic)

        noise = rng.uniform(-1, 1)
        low_air += 0.29 * (noise - low_air)
        slow_air += 0.075 * (low_air - slow_air)
        breath = low_air - slow_air
        attack = 0.006 if tone in ("happy", "angry", "surprised") else 0.011
        body = smooth((time - 0.003) / attack) * (1.0 - smooth((u - 0.32) / 0.63))
        air = smooth(time / 0.004) * (1.0 - smooth((u - 0.18) / 0.82))
        samples.append(voiced * body + breath * air * breath_amount)
    scale = peak / max(abs(value) for value in samples)
    return [value * scale for value in samples]


def write_wav(path, samples):
    with wave.open(str(path), "wb") as file:
        file.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        file.writeframes(struct.pack(f"<{len(samples)}h", *(round(value * 32767) for value in samples)))


def write_preview(path, bank):
    # 试听用近似实际对话的节奏，而非将六个单音孤立播放。
    sequence = [("neutral", [0, 2, 0, -2, 2]), ("question", [0, -2, 2, 4]),
                ("happy", [0, 4, 2, 0, 4]), ("sad", [0, -2, 0, -2]),
                ("angry", [0, -2, 2]), ("surprised", [-2, 2, 4, 0])]
    preview = [0.0] * round(0.11 * RATE)
    for tone, steps in sequence:
        phrase = [0.0] * round((0.075 * len(steps) + 0.30) * RATE)
        samples = bank[tone]
        for i, step in enumerate(steps):
            rate = 2.0 ** (step / 12.0)
            offset = round(i * 0.075 * RATE)
            for j in range(int((len(samples) - 1) / rate)):
                at = j * rate
                base = int(at)
                fraction = at - base
                phrase[offset + j] += samples[base] * (1 - fraction) + samples[base + 1] * fraction
        preview.extend(phrase)
    write_wav(path, preview)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--preview", type=Path)
    options = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    bank = {tone: make_blip(tone, specification) for tone, specification in TONES.items()}
    for tone, samples in bank.items():
        write_wav(OUT / f"{tone}.wav", samples)
    if options.preview:
        write_preview(options.preview, bank)


if __name__ == "__main__":
    main()
