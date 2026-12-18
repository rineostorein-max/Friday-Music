<p align="center"><img src="assets/icons/friday_music_brand.png" alt="Friday Music logo" width="108"></p>

<h1 align="center">Friday Music</h1>

<p align="center">An Android music player built with Flutter.</p>

<p align="center"><a href="https://rineostorein-max.github.io/FridayMusicApp/">Official website</a> · <a href="https://github.com/rineostorein-max/Friday-Music/releases/download/v14.2.2/Friday-Music.apk">Download APK</a> · <a href="https://github.com/rineostorein-max/Friday-Music/releases/tag/v14.2.2">v14.2.2</a></p>

## Features

- **Home:** Discover music with category filters, Friday Music Selects, and Quick picks.
- **Search:** Find tracks and browse personalized recommendations.
- **Now Playing:** Control playback, view lyrics, and add tracks to playlists.
- **Library:** Manage playlists, liked songs, and recently played tracks.
- **Offline Songs:** Find and play tracks saved on your device.

## Browse the source

This folder contains the Flutter project. No ZIP is needed to browse the code.

| Area | Files |
| --- | --- |
| Home | [Home screen](lib/screens/home_page.dart) |
| Search UI | [Search screen](lib/screens/search_page.dart) · [Search bar](lib/widgets/custom_search_bar.dart) |
| Search and music data | [Services](lib/services/) · [Result handling](lib/services/music_search_results.dart) · [Search policy](lib/services/music_search_policy.dart) |
| Player and Library UI | [Screens](lib/screens/) · [Widgets](lib/widgets/) |
| Settings | [Settings screen](lib/screens/settings_page.dart) |
| Data, theme, and assets | [Database](lib/database/) · [Models](lib/models/) · [Theme](lib/theme/) · [Assets](assets/) |
| Android build and tests | [Android](android/) · [Tests](test/) |
| Update checker | [Website updates service](lib/services/friday_website_updates.dart) |

## License and attribution

Friday Music is based on [Musify](https://github.com/gokadzev/Musify), which credits [Harsh-23/Musify](https://github.com/Harsh-23/Musify) as its original inspiration. Upstream code: Copyright © 2026 Valeri Gokadze and contributors. See the included [GNU General Public License](LICENSE). The album art visible in the screenshots belongs to its respective rights holders.
