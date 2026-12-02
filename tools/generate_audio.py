#!/usr/bin/env python3
"""
Procedural synthwave / arcade-rave audio generator for HYPER 2048.
Generates 6 phase-aligned, seamless looping BGM stems (125 BPM, 4 bars = 7.68s)
and 8 punchy arcade SFX as 16-bit mono WAV files at 22,050 Hz.
Zero external dependencies (pure Python stdlib).
"""

import array
import math
import os
import random
import wave

SR = 22050
BPM = 125.0
BEAT_SEC = 60.0 / BPM  # 0.48s
BARS = 4
BEATS = BARS * 4  # 16 beats
LOOP_SEC = BEATS * BEAT_SEC  # 7.68s
TOTAL_SAMPLES = int(round(LOOP_SEC * SR))  # 169,344 exact!

OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "audio")

# MIDI note to Hz
def midi_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))

# Waveforms (phase in radians)
def osc_sine(p: float) -> float:
    return math.sin(p)

def osc_tri(p: float) -> float:
    x = (p / (2.0 * math.pi)) % 1.0
    return 4.0 * abs(x - 0.5) - 1.0

def osc_saw(p: float) -> float:
    x = (p / (2.0 * math.pi)) % 1.0
    return 2.0 * x - 1.0

def osc_pulse(p: float, duty: float = 0.5) -> float:
    x = (p / (2.0 * math.pi)) % 1.0
    return 1.0 if x < duty else -1.0

def soft_clip(x: float) -> float:
    return math.tanh(x)

def save_wav(path: str, buf: list[float], gain: float = 0.9) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    peak = max((abs(v) for v in buf), default=1.0)
    scale = gain / max(peak, 1.0)
    pcm = array.array("h")
    for v in buf:
        s = soft_clip(v * scale)
        iv = int(max(-32767, min(32767, round(s * 32767.0))))
        pcm.append(iv)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())
    print(f"Wrote {os.path.relpath(path)} ({len(buf)} samples, {len(buf)/SR:.2f}s)")

def add_note(buf: list[float], start_beat: float, dur_beats: float, midi: float,
             amp: float, wave_fn, attack: float = 0.008, release: float = 0.04,
             vibrato_hz: float = 0.0, vibrato_depth: float = 0.0, wrap: bool = True) -> None:
    n = len(buf)
    start_i = int(round(start_beat * BEAT_SEC * SR))
    dur_s = dur_beats * BEAT_SEC
    dur_i = max(1, int(round(dur_s * SR)))
    att_i = max(1, int(attack * SR))
    rel_i = max(1, int(release * SR))
    base_hz = midi_hz(midi)
    phase = 0.0
    for j in range(dur_i):
        t = j / SR
        hz = base_hz
        if vibrato_hz > 0.0:
            hz *= 1.0 + vibrato_depth * math.sin(2.0 * math.pi * vibrato_hz * t)
        phase += 2.0 * math.pi * hz / SR
        env = 1.0
        if j < att_i:
            env = j / att_i
        if j > dur_i - rel_i:
            env = min(env, max(0.0, (dur_i - j) / rel_i))
        idx = start_i + j
        if wrap:
            idx %= n
        elif idx < 0 or idx >= n:
            continue
        buf[idx] += wave_fn(phase) * amp * env

def add_kick(buf: list[float], beat: float, amp: float = 0.78) -> None:
    n = len(buf)
    start_i = int(round(beat * BEAT_SEC * SR))
    dur_i = int(0.24 * SR)
    phase = 0.0
    for j in range(dur_i):
        t = j / SR
        # Pitch envelope 150Hz -> 44Hz
        hz = 44.0 + 110.0 * math.exp(-t * 36.0)
        phase += 2.0 * math.pi * hz / SR
        env = math.exp(-t * 14.0)
        click = math.exp(-t * 280.0) * 0.35
        val = (math.sin(phase) * env + click) * amp
        buf[(start_i + j) % n] += val

def add_snare(buf: list[float], beat: float, amp: float = 0.48, rng: random.Random = None) -> None:
    n = len(buf)
    start_i = int(round(beat * BEAT_SEC * SR))
    dur_i = int(0.18 * SR)
    phase = 0.0
    prev = 0.0
    for j in range(dur_i):
        t = j / SR
        hz = 175.0 + 90.0 * math.exp(-t * 50.0)
        phase += 2.0 * math.pi * hz / SR
        body = math.sin(phase) * math.exp(-t * 26.0) * 0.45
        raw = rng.uniform(-1.0, 1.0)
        # Simple high-pass for crisp snap
        hp = raw - prev * 0.6
        prev = raw
        noise = hp * math.exp(-t * 22.0) * 0.65
        buf[(start_i + j) % n] += (body + noise) * amp

def add_hat(buf: list[float], beat: float, amp: float = 0.22, open_hat: bool = False, rng: random.Random = None) -> None:
    n = len(buf)
    start_i = int(round(beat * BEAT_SEC * SR))
    dur_i = int((0.16 if open_hat else 0.055) * SR)
    decay = 16.0 if open_hat else 65.0
    prev1 = 0.0
    prev2 = 0.0
    for j in range(dur_i):
        t = j / SR
        raw = rng.uniform(-1.0, 1.0)
        # Crisp bright high-pass
        hp = raw - 1.2 * prev1 + 0.4 * prev2
        prev2 = prev1
        prev1 = raw
        env = math.exp(-t * decay)
        buf[(start_i + j) % n] += hp * env * amp

def apply_simple_delay(buf: list[float], delay_beats: float, feedback: float, mix: float) -> None:
    n = len(buf)
    d = int(round(delay_beats * BEAT_SEC * SR))
    dry = list(buf)
    for i in range(n):
        buf[i] = dry[i] + dry[(i - d) % n] * mix + dry[(i - 2 * d) % n] * (mix * feedback)

def generate_bgm_stems() -> None:
    rng = random.Random(2048)

    # Royal Road chord progression: Fmaj7 -> G7 -> Em7 -> Am7
    # Root notes (MIDI): F2=41, G2=43, E2=40, A2=45
    roots = [41, 43, 40, 45]
    chords = [
        [53, 57, 60, 64],  # Fmaj7 (F3, A3, C4, E4)
        [55, 59, 62, 65],  # G7    (G3, B3, D4, F4)
        [52, 55, 59, 62],  # Em7   (E3, G3, B3, D4)
        [57, 60, 64, 67],  # Am7   (A3, C4, E4, G4)
    ]

    # --- STEM 0 (LV 0): Kick + Warm Sub-Bass + Soft Pad Chords ---
    s0 = [0.0] * TOTAL_SAMPLES
    for b in range(BEATS):
        add_kick(s0, float(b), amp=0.68)
    for bar in range(BARS):
        root = roots[bar]
        # Pumping 8th-note sub-bass (offbeats slightly louder for sidechain feel)
        for step in range(8):
            beat = bar * 4.0 + step * 0.5
            amp = 0.24 if (step % 2 == 0) else 0.36
            add_note(s0, beat, 0.42, root, amp, lambda p: 0.7 * osc_sine(p) + 0.3 * osc_tri(p), attack=0.01, release=0.05)
        # Warm soft chords
        for note in chords[bar]:
            add_note(s0, bar * 4.0 + 0.12, 3.7, note, 0.085, lambda p: 0.65 * osc_tri(p) + 0.35 * osc_sine(p), attack=0.12, release=0.25)
    save_wav(os.path.join(OUT_DIR, "bgm_0.wav"), s0, gain=0.82)

    # --- STEM 1 (LV 1): Snare + Hi-Hats + Bouncy Octave Bass ---
    s1 = [0.0] * TOTAL_SAMPLES
    for bar in range(BARS):
        add_snare(s1, bar * 4.0 + 1.0, amp=0.52, rng=rng)
        add_snare(s1, bar * 4.0 + 3.0, amp=0.55, rng=rng)
        for b in range(4):
            add_hat(s1, bar * 4.0 + b + 0.5, amp=0.20, open_hat=True, rng=rng)
            add_hat(s1, bar * 4.0 + b + 0.25, amp=0.10, open_hat=False, rng=rng)
            add_hat(s1, bar * 4.0 + b + 0.75, amp=0.11, open_hat=False, rng=rng)
        # Octave synth bass groove
        root = roots[bar]
        for step in range(8):
            beat = bar * 4.0 + step * 0.5
            n_midi = root + 12 if (step % 2 == 1) else root
            add_note(s1, beat, 0.32, n_midi, 0.22, lambda p: 0.6 * osc_saw(p) + 0.4 * osc_pulse(p, 0.35), attack=0.005, release=0.04)
    save_wav(os.path.join(OUT_DIR, "bgm_1.wav"), s1, gain=0.78)

    # --- STEM 2 (LV 2): Syncopated Synth Chord Stabs + 8th Arpeggio ---
    s2 = [0.0] * TOTAL_SAMPLES
    stab_offsets = [0.0, 0.75, 1.5, 2.5, 3.25]
    for bar in range(BARS):
        ch = chords[bar]
        for off in stab_offsets:
            for note in ch:
                add_note(s2, bar * 4.0 + off, 0.32, note + 12, 0.095,
                         lambda p: 0.55 * osc_saw(p) + 0.45 * osc_pulse(p, 0.25),
                         attack=0.005, release=0.07)
        # 8th-note sparkling arp
        arp_seq = [ch[0] + 12, ch[1] + 12, ch[2] + 12, ch[3] + 12,
                   ch[2] + 12, ch[3] + 12, ch[0] + 24, ch[3] + 12]
        for step, note in enumerate(arp_seq):
            add_note(s2, bar * 4.0 + step * 0.5, 0.36, note, 0.16,
                     lambda p: 0.6 * osc_pulse(p, 0.25) + 0.4 * osc_tri(p),
                     attack=0.004, release=0.05)
    apply_simple_delay(s2, 0.75, 0.45, 0.22)
    save_wav(os.path.join(OUT_DIR, "bgm_2.wav"), s2, gain=0.76)

    # --- STEM 3 (LV 3): Catchy Euphoric Arcade Lead Melody ---
    s3 = [0.0] * TOTAL_SAMPLES
    # (start_beat, dur, midi_note)
    melody = [
        # Bar 1 (Fmaj7): C5 - D5 - E5 - G5 - E5 - C5 - A4
        (0.0, 0.5, 72), (0.5, 0.5, 74), (1.0, 0.75, 76), (1.75, 0.75, 79),
        (2.5, 0.5, 76), (3.0, 0.5, 72), (3.5, 0.5, 69),
        # Bar 2 (G7): B4 - D5 - G5 - F5 - E5 - D5
        (4.0, 0.5, 71), (4.5, 0.5, 74), (5.0, 1.0, 79), (6.0, 0.75, 77),
        (6.75, 0.5, 76), (7.25, 0.75, 74),
        # Bar 3 (Em7): E5 - G5 - B5 - A5 - G5 - E5
        (8.0, 0.5, 76), (8.5, 0.5, 79), (9.0, 1.0, 83), (10.0, 0.5, 81),
        (10.5, 0.5, 79), (11.0, 1.0, 76),
        # Bar 4 (Am7): A5 - G5 - E5 - C5 - D5 - E5 - G5
        (12.0, 0.75, 81), (12.75, 0.5, 79), (13.25, 0.75, 76),
        (14.0, 0.5, 72), (14.5, 0.5, 74), (15.0, 0.5, 76), (15.5, 0.5, 79),
    ]
    for st, dur, note in melody:
        add_note(s3, st, dur * 0.92, note, 0.30,
                 lambda p: 0.55 * osc_pulse(p, 0.30) + 0.45 * osc_saw(p),
                 attack=0.008, release=0.06, vibrato_hz=5.5, vibrato_depth=0.006)
    apply_simple_delay(s3, 0.75, 0.4, 0.25)
    save_wav(os.path.join(OUT_DIR, "bgm_3.wav"), s3, gain=0.78)

    # --- STEM 4 (LV 4): Hyper 16th-Note Chiptune Arp + Snare Fills ---
    s4 = [0.0] * TOTAL_SAMPLES
    for bar in range(BARS):
        ch = chords[bar]
        arp16 = [ch[0] + 12, ch[1] + 12, ch[2] + 12, ch[3] + 12,
                 ch[0] + 24, ch[3] + 12, ch[2] + 12, ch[1] + 12]
        for step in range(16):
            note = arp16[step % len(arp16)]
            add_note(s4, bar * 4.0 + step * 0.25, 0.20, note, 0.17,
                     lambda p: osc_pulse(p, 0.25), attack=0.003, release=0.025)
        # 16th hi-hat drive
        for step in range(16):
            add_hat(s4, bar * 4.0 + step * 0.25, amp=0.08 if step % 2 == 0 else 0.12, open_hat=False, rng=rng)
    # Energetic snare roll fill at the end of bar 4!
    for k in range(6):
        add_snare(s4, 14.5 + k * 0.25, amp=0.25 + k * 0.06, rng=rng)
    save_wav(os.path.join(OUT_DIR, "bgm_4.wav"), s4, gain=0.75)

    # --- STEM 5 (LV 5 MAX OVERDRIVE): High Euphoric Shimmer Bells + Rave Harmony ---
    s5 = [0.0] * TOTAL_SAMPLES
    for st, dur, note in melody:
        # Octave-up crystalline bell/chime doubling
        add_note(s5, st, dur * 0.85, note + 12, 0.20,
                 lambda p: 0.65 * osc_sine(p) + 0.35 * osc_tri(p * 2.0),
                 attack=0.004, release=0.08)
        # Harmonic 3rd/5th rave counter-note
        add_note(s5, st, dur * 0.6, note + 7, 0.11,
                 lambda p: osc_pulse(p, 0.15),
                 attack=0.005, release=0.05)
    # Euphoric rising chime sweep on bar 4 beat 3..4
    rise_notes = [72, 74, 76, 79, 81, 83, 84, 88]
    for idx, n_midi in enumerate(rise_notes):
        add_note(s5, 14.0 + idx * 0.25, 0.3, n_midi + 12, 0.16,
                 lambda p: 0.7 * osc_sine(p) + 0.3 * osc_tri(p), attack=0.003, release=0.06)
    apply_simple_delay(s5, 0.5, 0.45, 0.28)
    save_wav(os.path.join(OUT_DIR, "bgm_5.wav"), s5, gain=0.76)

    # --- STEM 6 (LV 6 MAX OVERDRIVE / 2048+): God-Mode Euphoric Super-Choir + Rave Acid Sparkle ---
    s6 = [0.0] * TOTAL_SAMPLES
    # Triumphant soaring high synth chords + shimmering octave pedal
    for bar in range(BARS):
        ch = chords[bar]
        for note in ch:
            add_note(s6, bar * 4.0, 3.85, note + 24, 0.08,
                     lambda p: 0.5 * osc_sine(p) + 0.3 * osc_tri(p) + 0.2 * osc_saw(p),
                     attack=0.06, release=0.20)
        # Rapid 16th-note high euphoric sparkle counter-arp
        spark_notes = [ch[3] + 24, ch[2] + 24, ch[0] + 36, ch[1] + 24]
        for step in range(16):
            if step % 2 == 0:
                n_m = spark_notes[(step // 2) % len(spark_notes)]
                add_note(s6, bar * 4.0 + step * 0.25, 0.18, n_m, 0.14,
                         lambda p: 0.7 * osc_sine(p) + 0.3 * osc_pulse(p, 0.2),
                         attack=0.002, release=0.04)
    # Energetic offbeat rave stab hits
    for b in range(BEATS):
        add_note(s6, float(b) + 0.5, 0.22, 84 + (b % 4) * 2, 0.12,
                 lambda p: osc_pulse(p, 0.25), attack=0.003, release=0.04)
    apply_simple_delay(s6, 0.375, 0.5, 0.30)
    save_wav(os.path.join(OUT_DIR, "bgm_6.wav"), s6, gain=0.75)


def generate_sfx() -> None:
    rng = random.Random(999)

    # 1. sfx_slide.wav - crisp subtle whoosh/tick
    n = int(0.075 * SR)
    buf = [0.0] * n
    prev = 0.0
    for i in range(n):
        t = i / SR
        raw = rng.uniform(-1.0, 1.0)
        lp = prev * 0.75 + raw * 0.25
        prev = lp
        env = math.sin(math.pi * (i / n)) * math.exp(-t * 18.0)
        tone = math.sin(2.0 * math.pi * (320.0 + 480.0 * (i / n)) * t) * 0.3
        buf[i] = (lp * 0.45 + tone) * env
    save_wav(os.path.join(OUT_DIR, "sfx_slide.wav"), buf, gain=0.45)

    # 2. sfx_merge.wav - juicy crystalline pop + chime (base C5, pitched dynamically in-game)
    n = int(0.24 * SR)
    buf = [0.0] * n
    p1 = p2 = 0.0
    for i in range(n):
        t = i / SR
        hz1 = midi_hz(72) * (1.0 + 0.18 * math.exp(-t * 55.0))
        hz2 = midi_hz(79)
        p1 += 2.0 * math.pi * hz1 / SR
        p2 += 2.0 * math.pi * hz2 / SR
        env1 = math.exp(-t * 15.0)
        env2 = math.exp(-t * 11.0)
        pop = math.sin(2.0 * math.pi * (220.0 * math.exp(-t * 40.0)) * t) * math.exp(-t * 35.0) * 0.5
        buf[i] = (0.55 * osc_tri(p1) * env1 + 0.45 * osc_sine(p2) * env2 + pop)
    save_wav(os.path.join(OUT_DIR, "sfx_merge.wav"), buf, gain=0.85)

    # 3. sfx_big_merge.wav - huge radiant chord burst (for >= 128)
    n = int(0.45 * SR)
    buf = [0.0] * n
    chord = [72, 76, 79, 84, 88]
    for idx, m in enumerate(chord):
        add_note(buf, idx * 0.03 / BEAT_SEC, 0.36 / BEAT_SEC, m, 0.24,
                 lambda p: 0.6 * osc_saw(p) + 0.4 * osc_sine(p), attack=0.005, release=0.22, wrap=False)
    save_wav(os.path.join(OUT_DIR, "sfx_big_merge.wav"), buf, gain=0.90)

    # 4. sfx_fever_up.wav - ascending hype fanfare
    n = int(0.55 * SR)
    buf = [0.0] * n
    notes = [67, 72, 76, 79, 84]
    for idx, m in enumerate(notes):
        add_note(buf, idx * 0.065 / BEAT_SEC, 0.22 / BEAT_SEC, m, 0.26,
                 lambda p: 0.55 * osc_pulse(p, 0.3) + 0.45 * osc_tri(p), attack=0.005, release=0.10, wrap=False)
    save_wav(os.path.join(OUT_DIR, "sfx_fever_up.wav"), buf, gain=0.90)

    # 5. sfx_fever_max.wav - MAX OVERDRIVE laser fanfare!
    n = int(0.95 * SR)
    buf = [0.0] * n
    notes = [72, 76, 79, 83, 84, 88, 91, 96]
    for idx, m in enumerate(notes):
        add_note(buf, idx * 0.055 / BEAT_SEC, 0.45 / BEAT_SEC, m, 0.22,
                 lambda p: 0.5 * osc_saw(p) + 0.5 * osc_pulse(p, 0.25), attack=0.005, release=0.25, wrap=False)
    save_wav(os.path.join(OUT_DIR, "sfx_fever_max.wav"), buf, gain=0.92)

    # 6. sfx_fever_down.wav - gentle descending whoosh
    n = int(0.28 * SR)
    buf = [0.0] * n
    p = 0.0
    for i in range(n):
        t = i / SR
        hz = 520.0 * math.exp(-t * 5.0)
        p += 2.0 * math.pi * hz / SR
        buf[i] = osc_tri(p) * math.exp(-t * 9.0) * 0.6
    save_wav(os.path.join(OUT_DIR, "sfx_fever_down.wav"), buf, gain=0.65)

    # 7. sfx_win.wav - 2048 victory fanfare
    n = int(1.2 * SR)
    buf = [0.0] * n
    win_seq = [(0.0, 72), (0.10, 76), (0.20, 79), (0.30, 84), (0.45, 79), (0.58, 84), (0.72, 88)]
    for st, m in win_seq:
        add_note(buf, st / BEAT_SEC, 0.35 / BEAT_SEC, m, 0.25,
                 lambda p: 0.5 * osc_pulse(p, 0.3) + 0.5 * osc_sine(p), attack=0.006, release=0.16, wrap=False)
    save_wav(os.path.join(OUT_DIR, "sfx_win.wav"), buf, gain=0.90)

    # 8. sfx_gameover.wav - classic arcade power-down
    n = int(0.85 * SR)
    buf = [0.0] * n
    go_seq = [(0.0, 67), (0.18, 64), (0.36, 60), (0.54, 55)]
    for st, m in go_seq:
        add_note(buf, st / BEAT_SEC, 0.24 / BEAT_SEC, m, 0.28,
                 lambda p: 0.6 * osc_saw(p) + 0.4 * osc_tri(p), attack=0.008, release=0.12, wrap=False)
    save_wav(os.path.join(OUT_DIR, "sfx_gameover.wav"), buf, gain=0.80)


if __name__ == "__main__":
    generate_bgm_stems()
    generate_sfx()
    print("All audio assets generated successfully!")
