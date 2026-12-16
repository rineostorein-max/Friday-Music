# Lokify for Android

Lokify is based on the `rineostorein-max/Lokify` fork of Musify by gokadzev and contributors (base commit `79c1f48b3cc9e8d9fd965df3b0f761d984cf6e64`). This derivative changes the displayed name, supplied artwork, and Android identity; package dependencies and the music, playback, and library implementations are unchanged. Lokify installs as `com.lokify.music`, independent of Musify. Android update checks look only at the Lokify fork, so they do not offer the original app as an update. See LICENSE for GPLv3 terms.

Build with Flutter 3.50.2, Java 17 or later, Android SDK 36, NDK 28.2.13676358, and Gradle 9.5.1 (wrapper). Provide the release keystore as `android/app/key.jks` and create `android/key.properties` with `keyAlias`, `keyPassword` and `storePassword`. Store signing credentials separately and reuse the original Lokify key for further updates. Run:

```sh
flutter pub get --enforce-lockfile
flutter build apk --release --flavor github --no-pub
```

The generated universal APK is `build/app/outputs/flutter-apk/app-github-release.apk`.

## Lokify 11.0.0 (192)

Echo Music (GPLv3), reference revision 1be767ce012f9d166781c2588d337c43dc2604d8, supplies the reference for the featured carousel, mood chips, library shortcut grid, floating player, and public new-release data adapter. The Compose interface was independently ported to Flutter. Lokify settings, navigation, local storage, queue, and its existing player/download operations remain the app backend. The APK does not bundle the reference screenshots or any music. Editorial cards are labeled separately from live results.

Default builds keep the original package ID. Use the original Lokify signing key for an in-place update. If that key is unavailable, set `LOKIFY_SIDE_BY_SIDE=1` for a separate `com.lokify.music.mix` install, which leaves the original app and its data alone. Local storage and offline files are not automatically shared between the two packages. Use a separate signing key for the side-by-side build.

## Lokify 12.0.0 (193)

The Android redesign preserves the original featured carousel, Settings, bottom tabs, in-app floating mini-player, and native audio/storage implementations. It adds a floating Home app bar, pull-to-refresh, rotating Malayalam discovery, selected release artwork, and an artwork-led portrait player with real queue, lyrics, and share controls. The Malayalam song feed uses targeted public metadata, with conservative language filtering and separate editorial fallbacks. No audio, video, or private screen recording is bundled.

The separate build uses the same name with application ID `com.lokify.music.v12` and a new signing certificate. It does not upgrade `com.lokify.music.mix` in place or automatically transfer that installation's settings, favorites or downloaded files. Future updates to `com.lokify.music.v12` should reuse its Android signing key.

To build from source with the standard Gradle pipeline, set `LOKIFY_SIDE_BY_SIDE=1` and use the setup in the first section. The delivered UI-only APK was built with Flutter 3.50.2 ahead-of-time compilation for all three ABIs. It reuses the verified 11.0.0 native APK shell, which was built from the same unchanged dependency lock, Android integration, and Flutter engine. See `scripts/package_lokify_aot.py` for the exact shell input digest and packaging recipe; the final APK must be aligned and signed after packaging.

## Lokify 12.1.0 (194)

This release upgrades Lokify 12.0.0 in place using the same Android package ID
and signing certificate. It keeps Settings and the dependency lock unchanged.
Home starts with Malayalam editorial selections, requests Malayalam metadata,
and rotates Quick picks, featured songs, releases, and artist entries on refresh.
Existing listening history and likes provide a small local personalization signal;
external related-song suggestions remain subject to the existing Settings switch.
Fallback selections are metadata only, not bundled audio.

The edition adds album-art palette tinting, release browsing, player lyrics previews,
deduplicated library shortcuts, and atomic writes for offline audio. The normal
Gradle build instructions above still apply. For the alternate AOT packaging route,
the current `scripts/package_lokify_aot.py` takes the verified delivered Lokify
12.0.0 APK, the Flutter release AOT artifact directory, and the unsigned output APK.
Align and sign the result with the existing Lokify 12 release key.

## Lokify 12.2.0 (195)

The Home catalog uses one deduplicated, lazily loaded track collection across the
four-row horizontal shelf and the vertical list beneath Artists. It reads the
provider's continuation pages and proceeds through related Malayalam catalog
queries. Remote availability controls how far the library can load. Refresh
invalidates previous requests; temporary errors offer a retry without clearing
visible tracks. The track tint is placed below the category chips, not behind
the title bar. The player ends at Lyrics, with independent full-screen Lyrics
and Releases routes, a visible Back action, and distinct Download, in progress,
and saved-offline states. The backend download implementation and Settings from
12.1.0 remain unchanged.

The Android package and signing certificate are the same as Lokify 12.1.0. The
alternate AOT packaging script now requires that exact 12.1.0 APK as its native base.

## Lokify 12.3.0 (196)

Liquid Glass styling on the landing page, bottom navigation, mini-player,
library shortcuts, portrait/landscape player, lyrics and accent picker.
Blur is confined to small chrome layers; cards and track colors use inexpensive
painted gradients. The Home wash begins behind the header and fades by mid-screen.
The player no longer shows the Queue card or other player Queue panels; the
underlying playback and next/previous behavior are unchanged. The lyrics preview
sits below the player and does not scroll the parent on a lyric clock update.
Full-screen lyrics still support line seeking, timing adjustment, and sharing.
Radio is no longer a Library shortcut. The accent picker commits one selection
and updates cohesive light/dark palettes without cross-theme interpolation.

No dependency or native-player changes. For the alternate AOT packaging route,
the checked native base is the prior 12.2.0 APK. Reuse the Android package ID
and signing key to update an existing Lokify 12 build without uninstalling it.

## Lokify 12.4.0 (197)

Aligns the first Home poster to the category row and reduces their vertical
spacing. The cover rail still scrolls horizontally. The expanded lyrics screen
lays out its heading, track metadata and lyrics sequentially with a single
safe-area inset. The player has a plain back arrow and a borderless inline
lyrics view right below playback. It displays current synced lines (or a short
plain preview) and an explicit empty state; tapping the area or the Lyrics
action opens the same full-screen route. Only the inner lyrics viewport scrolls
on playback updates. No change to native playback, app data, or dependencies.

The alternate packaging script uses the verified 12.3.0 native APK and the
same package ID and signing key for in-place installation.

## Lokify 12.5.0 (198): Android updates and animated lyrics

The player fades and lifts the current timed lyric as it changes, without moving the
player. One lyric may wrap to two display rows. Plain lyrics are limited to two
preview rows; tapping still opens the full version. Reduced Motion is respected.

### Release setup and future updates

1. Create the **public** GitHub repository `rineostorein-max/Lokify-Android`.
   Push the corresponding source, retain GPL notices, and exclude signing keys,
   passwords, device recordings and build caches. If using a different repository,
   change `lokifyReleaseRepo` before distributing your first update-enabled build.
2. Build version `12.5.0+198` (or the next newer name/build code) as
   `com.lokify.music.v12` using the original Lokify 12 signing certificate.
   Set `LOKIFY_SIDE_BY_SIDE=1` for Gradle builds. Commit and push the exact source
   and a matching stable tag, e.g. `v12.5.0`.
3. Under **Releases → Draft a new release**, use that tag, attach the signed
   universal APK named exactly **Lokify.apk** and the matching source ZIP,
   then publish as latest (not as a prerelease). Or, with GitHub CLI and Android
   build tools, run `scripts/publish_lokify_release.sh VERSION APK SOURCE_ZIP NOTES_FILE`.
   Do not upload the signing key. The helper verifies the APK's application ID,
   name, certificate, and increasing build code against the current latest release.
4. On Android, accept **Check for Updates?** (or enable update checks in Settings).
   Lokify checks on launch and when returning to the foreground, at most once
   per five minutes in a running session. Settings can still check manually.
   The update dialog opens the official GitHub APK download when the user taps
   Download. Android then asks for install confirmation. Users who chose not to
   check or are offline do not receive automatic prompts. This is an in-app
   alert, not background push or a silent install.

**Older installed versions:** 12.4 and previous builds don't query the new
repository. Users can install the new APK over a Lokify 12 build, with no
uninstall. Updating 12.4 via its old in-app check would require an additional
compatible bridge on the original repository's `update/check.json` branch
path and a matching numeric release and APK there. Do not enable a legacy
bridge indiscriminately: the original feed does not distinguish different
Android application IDs that might also be using it.

For the optional local AOT-only packaging route, the exact 12.4.0 APK is now
the verified native base. This build does not change native audio or dependencies.

## Lokify 12.6.0 (199)

About shows the Lokify project credit, installed version, and an update check
with release notes and an Update button. The original project credits and GPL
notices are preserved in Open-source licenses and in this source. Existing
12.5 builds see this stable release from the same GitHub release feed. Android
still requires confirmation after downloading the signed APK.

Lyrics keep Musify's LRCLIB search and add Echo Music's track-ID lookups via
SimpMusic and YouTube Music as fallbacks. Plain lyrics are never assigned fake
timestamps. Provider availability and song coverage vary. The inline player
transitions between the music-note icon and the current line at its timestamp;
full lyrics remain a tap away. No lyrics are bundled into this release.

## Lokify 12.7.0 (200)

The About developer card shows Abdul Samad and Developer without a photo or
external/code shortcut icons. The displayed version, update control, and open
source notices remain available. Home, search presentation, library, and player
UI were not redesigned.

On 12.7+, use **Settings → About → Update notifications** and grant Android
notification permission. The native scheduler checks the official Lokify stable
release with a network connection, about every 30 minutes when Android allows.
Battery restrictions and force stop can delay or prevent background checks.
It deduplicates alerts by version and honors Lokify offline mode. This is a
local notification generated by the phone, not cloud push, and does not bypass
Android's install confirmation. Older builds receive this release through
their existing foreground update popup.

This release adds two native classes and manifest declarations without new
runtime dependencies. For the alternate packaging path, compile the alert DEX
with `scripts/build_update_alert_dex.sh` and supply that DEX as the fourth
argument to `scripts/package_lokify_aot.py`. Use the matching Flutter embedding,
Android platform 36, Android build tools 36, and ECJ. The 12.6.0 signed shell is
hash-pinned. Verify the final package ID, certificate, alignments, manifest
permissions, JobService, launcher, and original audio code before release.

Upstream review watch: Musify `gokadzev/Musify` and Echo Music
`EchoMusicApp/Echo-Music`. Review nonvisual commits first (search, lyrics,
metadata, playback, settings). Echo is a separate Kotlin app; port and test
compatible changes rather than replacing or merging whole applications.
Nothing from upstream is installed directly or signed automatically.

## Lokify 12.8.0 (201)

Home replaces its Releases cards with another four-row sideways song shelf.
Library folders use the same on-device storage as earlier builds; the create
shortcut is next to Recently played. Settings keep Preferences, Tools and
Other → About. Local network sync no longer starts on launch, and the sponsor
promotion is gone. About retains its open-source notices and release controls.

Search prefers the YouTube Music Songs catalog, with a music-evidence-only
YouTube fallback. Online Android users can tap the Now Playing cover to check
for the official linked music video. Lokify uses the official YouTube Android
WebView embed: availability depends on YouTube, and some tracks have no video
or forbid embedding. The audio path, saved tracks and lyrics are unchanged
by opening the video. Only one playback surface should be active at once.

The updater continues to check the same stable GitHub Releases feed; no
daily release or background APK install is configured. The 12.8 alternate
packager uses the verified 12.7 APK and keeps its manifest declarations and
audio classes. Rebuild DEX2 with the update components and the video factory
using `scripts/build_update_alert_dex.sh`, then supply it as the fourth argument
to `scripts/package_lokify_aot.py`. Sign with the existing Lokify 12 key.

## Lokify 12.8.1 (202): startup recovery

The signed APK uses the exact original 12.6 Android launcher and first DEX.
12.8.0's added Activity referenced unobfuscated Flutter Java classes that
the minified first DEX did not expose. Those classes are not used at startup
or loaded by the build. Optional features are isolated, non-exported Android
screens that only use the Android SDK: tap a cover, select Play music video,
and press Back to cover to return; go to About → Update notifications for
the Android notification preference. The existing foreground release checking
and data storage are unchanged. Install this signed build over 12.8.0 without
deleting app data.

Run `scripts/build_android_optional_dex.sh` with Android platform 36's
android.jar, build tools' d8, and ECJ. Supply that DEX and the signed 12.6.0 APK
to `scripts/package_lokify_aot.py`. Before distributing, run
`python3 scripts/verify_startup_abi.py APK ORIGINAL_12_6_APK PATH_TO_AAPT2`
and test a launch after installing over the broken release on Android.

## Lokify 12.9.0 (203): native Android update

This is the same native Lokify app, not the hybrid PWA. Android's app id,
signature and saved data are preserved. The optional web video screen and
Android release notification job were removed; existing foreground opt-in
release checks still use the original feed. Legal notices and upstream credits
are unchanged in the source distribution and bundled assets.

The verified 12.6 native shell has the same engine and original executable
launcher, with no secondary DEX required. Build ABI-specific Flutter release
AOT snapshots and flutter_assets with Flutter 3.50.2 (flavor github), then run
`python3 scripts/package_lokify_aot.py BASE_12_6_APK OUTPUT_DIRECTORY UNSIGNED_APK`.
Zipalign with `-P 16 4`, sign with the owner's existing Lokify 12 certificate,
and run `python3 scripts/verify_startup_abi.py SIGNED_APK BASE_12_6_APK AAPT2`.
Never publish private signing credentials.

Home categories use the existing YouTube Music Songs catalog and its
provider-published chart. The public search path accepts official audio-track
metadata and validates duration before display; there is no generic YouTube
search fallback. This build does not use a YouTube Data API v3 credential.
Selections start on Malayalam; local listening history helps rank in-category
items. The live charts and catalog still depend on provider availability.

## Lokify 13.0.0 (204)

Native Android update: navy splash in all system themes; 900 ms mini-player
dismiss gesture; direct user playlists with no folder or global delete control;
rapid Next and song-scoped lyrics; refreshed Home without its playlist shelf;
shared Developer information in a dismissible, blurred Home dialog. Untimed
lyrics retain their plain-text preview; the timed highlight uses provider timing
when available. Existing stored playlists stay accessible without deleting folders
or song data on disk.

For the alternate AOT-only route, run the script with the exact verified 12.6.0
shell, the 13.0.0 Flutter AOT artifacts, and the unsigned output destination.
Its only native resource changes are the Android splash background values.
Use the original Lokify 12 release key and package ID for in-place installation.

## Lokify 13.0.1 (205)

Updates only the mini-player's playback-reactive wave, lyric timing and
scrolling, the completed-download label, and the Home Developer dialog spacing.
The wave does not sample playback audio and stops when the track is paused.
True synchronized lyrics require timestamps for the matching track recording.
The Android package, signing identity, resources, permissions, and native
runtime remain unchanged from 13.0.0. The AOT packaging route still uses the
exact verified 12.6.0 shell.

## Lokify 13.0.2 (206)

The mini-player paints actual elapsed playback around the artwork. Now Playing
shows the queue entry's real playlist or mix name when one exists, and marks
tracks saved to editable Library playlists in yellow. Full Lyrics follows
provider timestamps; plain lyrics remain readable without simulated timing.

Home requests fresh pages and queries and stores exact seen song, album and
artist IDs on-device. It does not recycle a previous edition when new catalog
results run out. Local play counts and likes inform language, mood and artist
preferences; a user-selected category and the explicit playback queue still
take precedence. Strict music-only search remains enabled.

The requested Settings controls were removed. Existing downloads and
playlists remain intact, and previously enabled release checks still use the
same GitHub release feed. No SponsorBlock network requests are made.

This release retains the Lokify name, artwork, Android package, signature,
and native code/permissions. The same pinned 12.6.0 shell and original Lokify
signing key are needed for the alternate AOT build and in-place upgrades.

## Lokify 13.0.3 (207)

The mini-player has live Previous and Next controls and a plain white ring
around the paused transport button. The album-art progress ring remains.
Automatic queue extension shares the fetch with an explicit Next tap and
does not replace the track if the user has already changed selection.
Confirmed Arabic listening preferences now affect Home and autoplay
suggestions. Malayalam remains the starting category for new listeners.
Explicit category selections and playback queues keep precedence. The
Android name, icon, package ID, signing certificate and native shell are unchanged.

## Friday Music 14.0.2 (212)

Removes the Local files shortcut and its Settings switch without deleting
downloads, playlists, or local media. The Android Equalizer reads the device's
bands without requiring a song to be playing. Saved settings are applied to the
active playback session and restored when Android creates a new session.

## Friday Music 14.0.3 (213)

Changes only the Settings → Developer page and version metadata. The Musify
app is the Flutter base; Echo Music has informed UI and music-service work.
The original project marks are shown only as attribution.

- Musify icon: [upstream Fastlane app icon](https://github.com/gokadzev/Musify/blob/master/fastlane/metadata/android/en-US/images/icon.png).
- Echo Music icon: [upstream Android launcher icon](https://github.com/EchoMusicApp/Echo-Music/blob/main/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png).

## Friday Music 14.0.4 (214)

Polishes the attribution marks and website buttons on the Developer page.
The Friday Music developer receives the same gold badge in the Home dialog
and Settings. Upstream credit badges remain blue; credits and URLs are unchanged.

## Friday Music 14.0.5 (215)

Android automatically switches Home to Offline Songs and hides the Search tab
when internet connectivity is lost, and restores the online Home and Search
when a validated connection returns. The foreground monitor checks local
interfaces and issues small, unauthenticated HTTPS HEAD requests when needed.
It does not treat a single music-provider failure as a network outage.

Playback shares in-flight stream lookups, avoids competing speculative loads
while the current track is low on buffered audio, and clears stale stream
selections on reconnect. Settings groups, pickers and Equalizer surfaces use
the same Liquid Glass styling; the developer badge now uses a yellow-gold palette.

## Friday Music 14.0.6 (216)

A song-loading-only fix. Independent initial catalog results are published in
completion order, including when the first submitted search is slow. Successful
music requests suppress unnecessary connectivity probes; a single failed probe
does not switch a connected phone offline. A replacement link can load Home
while validation continues. Android playback restores the header transport
used in 14.0.4 while retaining shared stream lookups and the offline fallback.

## Friday Music 14.0.7 (217)

- Show a bounded local snapshot of the current Home category immediately at startup,
  or the existing reviewed Malayalam starter metadata on a fresh install. Replace
  it when a fresh live page arrives. Pull-to-refresh still uses new provider results
  and the existing seen-ID policy; cached metadata does not mark any IDs as new.
- Keep the usual audio resolver and validation. Start the existing alternate
  resolver after 1050 ms if the first is still waiting, or immediately after a
  failure. Only the successful result's headers are registered. This reduces
  fallback waiting; playback buffering is still subject to connection and provider.

## Friday Music 14.0.8 (218)

Compared with Lokify 13.0.1, which did one stream availability check before
starting audio, the newer player waited for every format check. Playback now
accepts the preferred audio quality once its own check succeeds, without
waiting for the other formats. If it fails, the validated alternatives remain
available. The next queued track is warmed sooner only when playback is ready
and at least three seconds of audio are already buffered. No proxy, display
change or change to Home's discovery and no-repeat rules is included.

## Friday Music 14.0.9 (219)

- Keep the genuine OLED-black page background; make the existing glass
  panels, shared page headers and menus more clearly outlined.
- Blur the background behind Material dialogs and modal sheets while keeping
  their content sharp and their original dismissal and confirmation actions.
  High contrast skips the filters and uses an opaque dialog surface.
- Float the transparent glass dock above the page, without a separate black
  band. Keep the system inset, scroll clearance and mini-player position.
- UI only; audio, catalog and data behavior are unchanged.

## Friday Music 14.1.0 (220)

Developer panels now use separate outlined Liquid Glass surfaces. Android
launch shows the existing logo and Friday Music wordmark without inserting an
artificial loading delay. Build the Android native launch resources through
the standard Gradle pipeline; the older recycled AOT shell does not include
the new native resources. An in-place release needs the original signing key.

Search no longer truncates the first result set. It follows provider cursors
as the list scrolls, deduplicates tracks, and can fetch related results using
the same language or genre when a catalog search runs out. It does not fill
the list with unrelated tracks after all relevant pages are exhausted.

Accent colors now have a Default action, a custom color editor, and a locally
saved scrollable palette. Returning to Default preserves the chosen OLED mode
and saved custom swatches.
