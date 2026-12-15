import math, os, pathlib, struct, wave, zlib

app = pathlib.Path('android/app')
kts = app / 'build.gradle.kts'
groovy = app / 'build.gradle'

if kts.exists():
    s = kts.read_text()
    s = s.replace('compileOptions {', 'compileOptions {\n        isCoreLibraryDesugaringEnabled = true', 1)
    s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    kts.write_text(s)
else:
    s = groovy.read_text()
    s = s.replace('compileOptions {', 'compileOptions {\n        coreLibraryDesugaringEnabled true', 1)
    s += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"
    groovy.write_text(s)

rules = [
    '-keepattributes Signature',
    '-keepattributes *Annotation*',
    '-keep class com.dexterous.** { *; }',
    '-keep class com.google.gson.reflect.TypeToken { *; }',
    '-keep class * extends com.google.gson.reflect.TypeToken',
]
(app / 'proguard-rules.pro').write_text('\n'.join(rules) + '\n')

# ---- pakki signing key (GitHub secrets se), warna debug key chalega ----
ks = os.environ.get('KS_PATH')
if ks and os.path.exists(ks):
    if kts.exists():
        s = kts.read_text()
        block = ('signingConfigs {\n        create("release") {\n'
                 '            storeFile = file(System.getenv("KS_PATH"))\n'
                 '            storePassword = System.getenv("KS_PASS")\n'
                 '            keyAlias = System.getenv("KS_ALIAS")\n'
                 '            keyPassword = System.getenv("KS_PASS")\n        }\n    }\n    ')
        s = s.replace('buildTypes {', block + 'buildTypes {', 1)
        s = s.replace('signingConfigs.getByName("debug")', 'signingConfigs.getByName("release")')
        kts.write_text(s)
    else:
        s = groovy.read_text()
        block = ('signingConfigs {\n        release {\n'
                 '            storeFile file(System.getenv("KS_PATH"))\n'
                 '            storePassword System.getenv("KS_PASS")\n'
                 '            keyAlias System.getenv("KS_ALIAS")\n'
                 '            keyPassword System.getenv("KS_PASS")\n        }\n    }\n    ')
        s = s.replace('buildTypes {', block + 'buildTypes {', 1)
        s = s.replace('signingConfigs.debug', 'signingConfigs.release')
        groovy.write_text(s)
    print('release signing on')
else:
    print('debug signing (KS_PATH nahi mila)')

# ---- app icon (alarm clock, black + gold) ----
def icon(size):
    def sd_circle(x, y, cx, cy, r):
        return math.hypot(x - cx, y - cy) - r
    def sd_ring(x, y, cx, cy, r, w):
        return abs(math.hypot(x - cx, y - cy) - r) - w / 2
    def sd_seg(x, y, ax, ay, bx, by, w):
        px, py, dx, dy = x - ax, y - ay, bx - ax, by - ay
        t = max(0, min(1, (px * dx + py * dy) / (dx * dx + dy * dy)))
        return math.hypot(px - dx * t, py - dy * t) - w / 2
    def sd_rrect(x, y, r):
        qx, qy = abs(x - .5) - (.5 - r), abs(y - .5) - (.5 - r)
        return math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - r
    gold = (212, 175, 55)
    cx, cy = .5, .55
    rows = bytearray()
    for j in range(size):
        rows.append(0)
        for i in range(size):
            x, y = (i + .5) / size, (j + .5) / size
            def cov(d):
                return max(0.0, min(1.0, .5 - d * size))
            a = cov(sd_rrect(x, y, .22))
            k = y * .6
            col = [11 + 14 * k, 11 + 14 * k, 12 + 16 * k]
            layers = [
                (cov(sd_circle(x, y, .26, .2, .105)), gold),
                (cov(sd_circle(x, y, .74, .2, .105)), gold),
                (cov(sd_circle(x, y, cx, cy, .3)), (20, 20, 22)),
                (cov(sd_ring(x, y, cx, cy, .3, .05)), gold),
                (cov(sd_seg(x, y, cx, cy, cx, cy - .2, .04)), (245, 245, 245)),
                (cov(sd_seg(x, y, cx, cy, cx + .14, cy + .06, .05)), (245, 245, 245)),
                (cov(sd_circle(x, y, cx, cy, .035)), gold),
            ]
            for c, rgb in layers:
                c *= a
                col = [col[n] * (1 - c) + rgb[n] * c for n in range(3)]
            rows += bytes([int(v) for v in col] + [int(a * 255)])
    def chunk(t, d):
        return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', size, size, 8, 6, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(bytes(rows), 9)) + chunk(b'IEND', b''))

res = app / 'src/main/res'
for d, sz in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
    (res / ('mipmap-' + d)).mkdir(parents=True, exist_ok=True)
    (res / ('mipmap-' + d) / 'ic_launcher.png').write_bytes(icon(sz))
old = res / 'mipmap-anydpi-v26' / 'ic_launcher.xml'
if old.exists():
    old.unlink()
print('icon done')

# alarm tones
raw = app / 'src/main/res/raw'
raw.mkdir(parents=True, exist_ok=True)
RATE = 22050

def note(freq, sec, fade=False):
    n = int(RATE * sec)
    return [math.sin(2 * math.pi * freq * i / RATE) * (math.exp(-4 * i / n) if fade else 1) if freq else 0 for i in range(n)]

def save(name, data):
    with wave.open(str(raw / (name + '.wav')), 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b''.join(struct.pack('<h', int(v * 28000)) for v in data))

save('tone_beep', (note(1500, .15) + note(0, .1)) * 4 + note(0, .6))
save('tone_bell', note(880, 1.2, True) + note(660, 1.4, True))
save('tone_soft', note(523, .5, True) + note(659, .5, True) + note(784, .5, True) + note(1047, 1.0, True))

# release build in tones ko hata na de
(raw / 'keep.xml').write_text('<resources xmlns:tools="http://schemas.android.com/tools" tools:keep="@raw/*" />\n')
print('patch done')
