# Synthesizes the title music from scratch (no samples, no third-party assets).
# A slow, eerie A-minor loop: low drone, a cold pad, a broken music box, wind, a distant metal groan.
# Run: python3 tools/make_music.py  -> writes assets/music/title.wav (loops seamlessly), then re-import in Godot.
import math, os, random, struct, wave

SR = 22050
L = 48.0  # loop length, seconds
TAIL = 8.0  # rendered past the loop end, then folded back to the start so the loop is seamless
N = int((L + TAIL) * SR)
NL = int(L * SR)
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "music")
rnd = random.Random(13)
buf = [0.0] * N
TAU = 2 * math.pi


def hz(note):  # MIDI note -> Hz
    return 440.0 * 2 ** ((note - 69) / 12)


def add_tone(start, dur, f, amp, attack, decay, partials=((1, 1.0),), wow=0.0, pan_detune=0.0):
    """A sine-partial tone with an attack and an exponential decay."""
    i0 = int(start * SR)
    k = min(int(dur * SR), N - i0)
    for j in range(k):
        t = j / SR
        env = min(1.0, t / attack) * math.exp(-t / decay)
        if env < 1e-4 and t > attack:
            break
        fm = f * (1 + wow * math.sin(TAU * 0.6 * t))
        s = 0.0
        for m, a in partials:
            s += a * math.sin(TAU * fm * m * t + m)
            if pan_detune:
                s += a * 0.6 * math.sin(TAU * fm * m * (1 + pan_detune) * t)
        buf[i0 + j] += amp * env * s


# 1. drone: A1 with a slow beating twin and a faint, swelling B-flat rub (the unease)
for i in range(NL):
    t = i / SR
    swell = 0.5 - 0.5 * math.cos(TAU * t / L)  # 0 at the loop seam, 1 mid-loop
    buf[i] += 0.16 * math.sin(TAU * 55.0 * t) + 0.12 * math.sin(TAU * (2650 / L) * t)  # 2650 whole cycles per loop: no click at the seam
    buf[i] += 0.07 * math.sin(TAU * 110.0 * t + 0.4 * math.sin(TAU * t / 12))
    buf[i] += 0.035 * swell * math.sin(TAU * hz(46) * t)

# 2. pad: Am - F - Dm - E, each 12 s, slow fades that overlap
chords = [(57, 60, 64), (53, 57, 60), (50, 53, 57), (52, 56, 59)]
for c, notes in enumerate(chords):
    for nt in notes:
        add_tone(c * 12.0, 17.0, hz(nt), 0.045, 4.5, 6.0, ((1, 1.0), (2, 0.25)), wow=0.002, pan_detune=0.003)

# 3. broken music box: sparse, high, slightly out of tune, with an echo
scale = [69, 72, 76, 74, 71, 69, 77, 76, 72, 68]  # A minor, with a sour G-sharp
t = 1.5
k = 0
while t < L - 1.0:
    nt = scale[k % len(scale)]
    k += 1
    f = hz(nt + 12) * (1 + rnd.uniform(-0.006, 0.006))
    for e, g in enumerate((1.0, 0.45, 0.2)):  # the note, then two echoes
        add_tone(t + e * 0.42, 4.0, f, 0.05 * g, 0.004, 1.3, ((1, 1.0), (3, 0.18), (5.4, 0.06)), wow=0.004)
    t += rnd.choice((1.8, 2.4, 2.4, 3.0, 4.2))

# 4. wind: filtered noise whose pitch and loudness drift
lp = 0.0
bp_y1 = bp_y2 = bp_x1 = bp_x2 = 0.0
for i in range(NL):
    tt = i / SR
    f = 420 + 260 * math.sin(TAU * tt / 16) + 120 * math.sin(TAU * tt / 6)
    w = TAU * f / SR
    al = math.sin(w) / (2 * 2.5)
    b0, b2, a0, a1, a2 = al, -al, 1 + al, -2 * math.cos(w), 1 - al
    x = rnd.uniform(-1, 1)
    y = (b0 * x + b2 * bp_x2 - a1 * bp_y1 - a2 * bp_y2) / a0
    bp_x2, bp_x1, bp_y2, bp_y1 = bp_x1, x, bp_y1, y
    loud = 0.5 + 0.5 * math.sin(TAU * tt / L * 3)
    buf[i] += 0.10 * (0.4 + 0.6 * loud) * y

# 5. a distant metal groan, twice per loop
for at in (14.0, 38.0):
    add_tone(at, 6.0, 73.0, 0.06, 0.8, 1.8, ((1, 1.0), (2.76, 0.5), (5.4, 0.3), (8.9, 0.15)), wow=0.03)

# fold the tail into the start, normalize, write
for i in range(NL, N):
    buf[i - NL] += buf[i]
peak = max(abs(v) for v in buf[:NL])
os.makedirs(OUT, exist_ok=True)
with wave.open(os.path.join(OUT, "title.wav"), "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(b"".join(struct.pack("<h", int(v / peak * 0.8 * 32767)) for v in buf[:NL]))
print("wrote title.wav", L, "s")
