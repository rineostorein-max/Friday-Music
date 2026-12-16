# Friday Music 14.2.0

The website edition is a separate Android install: com.lokify.music.fridayx,
versionName 14.2.0, versionCode 1420. It does not replace 14.1.4 or copy
its app data. Keep this application ID and the same release signer for
all later website updates.

Settings ends with Friday Music, v14.2.0, and Abdul Samad. On startup the
website edition checks the HTTPS update.json, ignores failures and
non-newer codes, and opens the website if the user chooses Update. The
website downloads only when the user presses Download APK.

## Android build and release

For a standard Flutter build, configure the private release signer and run:
`flutter build apk --release --flavor github --dart-define=FRIDAY_ANDROID_VERSION_CODE=1420`.

The shipped package can also be reproduced with the verified 14.1.4
Android shell, this project's release Flutter AOT bundles/assets for all
three ABIs, and scripts/package_friday_1420.py. This procedure reuses the
matching, unmodified engine, Android native code and resources, and
changes the application package and version metadata. Pass the build
code above into AOT via Flutter's Dart defines. Confirm that the define,
pubspec build number and actual APK Android versionCode agree. The
assembly script checks the input shell digest. Run zipalign, sign with the
private Friday Music release signer, and verify the signer and badging.

Upload the installer and corresponding source to GitHub Releases.
After confirming the signed APK is publicly downloadable, publish the
identical code, version name and installer URL in FridayMusicApp/update.json.
Never store keystore files or passwords in source control.
