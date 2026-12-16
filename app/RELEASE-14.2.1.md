# Friday Music 14.2.1

Android package: com.lokify.music.fridayx. Build code: 1421. This release
updates 14.2.0 in place when signed with the same release signer.

Tapping the selected Home or Search tab once returns it to the top.
Settings and Library navigation are unchanged. Search shows a single
loading spinner at a time. The Home developer dialog and the last
Settings row show the blue developer mark.

Build with `flutter build apk --release --flavor github --dart-define=FRIDAY_ANDROID_VERSION_CODE=1421`
and the private Friday Music release signer. To reproduce the published
native-shell build, use scripts/package_friday_1421.py with the exact
14.2.0 APK, fresh Flutter release assets and the three ABI AOT libraries;
align and sign with the same release certificate. Do not include private
signing material in the source archive.

Publish the verified APK before bumping FridayMusicApp/update.json to
1421. On opening the previous website edition online, the Update popup
opens the website. The user downloads the APK and confirms installation
in Android. Closing the app does not trigger a push notification.
