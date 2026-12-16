# Friday Music 14.1.0 Test

The separate Android package com.lokify.music.preview does not replace or
import data from com.lokify.music.v12. Its launcher label is Friday Music Test.
Build with the original Flutter/Gradle pipeline and compatible SDK and NDK
described in LOKIFY-BUILD.md, your own test signing key, and the Flutter flags
--flavor github --dart-define=FRIDAY_PREVIEW=true. The preview ID is set directly.

The supplied APK uses three new Flutter 3.50.2 AOT snapshots and the unchanged
native engine and DEX from Friday Music v14.0.9. The Android manifest and launch
resources were rebuilt with the preview settings and existing resource IDs.
Production update prompts are disabled. Signing credentials are not included.

14.1.1 (221) keeps the same preview package and signing identity, and its
launcher label is Friday Music. Android now sends audio request headers through
the native media engine. A format whose length lookup stalls no longer blocks
other valid audio formats. No new source is added and provider restrictions
continue to be honored.

## Friday Music 14.1.3 (223)

Based on the 14.1.1 preview source and Android shell. The initial Malayalam
Home preview contains up to 36 reviewed song records, with no included audio
or expiring playback URLs. Existing category snapshots are read locally. At
the same time Friday Music merges eligible results from its scoped Songs
searches and an Echo Music-style public Home browse, showing the first eligible
batch without waiting for the other. The clients share YouTube Music as the
upstream; the public browse can have no eligible results in a market. It is
not a second stream host. Playback access and media resolution are unchanged.

Flutter startup locks the logo and name to the same screen coordinates while
Android insets settle. The palette retains built-in choices and has system
accent off on clean installs. Developer links to the complete version-specific
GPL source ZIP. Upstream credits are unchanged.

Compile with the 14.1.1 version's Flutter version and Gradle build options
above. No signing keys or user data are distributed. A side-by-side
installation can use `FRIDAY_1413_PACKAGE=com.lokify.music.sandbox` and will not import preview
or Lokify app data.

## Friday Music 14.1.4 (224)

Search before typing uses local aural history and likes: preferred language,
genres, artists, and a bounded average of audible completion for recent
tracks. Completion and seen recommendation IDs live in device-only storage;
no local profile is uploaded. Disabling Listening stats disables completion
tracking. The app uses ordinary query parameters to fetch public catalog
matches. It preserves explicitly requested search matches and real provider
pagination, while reducing repeated tracks in supplemental discovery.

Home and Search reject the requested beat/edit keywords in known metadata,
short clips, livestreams and known unofficial rows. Official audio and
lyrical markers receive ranking priority. This is metadata filtering, not
audio classification, so unlabeled instrumentals may still pass.

A second tap within 300 ms on active Home, Search or Settings scrolls the
current root list to the top. At the top it is a no-op. From a nested Settings
page it returns directly to the Settings root. Switching tabs is immediate.

The default Android package targets the 14.1.3 sandbox line; Android requires
the same signer for an in-place upgrade. Independent installs use
`FRIDAY_1414_PACKAGE=com.lokify.music.sidecar` and do not inherit app data.
No signing keys, listening data or user credentials are part of this archive.
