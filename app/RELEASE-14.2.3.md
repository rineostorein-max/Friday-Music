# Friday Music 14.2.3 release

Android package: `com.lokify.music.fridayx`. Version code: `1423`.

## Update notifications

No notification account or remote credentials are required. After the app is
opened and Android notification permission is granted, WorkManager checks the
same public website manifest as the in-app dialog. Its six-hour interval is
inexact: Android may delay checks when offline, during battery restrictions, or
after force-stop. Only a new version gets a notification. Tapping the alert
opens the website; downloads remain click-only. The startup dialog and header
bell do not depend on Android notification permission.

## Build on GitHub

A push to `main` that changes the app or workflow runs Flutter tests and builds
a release-mode APK. If no signer is configured, that run uses a throwaway CI
key to test compilation and does not publish an installer.

To publish, go to **Actions → Build Friday Music APK → Run workflow** on
`main` and enable `publish_release`.

- **Existing 14.2.2 signer:** set the Actions secrets
  `FRIDAY_KEYSTORE_BASE64` (base64-encoded original keystore) and
  `FRIDAY_KEYSTORE_PASSWORD`. Set Actions variable `FRIDAY_KEY_ALIAS` if the
  alias differs from `friday-music`, and secret `FRIDAY_KEY_PASSWORD` if the
  key and store passwords differ. Keep the original keystore backed up.
- **New permanent signer:** put a short-lived fine-grained GitHub token scoped
  only to this repository with **Secrets: Read and write** in Actions secret
  `FRIDAY_SIGNING_BOOTSTRAP_TOKEN`. Run once with `create_key_if_missing` on
  and `publish_release` off. The workflow generates one key and stores it
  for later runs. When the two signing secrets have been created, remove
  the bootstrap secret and revoke the token. Do not recreate the keystore
  for each release or paste secrets into chat.
- Publishing a differently signed build requires the explicit
  `allow_new_signer_release` input. Such a build cannot update 14.2.2 in
  place, and uninstalling 14.2.2 may lose playlists, downloads and settings.

## Website rollout

Check APK version, package, signer and official release asset before touching
the website. With a matching signer, update `FridayMusicApp/update.json` to
`1423` and the verified APK URL, and verify the live Download APK button.
With a different signer, do not use the existing manifest to prompt 14.2.2
users to install an incompatible update. Label any fresh-install download,
and keep the existing update path intact until a migration is agreed.

On an Android device, open the app, grant its notification permission, and
test against a staged higher-version manifest. Verify background notification,
tap-through, popup, bell, and lack of duplicate alerts. Use a staging setup:
never advertise a fake higher version to production users. Verify Home with an
empty cache, a staged 50-track batch, no network, and during scrolling.
