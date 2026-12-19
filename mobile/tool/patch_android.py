"""Adds what CV Tailor needs to the Android project that `flutter create` generates.
Safe to run more than once."""
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
manifest = root / "android/app/src/main/AndroidManifest.xml"
m = manifest.read_text()

if "android.permission.INTERNET" not in m:
    m = m.replace("<application", '<uses-permission android:name="android.permission.INTERNET"/>\n    <application', 1)

m = m.replace('android:label="cv_tailor"', 'android:label="CV Tailor"')
m = re.sub(r'android:launchMode="\w+"', 'android:launchMode="singleTask"', m, count=1)

SHARE = """
            <!-- Receive job screenshots and links shared from other apps -->
            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="image/*" />
            </intent-filter>
            <intent-filter>
                <action android:name="android.intent.action.SEND" />
                <category android:name="android.intent.category.DEFAULT" />
                <data android:mimeType="text/*" />
            </intent-filter>"""
if "android.intent.action.SEND\"" not in m:
    # after the MAIN/LAUNCHER intent filter
    idx = m.index("</intent-filter>") + len("</intent-filter>")
    m = m[:idx] + SHARE + m[idx:]

QUERIES = """
    <queries>
        <intent>
            <action android:name="android.intent.action.SENDTO" />
            <data android:scheme="mailto" />
        </intent>
        <intent>
            <action android:name="android.intent.action.SEND" />
            <data android:mimeType="*/*" />
        </intent>
        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="https" />
        </intent>
    </queries>"""
if "android.intent.action.SENDTO" not in m:
    m = m.replace("</manifest>", QUERIES + "\n</manifest>")
manifest.write_text(m)

gradle = root / "android/app/build.gradle.kts"
g = gradle.read_text()
# The on-phone model runtime (LiteRT) needs Android 11 (API 30) or newer.
g = re.sub(r"minSdk\s*=\s*[\w.]+", "minSdk = 30", g)
# receive_sharing_intent 1.9 compiles against Android API 37.
g = re.sub(r"compileSdk\s*=\s*[\w.]+", "compileSdk = 37", g)
g = g.replace('applicationId = "online.innovatict.cv_tailor"', 'applicationId = "online.innovatict.cvtailor"')
gradle.write_text(g)
# ML Kit's plugin references the Chinese, Devanagari, Japanese and Korean recognisers,
# which this app doesn't ship (Latin only). Tell R8 that's fine.
rules = root / "android/app/proguard-rules.pro"
rules.write_text("""-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
""")
g = gradle.read_text()
if "proguard-rules.pro" not in g:
    g = g.replace(
        'signingConfig = signingConfigs.getByName("debug")',
        'signingConfig = signingConfigs.getByName("debug")\n'
        '            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")',
        1,
    )
    gradle.write_text(g)
print("patched", manifest, gradle, rules)
