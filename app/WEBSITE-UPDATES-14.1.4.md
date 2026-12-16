# Friday Music v14.1.4 website-update revision

On Android, a GitHub-flavor release checks the public GitHub Pages manifest once
after the first frame. It reads the installed app's Android versionCode through
the audio-service activity; it does not compare display names. Unavailable or
invalid responses are ignored. The Update button opens the project website in
the external browser. The app does not install any APK itself.

Website: https://rineostorein-max.github.io/FridayMusicApp/
Manifest: https://rineostorein-max.github.io/FridayMusicApp/update.json

The public v14.1.4 APK has build code 224, so the live manifest advertises 224
until the corresponding APK changes. Do not advertise a higher code before
uploading and verifying the matching APK. An in-place Android update must use
the installed build's application ID and original signing certificate, plus a
higher versionCode. The already-distributed v14.1.4 APK does not gain this
checker from a website edit alone.

GPL notices and matching source distribution are retained; the Settings
Developer screen itself shows only the developer name and app version.
