# Friday Music 14.2.3
Android package com.lokify.music.fridayx, version code 1423.

- Home renders cached songs immediately when a saved batch is available.
- Four seconds after Home starts, the app begins preparing the next batch of 50
  unique song records. An incomplete batch does not replace a working one.
- The update notification, pending-update bell, and website download flow are unchanged.

Build using the 14.2.2 release signer and the same package ID:

    flutter build apk --release --flavor github --dart-define=FRIDAY_ANDROID_VERSION_CODE=1423

Verify the APK version and signer and perform an in-place installation over
14.2.2 before publishing. After the official APK is downloadable, publish the
1423 manifest and matching website download link. Do not advertise a source
archive or an APK signed with a different key.
