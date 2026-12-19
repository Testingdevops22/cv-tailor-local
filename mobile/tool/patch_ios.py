"""Patch the iOS project that `flutter create --platforms=ios` makes.

Run from mobile/ after flutter create (and again after `flutter build ios --config-only`,
which writes the Podfile). Safe to run more than once.
"""
import pathlib
import plistlib
import re
import sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".")
ios = root / "ios"
MIN_IOS = "16.0"
BUNDLE_ID = "online.innovatict.cvtailor"

# Info.plist: app name, why it asks for Photos, no export-compliance prompt.
info_path = ios / "Runner" / "Info.plist"
with info_path.open("rb") as f:
    info = plistlib.load(f)
info["CFBundleDisplayName"] = "CV Tailor"
info["CFBundleName"] = "CV Tailor"
info["NSPhotoLibraryUsageDescription"] = "CV Tailor reads the job screenshot you pick. It stays on your iPhone."
info["NSCameraUsageDescription"] = "CV Tailor can read a job post you photograph. It stays on your iPhone."
info["ITSAppUsesNonExemptEncryption"] = False
# Lets the "Email it" and "Open my AI app" buttons check for the apps that can open these.
info["LSApplicationQueriesSchemes"] = ["mailto", "https", "googlegmail", "ms-outlook"]
# Your CV and tailored PDFs show in the Files app under "On My iPhone > CV Tailor".
info["UIFileSharingEnabled"] = True
info["LSSupportsOpeningDocumentsInPlace"] = True
with info_path.open("wb") as f:
    plistlib.dump(info, f)

# Xcode project: minimum iOS version and bundle id.
pbx = ios / "Runner.xcodeproj" / "project.pbxproj"
s = pbx.read_text()
s = re.sub(r"IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;", f"IPHONEOS_DEPLOYMENT_TARGET = {MIN_IOS};", s)
s = re.sub(r"PRODUCT_BUNDLE_IDENTIFIER = online\.innovatict\.cvTailor(\.RunnerTests)?;",
           lambda m: f"PRODUCT_BUNDLE_IDENTIFIER = {BUNDLE_ID}{m.group(1) or ''};", s)
pbx.write_text(s)

# Podfile (exists after the first config-only build): platform and every pod's minimum.
podfile = ios / "Podfile"
if podfile.exists():
    p = podfile.read_text()
    p = re.sub(r"^#?\s*platform :ios, '[0-9.]+'", f"platform :ios, '{MIN_IOS}'", p, flags=re.M)
    if "IPHONEOS_DEPLOYMENT_TARGET'] =" not in p:
        p = p.replace(
            "flutter_additional_ios_build_settings(target)",
            "flutter_additional_ios_build_settings(target)\n"
            "    target.build_configurations.each do |config|\n"
            f"      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '{MIN_IOS}'\n"
            "    end",
        )
    podfile.write_text(p)

print("iOS project patched: min iOS", MIN_IOS, "bundle id", BUNDLE_ID,
      "podfile" if podfile.exists() else "(no Podfile yet)")
