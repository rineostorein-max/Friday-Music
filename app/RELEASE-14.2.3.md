# Friday Music 14.2.3 release

Package: `com.lokify.music.fridayx`. Version code: `1423`.
Home shows cached songs first and prepares the next batch in the background.
The existing app-open update pop-up and bell are separate from OneSignal push.

## Configure Android push (once)

1. In Firebase, register the Android package above and download its Android
   client configuration (`google-services.json`).
2. Configure Android / Google FCM in OneSignal using the **same Firebase
   project**. The Firebase FCM service-account credential goes in OneSignal,
   never in GitHub or chat.
3. In GitHub, open **Settings → Secrets and variables → Actions**. Under
   **Variables**, set `FRIDAY_ONESIGNAL_APP_ID` to the App ID found under
   OneSignal **Settings → Keys & IDs**. Under **Secrets**, set
   `FRIDAY_GOOGLE_SERVICES_JSON` to the contents of the Android client config
   (not the Firebase service-account JSON).
4. The workflow passes the ID to Dart with `--dart-define`. The service reads
   it in `lib/services/friday_push_notifications.dart`; no source edit needed.
   Keep the app's Android notification permission enabled. To verify delivery,
   install the test APK, open it once, grant notification permission, check
   for a subscribed Android device in OneSignal, then send a push only to that
   test device while the app is in the background. An Android force-stop is
   not the same as closing the app. Older APKs without the SDK cannot receive
   this push. Publishing an APK does not itself send a OneSignal message.

## Build on GitHub

Use **Actions → Build Friday Music APK → Run workflow** on `main`. Leave
`publish_release` off for a test build; find the APK under the run's
**Artifacts**.

- **Existing 14.2.2 signer:** set the Actions secrets
  `FRIDAY_KEYSTORE_BASE64` (base64-encoded original keystore) and
  `FRIDAY_KEYSTORE_PASSWORD`. Set Actions variable `FRIDAY_KEY_ALIAS` if the
  alias differs from `friday-music`, and secret `FRIDAY_KEY_PASSWORD` if the
  key and store passwords differ. Keep the original keystore backed up.
- **No existing signer:** to generate one key and reuse it, add a short-lived
  fine-grained GitHub token limited to this repository with **Secrets:
  Read and write** as Actions secret `FRIDAY_SIGNING_BOOTSTRAP_TOKEN`.
  Run once with `create_key_if_missing` on and `publish_release` off.
  The job saves the new signer and password as repository secrets before
  building. Once they exist, delete the bootstrap secret and revoke the token.
  Never recreate the key per build or paste secrets into chat.
- For a release, enable `publish_release`. The workflow verifies the APK
  version, package, signature and certificate against 14.2.2 and refuses to
  overwrite an existing release. A different signer can only be released by
  also enabling `allow_new_signer_release`. It **cannot** replace 14.2.2,
  and uninstalling the old app may lose local data.

## Website rollout

Verify the signed APK is downloadable from the release, not the generated
source ZIP. Test the in-place update on a device with 14.2.2. Only advertise
it as an in-app update to 14.2.2 users when the signer matches. If the signer
changed, coordinate a fresh-install migration and label the website download
accordingly rather than offering a broken in-place update. Keep the website's
download click-only and the existing app-open popup independent of OneSignal.

References: [OneSignal Flutter setup](https://documentation.onesignal.com/docs/en/flutter-sdk-setup),
[Android FCM credentials](https://documentation.onesignal.com/docs/en/android-firebase-credentials),
[GitHub Actions secrets](https://docs.github.com/en/actions/security-for-github-actions/security-guides/using-secrets-in-github-actions).
