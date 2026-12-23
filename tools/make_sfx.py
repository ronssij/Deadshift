# Synthesizes every sound effect from scratch (no samples, no third-party assets).
# Run: python3 tools/make_sfx.py  -> writes assets/sfx/*.wav, then re-import in Godot.
import math, os, random, struct, wave

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sfx")
rnd = random.Random(7)


def n(sec):
    return int(sec * SR)


def noise(k):
    return [rnd.uniform(-1, 1) for _ in range(k)]


def env_exp(k, tau, attack=0.002):
    a = n(attack) or 1
    return [min(1, i / a) * math.exp(-i / SR / tau) for i in range(k)]


def lowpass(x, cutoff):
    out, y = [], 0.0
    for i, v in enumerate(x):
        c = cutoff(i) if callable(cutoff) else cutoff
        a = 1 - math.exp(-2 * math.pi * c / SR)
        y += a * (v - y)
        out.append(y)
    return out


def bandpass(x, f, q):
    w = 2 * math.pi * f / SR
    al = math.sin(w) / (2 * q)
    b0, b2, a0, a1, a2 = al, -al, 1 + al, -2 * math.cos(w), 1 - al
    y1 = y2 = x1 = x2 = 0.0
    out = []
    for v in x:
        y = (b0 * v + b2 * x2 - a1 * y1 - a2 * y2) / a0
        x2, x1, y2, y1 = x1, v, y1, y
        out.append(y)
    return out


def saw(k, freq):  # freq(i) -> Hz
    ph, out = 0.0, []
    for i in range(k):
        ph = (ph + freq(i) / SR) % 1.0
        out.append(2 * ph - 1)
    return out


def sine(k, freq):
    ph, out = 0.0, []
    for i in range(k):
        ph += 2 * math.pi * freq(i) / SR
        out.append(math.sin(ph))
    return out


def mix(*parts):
    k = max(len(p) for p in parts)
    return [sum(p[i] for p in parts if i < len(p)) for i in range(k)]


def mul(a, b):
    return [x * y for x, y in zip(a, b)]


def gain(a, g):
    return [x * g for x in a]


def pad(a, sec):
    return [0.0] * n(sec) + a


def shape(k, attack, release):
    out = []
    for i in range(k):
        t = i / SR
        e = min(1, t / attack) if attack else 1
        e *= min(1, (k / SR - t) / release) if release else 1
        out.append(max(0, e))
    return out


def save(name, x, peak=0.9):
    m = max(abs(v) for v in x) or 1
    x = [math.tanh(v / m * 1.4) / math.tanh(1.4) * peak for v in x]
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v * 32767)) for v in x))


def formant_voice(k, f0, formants, breath=0.25, buzz=1.0):
    src = mix(gain(saw(k, f0), buzz), gain(noise(k), breath))
    return mix(*[gain(bandpass(src, f, q), g) for f, q, g in formants])


# --- weapons ---
k = n(0.45)
crack = mul(noise(k), env_exp(k, 0.006))
body = mul(lowpass(noise(k), lambda i: 5000 * math.exp(-i / SR / 0.05) + 300), env_exp(k, 0.09))
thump = mul(sine(k, lambda i: 90 * math.exp(-i / SR / 0.05) + 45), env_exp(k, 0.07))
save("shot", mix(gain(crack, 0.8), body, gain(thump, 1.2)))


def click(f1, f2, dur=0.04):
    k = n(dur)
    return mix(mul(noise(k), env_exp(k, 0.002)), gain(mul(sine(k, lambda i: f1), env_exp(k, 0.012)), 0.6),
               gain(mul(sine(k, lambda i: f2), env_exp(k, 0.008)), 0.4))


save("dry", click(2200, 3400), 0.5)
save("click", click(1500, 2600, 0.03), 0.4)
save("reload", mix(pad(click(1700, 2900, 0.08), 0.08), pad(gain(click(1200, 2400, 0.1), 1.2), 0.62),
                   pad(mix(click(900, 2000, 0.12), pad(click(1800, 3100, 0.08), 0.06)), 0.92)), 0.7)

k = n(0.28)
save("swing", mul(lowpass(noise(k), lambda i: 300 + 2600 * math.sin(math.pi * i / k)), shape(k, 0.08, 0.12)), 0.6)
k = n(0.22)
save("hit", mix(mul(sine(k, lambda i: 140 * math.exp(-i / SR / 0.04) + 55), env_exp(k, 0.06)),
                gain(mul(lowpass(noise(k), 1800), env_exp(k, 0.025)), 0.9)))

# --- zombies ---
for idx, (f, dur, vib) in enumerate([(78, 1.4, 4.0), (96, 1.7, 3.0), (66, 1.2, 5.5)], 1):
    k = n(dur)
    jit = lowpass(noise(k), 6)
    f0 = lambda i, f=f, vib=vib, jit=jit, k=k: f * (1 - 0.18 * i / k) * (1 + 0.08 * math.sin(2 * math.pi * vib * i / SR) + 0.6 * jit[i])
    v = formant_voice(k, f0, [(420, 4, 1.0), (880, 5, 0.6), (2300, 6, 0.15)], breath=0.35)
    trem = [0.75 + 0.25 * math.sin(2 * math.pi * 9 * i / SR + idx) for i in range(k)]
    save("groan%d" % idx, mul(mul(v, trem), shape(k, 0.25, 0.6)), 0.75)

k = n(0.55)
f0 = lambda i: 150 * (1 + 0.15 * math.sin(2 * math.pi * 26 * i / SR)) * (1 + 0.3 * i / k)
save("attack", mul(formant_voice(k, f0, [(700, 4, 1.0), (1300, 5, 0.7), (2600, 6, 0.3)], breath=0.6), shape(k, 0.03, 0.25)))

k = n(1.0)
f0 = lambda i: 120 * math.exp(-i / k * 1.1)
gurgle = [0.6 + 0.4 * math.sin(2 * math.pi * 17 * i / SR) for i in range(k)]
save("death", mul(mul(formant_voice(k, f0, [(380, 4, 1.0), (760, 5, 0.6)], breath=0.5), gurgle), shape(k, 0.04, 0.5)), 0.8)

k = n(1.0)
boom = mul(lowpass(noise(k), lambda i: 1200 * math.exp(-i / SR / 0.15) + 120), env_exp(k, 0.3))
rumble = mul(sine(k, lambda i: 48 - 18 * i / k), env_exp(k, 0.35))
splat = mul(bandpass(noise(k), 900, 2), env_exp(k, 0.08))
save("explode", mix(boom, gain(rumble, 1.3), gain(splat, 0.8)))

k = n(1.4)
f0 = lambda i: (560 + 340 * min(1, i / (0.25 * SR))) * (1 + 0.06 * math.sin(2 * math.pi * 7 * i / SR))
save("scream", mul(formant_voice(k, f0, [(1200, 3, 1.0), (2600, 4, 0.8), (3600, 6, 0.3)], breath=0.8), shape(k, 0.05, 0.5)), 0.8)

k = n(0.3)
f0 = lambda i: 190 - 50 * i / k
save("hurt", mul(formant_voice(k, f0, [(620, 4, 1.0), (1150, 5, 0.6)], breath=0.4), shape(k, 0.01, 0.15)), 0.7)
print("wrote", sorted(os.listdir(OUT)))


# --- shotgun: deep wide boom with a long rumble, then the pump racked back and forward ---
def pump():
    rack = mix(mul(bandpass(noise(n(0.09)), 1400, 1.2), shape(n(0.09), 0.01, 0.05)), click(700, 1600, 0.05))
    slam = mix(mul(bandpass(noise(n(0.07)), 1900, 1.4), shape(n(0.07), 0.005, 0.04)), gain(click(900, 2100, 0.06), 1.3))
    return mix(rack, pad(slam, 0.14))


k = n(0.9)
blast = mul(noise(k), env_exp(k, 0.012))
roar = mul(lowpass(noise(k), lambda i: 3000 * math.exp(-i / SR / 0.08) + 180), env_exp(k, 0.22))
boom = mul(sine(k, lambda i: 70 * math.exp(-i / SR / 0.08) + 32), env_exp(k, 0.16))
save("shotgun", mix(gain(blast, 0.9), gain(roar, 1.3), gain(boom, 1.6), pad(gain(pump(), 0.35), 0.42)), 0.95)
save("pump", pump(), 0.7)


# --- v2 (replaces reload, groan1-3, attack). Own RNG so the sounds above stay identical. ---
r2 = random.Random(11)


def noise2(k):
    return [r2.uniform(-1, 1) for _ in range(k)]


def ring(k, freqs, tau):
    # struck metal: a few inharmonic partials decaying at different rates
    return mix(*[gain(mul(sine(k, lambda i, f=f: f), env_exp(k, tau / (1 + j * 0.6))), 1.0 / (1 + j))
                 for j, f in enumerate(freqs)])


def scrape(dur, f_lo, f_hi, q=3):
    k = n(dur)
    x = bandpass(noise2(k), (f_lo + f_hi) / 2, q)
    return mul(x, shape(k, 0.01, dur * 0.5))


def clack(dur, body_hz, metal):
    k = n(dur)
    thunk = mul(sine(k, lambda i: body_hz * math.exp(-i / SR / 0.02) + body_hz * 0.5), env_exp(k, 0.025))
    tick = mul(noise2(k), env_exp(k, 0.0015))
    return mix(gain(thunk, 1.1), gain(tick, 0.7), gain(ring(k, metal, 0.03), 0.35))


# pistol reload: mag release + slide out, new mag scrapes in and seats, slide racked and slammed home
rel = mix(click(2600, 4100, 0.03), pad(gain(scrape(0.14, 900, 2200), 0.5), 0.02))
seat = mix(gain(scrape(0.09, 1400, 3000), 0.45), pad(clack(0.18, 210, [2300, 3900, 6100]), 0.08))
rack_back = gain(scrape(0.08, 2000, 4500, 2), 0.6)
slam = clack(0.35, 160, [2100, 3400, 5300, 7600])
save("reload", mix(rel, pad(seat, 0.38), pad(rack_back, 0.72), pad(gain(slam, 1.25), 0.82)), 0.8)


def zombie_voice(k, f0, formants, rasp=0.7, fry=0.5):
    # creaky, irregular throat: subharmonic flutter + noisy rasp, soft-clipped for grit
    src = mix(saw(k, f0), gain(noise2(k), rasp))
    ph = [0.0]

    def flutter(i):
        ph[0] += 2 * math.pi * f0(i) * 0.5 / SR
        return 1 - fry + fry * (0.5 + 0.5 * math.sin(ph[0]))
    src = [s * flutter(i) for i, s in enumerate(src)]
    v = mix(*[gain(bandpass(src, f, q), g) for f, q, g in formants])
    m = max(1e-6, max(abs(s) for s in v))
    return [math.tanh(2.2 * s / m) for s in v]


def gurgle(k, rate):
    wet = bandpass(noise2(k), 320, 3)
    am = lowpass(noise2(k), rate)
    m = max(1e-6, max(abs(s) for s in am))
    return [w * max(0.0, a / m) for w, a in zip(wet, am)]


for idx, (f, dur, fall, vow) in enumerate([(62, 1.5, 0.25, (520, 880)), (74, 1.9, 0.15, (600, 1000)), (54, 1.3, 0.35, (450, 780))], 1):
    k = n(dur)
    jit = lowpass(noise2(k), 4)
    jm = max(1e-6, max(abs(s) for s in jit))
    f0 = lambda i, f=f, k=k, fall=fall, jit=jit, jm=jm: f * (1 - fall * i / k) * (1 + 0.12 * jit[i] / jm)
    v = zombie_voice(k, f0, [(vow[0], 3, 1.0), (vow[1], 4, 0.55), (2400, 6, 0.12)])
    swell = [0.55 + 0.45 * math.sin(math.pi * min(1, i / k * 1.3)) for i in range(k)]
    save("groan%d" % idx, mix(mul(mul(v, swell), shape(k, 0.18, 0.5)), gain(mul(gurgle(k, 14 + idx * 3), shape(k, 0.3, 0.4)), 0.35)), 0.75)

# attack: short lunge snarl, pitch jumps up and cracks
k = n(0.6)
f0 = lambda i: 95 * (1 + 0.9 * min(1, i / (0.12 * SR))) * (1 - 0.25 * max(0, i / k - 0.5))
save("attack", mix(mul(zombie_voice(k, f0, [(750, 3, 1.0), (1250, 4, 0.7), (2700, 5, 0.25)], rasp=1.1, fry=0.7), shape(k, 0.02, 0.22)),
                   gain(mul(gurgle(k, 30), shape(k, 0.02, 0.3)), 0.3)), 0.85)
print("v2 wrote reload, groan1-3, attack")


# --- v3: gun-foley reloads. Real reloads are mostly sharp broadband clicks with short metal ringing
# and friction, very little low tone. Own RNG so the sounds above stay identical. ---
r3 = random.Random(23)


def noise3(k):
    return [r3.uniform(-1, 1) for _ in range(k)]


def highpass(x, cutoff):
    lo = lowpass(x, cutoff)
    return [a - b for a, b in zip(x, lo)]


def tick(dur=0.012, tau=0.0009, hp=2500):
    k = n(dur)
    return mul(highpass(noise3(k), hp), env_exp(k, tau, 0.0002))


def metal(dur, freqs, tau):
    k = n(dur)
    return mix(*[gain(mul(sine(k, lambda i, f=f: f), env_exp(k, tau / (1 + j * 0.5), 0.0003)), 1.0 / (1 + 0.6 * j))
                 for j, f in enumerate(freqs)])


def body(dur, f, q, tau):
    k = n(dur)
    return mul(bandpass(noise3(k), f, q), env_exp(k, tau, 0.0005))


def friction(dur, f, q=1.6):
    k = n(dur)
    rough = lowpass(noise3(k), 90)
    m = max(1e-6, max(abs(s) for s in rough))
    x = bandpass(noise3(k), f, q)
    return [s * (0.55 + 0.45 * abs(r) / m) for s, r in zip(mul(x, shape(k, 0.008, dur * 0.4)), rough)]


def chk(loud, freqs, tau, body_f=900, body_g=0.8):
    # one mechanical impact: transient + metal ring + a little hollow body
    return mix(gain(tick(), 1.4 * loud), gain(metal(0.25, freqs, tau), 0.5 * loud), gain(body(0.12, body_f, 2.2, 0.018), body_g * loud))


# pistol: mag release, mag slides out and clatters on the ground, new mag slides in and seats (two-stage),
# slide pulled back and released hard
pistol = mix(
    gain(chk(0.6, [3900, 6200], 0.006, 1800, 0.3), 0.9),
    pad(gain(friction(0.11, 2400, 2.0), 0.35), 0.03),
    pad(gain(mix(chk(0.5, [1900, 3100], 0.02, 600, 1.0), pad(chk(0.25, [2300], 0.015, 700, 0.7), 0.06)), 0.45), 0.42),
    pad(gain(friction(0.08, 1800, 1.8), 0.4), 0.6),
    pad(mix(chk(0.8, [2800, 4600], 0.012, 1100), pad(chk(1.0, [2600, 4300, 6900], 0.016, 950), 0.022)), 0.68),
    pad(mix(gain(tick(), 0.7), pad(gain(friction(0.06, 3000, 2.2), 0.5), 0.005)), 0.9),
    pad(chk(1.5, [2500, 4100, 6300, 8200], 0.03, 1000, 1.0), 1.02),
)
save("reload", pistol, 0.85)

# shotgun: one shell pushed into the tube (plastic hull slides, clicks past the shell latch)
shell = mix(gain(friction(0.06, 1500, 1.4), 0.45), pad(chk(0.9, [3300, 5600], 0.01, 650, 1.0), 0.05))
save("shell_in", shell, 0.7)

# shotgun pump: heavy slide racked back (clack) then slammed forward (bigger clack)
rack = mix(gain(tick(), 0.6), gain(friction(0.08, 900, 1.3), 0.6),
           pad(chk(1.0, [1600, 2900, 4400], 0.03, 520, 1.3), 0.075))
fwd = mix(gain(friction(0.07, 1100, 1.3), 0.55), pad(chk(1.3, [1700, 3100, 4700, 6400], 0.035, 480, 1.5), 0.06))
save("pump", mix(rack, pad(fwd, 0.17)), 0.85)
print("v3 wrote reload, shell_in, pump")


# --- v5: looting sounds, three takes picked at random. Hands digging through a bag or box:
# crinkly rustle, soft knocks of things shifting, a cardboard flap, sometimes a faint tin or glass tink. ---
r5 = random.Random(57)


def n5(k):
    return [r5.uniform(-1, 1) for _ in range(k)]


def rustle(dur, f):
    # crinkle: bright filtered noise chopped by fast random grains
    k = n(dur)
    x = bandpass(n5(k), f, 0.9)
    grains, g = [], 0.0
    for i in range(k):
        if r5.random() < 0.004:
            g = r5.uniform(0.4, 1.0)
        g *= 0.9985
        grains.append(g)
    return mul(mul(x, grains), shape(k, 0.02, dur * 0.4))


def knock(f, tau=0.014):
    k = n(0.09)
    return mix(gain(mul(bandpass(n5(k), f, 2.5), env_exp(k, tau, 0.0008)), 1.0), gain(mul(highpass(n5(k), 3000), env_exp(k, 0.0007, 0.0002)), 0.25))


def flap():
    k = n(0.12)
    return mul(lowpass(n5(k), lambda i: 900 * math.exp(-i / SR / 0.03) + 150), env_exp(k, 0.03, 0.002))


def tink(f):
    return gain(metal(0.2, [f, f * 2.76], 0.04), 0.18)


for take in range(3):
    parts = [gain(rustle(r5.uniform(0.3, 0.45), r5.uniform(2600, 4200)), 0.5)]
    for _ in range(r5.randint(2, 3)):
        parts.append(pad(gain(knock(r5.uniform(380, 750)), r5.uniform(0.5, 0.9)), r5.uniform(0.02, 0.35)))
    if take != 1:
        parts.append(pad(gain(flap(), 0.7), r5.uniform(0.0, 0.25)))
    if take == 2:
        parts.append(pad(tink(r5.uniform(2200, 3400)), r5.uniform(0.15, 0.3)))
    save("loot%d" % (take + 1), mix(*parts), 0.6)
print("v5 wrote loot1-3")


# --- v6: running footsteps on gritty pavement: a dull heel thud plus a short gravel crunch, two takes ---
r6 = random.Random(61)
for take in range(2):
    k = n(0.14)
    thud = mul(lowpass([r6.uniform(-1, 1) for _ in range(k)], lambda i: 500 * math.exp(-i / SR / 0.02) + 90), env_exp(k, 0.025, 0.002))
    crunch = mix(*[pad(gain(mul(bandpass([r6.uniform(-1, 1) for _ in range(n(0.02))], r6.uniform(2500, 5000), 1.5), env_exp(n(0.02), 0.004, 0.0005)), r6.uniform(0.2, 0.5)), r6.uniform(0.0, 0.06))
                   for _ in range(6)])
    save("step%d" % (take + 1), mix(gain(thud, 1.0), crunch), 0.5)
print("v6 wrote step1-2")


# --- v7: quest done: relief, not a party. Two low drum hits, a worn acoustic guitar climbing in A minor,
# then one open chord that turns warm (F to C) and rings out in an empty room ---
r7 = random.Random(71)


def string(f, sec, damp=0.996):  # a plucked string (Karplus-Strong)
    p = max(2, int(SR / f))
    line = lowpass([r7.uniform(-1, 1) for _ in range(p)], 2600)
    out = []
    for i in range(n(sec)):
        v = line[i % p]
        line[i % p] = damp * 0.5 * (v + line[(i + 1) % p])
        out.append(v)
    return mul(out, shape(n(sec), 0.002, 0.5))


def note(m):
    return 440 * 2 ** ((m - 69) / 12)


drum = mul(sine(n(0.5), lambda i: 48 + 60 * math.exp(-i / SR / 0.04)), env_exp(n(0.5), 0.14))
climb = [pad(gain(string(note(m), 1.6), 0.8), 0.17 * j) for j, m in enumerate([45, 52, 57, 60])]
warm = [pad(gain(string(note(m), 1.8), 0.6), 0.72 + 0.025 * j) for j, m in enumerate([41, 48, 53, 57, 60])]
home = [pad(gain(string(note(m), 2.6, 0.998), 0.7), 1.3 + 0.03 * j) for j, m in enumerate([36, 48, 52, 55, 60, 64])]
dry = mix(gain(drum, 0.8), pad(gain(drum, 0.9), 1.3), *climb, *warm, *home)
room = lowpass(mix(*[pad(gain(dry, g), d) for d, g in ((0.09, 0.3), (0.17, 0.22), (0.29, 0.15), (0.43, 0.09))]), 1500)
save("quest", mix(dry, room), 0.7)
print("v7 wrote quest")


# --- v8: quest failed: the same guitar, going down instead of up. A slow falling line over a sinking bass,
# one tired drum, and a last E minor chord that never gets home ---
fall = [pad(gain(string(note(m), 2.2, 0.997), 0.75), t) for m, t in ((64, 0.0), (62, 0.5), (60, 1.05), (57, 1.7))]
sink = [pad(gain(string(note(m), 2.6, 0.998), 0.7), t) for m, t in ((45, 0.0), (41, 1.05), (40, 2.45))]
last = [pad(gain(string(note(m), 2.8, 0.998), 0.42), 2.5 + 0.09 * j) for j, m in enumerate([52, 55, 59])]
dry8 = lowpass(mix(gain(drum, 0.6), pad(gain(drum, 0.45), 2.45), *fall, *sink, *last), 1900)
room8 = lowpass(mix(*[pad(gain(dry8, g), d) for d, g in ((0.11, 0.34), (0.23, 0.26), (0.38, 0.18), (0.57, 0.12))]), 1100)
save("quest_fail", mix(dry8, room8), 0.6)
print("v8 wrote quest_fail")
