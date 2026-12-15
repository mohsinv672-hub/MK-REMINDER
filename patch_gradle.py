import math, pathlib, struct, wave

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
