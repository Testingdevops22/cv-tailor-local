# CV Tailor for Android (and later iPhone, Mac, Windows)

Share a job screenshot or link to CV Tailor. It reads the post on your phone, scores your fit,
and drafts a tailored CV (PDF), an email, a cover note, a LinkedIn note and form answers.
Your mail app opens with everything filled in; you press Send.

## Two ways it can write (chosen at first launch, changeable in Settings)

- **Free, on this phone:** Qwen 3.5 2B (Apache 2.0) runs inside the app after a one-time 2.1 GB download.
  Offline, no cost, nothing leaves the phone. It writes a new summary and skills line and the
  app reorders your own CV bullets; it never rewrites your experience. Android 11+, arm64.
- **Your paid AI:** your own Claude API key (billed per use by Anthropic). Best writing. Sends the
  job post and your CV with phone, email and ID numbers removed. A Claude chat subscription
  can't be connected to other apps.

## Privacy
- Profile, CV and jobs are stored in one AES-GCM encrypted file; the key and the API key live in
  Android Keystore-backed secure storage.
- Aadhaar and PAN: only the last 4 characters can be kept.
- Screenshots are read on the phone with Google ML Kit.

## Getting the APK
Every push to `mobile/` builds `app-release.apk` on GitHub Actions (Actions tab → latest
"Android app" run → Artifacts → cv-tailor-android). Unzip, copy the APK to your phone and open it
(allow "install unknown apps" for your file manager once).

## Building yourself
```
cd mobile
flutter create --platforms=android --org online.innovatict --project-name cv_tailor .
python3 tool/patch_android.py .
flutter pub get && flutter test
flutter build apk --release --target-platform android-arm64
```
