import pathlib

app = pathlib.Path('android/app')
kts = app / 'build.gradle.kts'
groovy = app / 'build.gradle'

if kts.exists():
    s = kts.read_text()
    s = s.replace('compileOptions {', 'compileOptions {\n        isCoreLibraryDesugaringEnabled = true', 1)
    s += '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
    kts.write_text(s)
    print('patched build.gradle.kts')
else:
    s = groovy.read_text()
    s = s.replace('compileOptions {', 'compileOptions {\n        coreLibraryDesugaringEnabled true', 1)
    s += "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n"
    groovy.write_text(s)
    print('patched build.gradle')

rules = [
    '-keepattributes Signature',
    '-keepattributes *Annotation*',
    '-keep class com.dexterous.** { *; }',
    '-keep class com.google.gson.reflect.TypeToken { *; }',
    '-keep class * extends com.google.gson.reflect.TypeToken',
]
(app / 'proguard-rules.pro').write_text('\n'.join(rules) + '\n')
print('proguard rules added')
