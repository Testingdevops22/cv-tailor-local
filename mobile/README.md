# CV Tailor for Android and iPhone (Mac and Windows later)

Share a job screenshot or link to CV Tailor (on iPhone, add it inside the app). It reads the post on your phone, scores your fit,
and drafts a tailored CV (PDF), an email, a cover note, a LinkedIn note and form answers.
Your mail app opens with everything filled in; you press Send.

## Three ways it can write (chosen at first launch, changeable in Settings)

- **Free, on this phone:** Qwen 3.5 2B (Apache 2.0) runs inside the app after a one-time 2.1 GB download.
  Offline, no cost, nothing leaves the phone. It writes a new summary and skills line and the
  app reorders your own CV bullets; it never rewrites your experience. Android 11+ (arm64), or a recent iPhone with 8 GB memory.
- **Your paid AI:** your own Claude API key (billed per use by Anthropic). Best writing. Sends the
  job post and your CV with phone, email and ID numbers removed. A Claude chat subscription
  can't be connected to other apps.
- **Your own Claude or ChatGPT app:** for a chat subscription you already have. One tap copies the
  prompt (personal details removed) and opens your app; you paste the reply back.

## Privacy
- Profile, CV and jobs are stored in one AES-GCM encrypted file; the key and the API key live in
  secure storage (Android Keystore, iPhone Keychain).
- Aadhaar and PAN: only the last 4 characters can be kept.
- Screenshots are read on the phone with Google ML Kit.

## Getting the Android app
Every push to `mobile/` on main rebuilds the app and puts `cv-tailor-android.apk` on the repo's
Releases page (release `android-latest`). Download it on your phone and open it (allow "install
unknown apps" for your browser or file manager once). Android 11 or newer.

## Getting the iPhone app (free Apple ID, from your Mac)
Every push to `mobile/` on main also builds `cv-tailor-iphone.ipa` on a Mac runner and puts it on
the Releases page (release `ios-latest`). It's unsigned; your Apple ID signs it when you install it.

1. On your Mac, download the `.ipa` from the `ios-latest` release and install Sideloadly from sideloadly.io.
2. Connect the iPhone by cable, unlock it and tap Trust if it asks.
3. Open Sideloadly, drop the `.ipa` in, pick your iPhone, enter your Apple ID and press Start.
   (Sideloadly may ask you to enable its Mail plug-in first; its FAQ has the steps.)
4. On the iPhone: Settings > Privacy & Security > Developer Mode > On (it restarts), then
   Settings > General > VPN & Device Management > your Apple ID > Trust.
5. Open CV Tailor.

With a free Apple ID the app stops opening after 7 days: install the newest `.ipa` again the same
way, with the same Apple ID, and your CV and jobs stay. A free Apple ID allows 3 sideloaded apps
at a time. With a paid Apple Developer account ($99 a year) it could go through TestFlight instead.

iPhone differences:
- Add jobs inside the app (New job > Screenshot, Link or Paste text). Sharing from Photos or
  LinkedIn straight into the app needs a share extension, which a free Apple ID can't sign.
- "Email it" opens Apple Mail when it has an account; otherwise it opens the share sheet with
  the CV PDF and the email text, so you can send it from Gmail or Outlook.
- Free on-phone mode needs a recent iPhone with 8 GB memory (iPhone 15 Pro or newer). If the app
  closes while writing, switch to another option in Settings.

## Building yourself
Android:
```
cd mobile
flutter create --platforms=android --org online.innovatict --project-name cv_tailor .
python3 tool/patch_android.py .
flutter pub get && flutter test
flutter build apk --release --target-platform android-arm64
```
iPhone (on a Mac with Xcode):
```
cd mobile
flutter create --platforms=ios --org online.innovatict --project-name cv_tailor .
python3 tool/patch_ios.py .
flutter pub get
flutter build ios --config-only --release --no-codesign && python3 tool/patch_ios.py .
flutter build ios --release --no-codesign
```
