<p align="center"><img src="app/assets/icons/friday_music_brand.png" alt="Friday Music logo" width="108"></p>

<h1 align="center">Friday Music</h1>

<p align="center">An Android music player built with Flutter.</p>

<p align="center"><a href="https://rineostorein-max.github.io/FridayMusicApp/">Official website</a> · <a href="https://github.com/rineostorein-max/Friday-Music/releases/download/v14.2.2/Friday-Music.apk">Download APK</a> · <a href="https://github.com/rineostorein-max/Friday-Music/releases/tag/v14.2.2">v14.2.2</a></p>

## Features

- **Home:** Discover music with category filters, Friday Music Selects, and Quick picks.
- **Search:** Find tracks and browse personalized recommendations.
- **Now Playing:** Control playback, view lyrics, and add tracks to playlists.
- **Library:** Manage playlists, liked songs, and recently played tracks.
- **Offline Songs:** Find and play tracks saved on your device.

## Screenshots

| Preview | Preview |
| :---: | :---: |
| <a href="docs/screenshots/splash.jpg"><img src="docs/screenshots/splash.jpg" alt="Launch screen" width="170"></a><br>Launch screen | <a href="docs/screenshots/home.jpg"><img src="docs/screenshots/home.jpg" alt="Home and Quick picks" width="170"></a><br>Home and Quick picks |
| <a href="docs/screenshots/search.jpg"><img src="docs/screenshots/search.jpg" alt="Search and recommendations" width="170"></a><br>Search and recommendations | <a href="docs/screenshots/now-playing.jpg"><img src="docs/screenshots/now-playing.jpg" alt="Now Playing" width="170"></a><br>Now Playing |
| <a href="docs/screenshots/library.jpg"><img src="docs/screenshots/library.jpg" alt="Library and playlists" width="170"></a><br>Library and playlists | <a href="docs/screenshots/offline-songs.jpg"><img src="docs/screenshots/offline-songs.jpg" alt="Offline Songs" width="170"></a><br>Offline Songs |

## Browse the source

The Flutter project is in [`app/`](app/). No ZIP is needed to browse the code.

| Area | Files |
| --- | --- |
| Home | [Home screen](app/lib/screens/home_page.dart) |
| Search UI | [Search screen](app/lib/screens/search_page.dart) · [Search bar](app/lib/widgets/custom_search_bar.dart) |
| Search and music data | [Services](app/lib/services/) · [Result handling](app/lib/services/music_search_results.dart) · [Search policy](app/lib/services/music_search_policy.dart) |
| Player and Library UI | [Screens](app/lib/screens/) · [Widgets](app/lib/widgets/) |
| Settings | [Settings screen](app/lib/screens/settings_page.dart) |
| Data, theme, and assets | [Database](app/lib/database/) · [Models](app/lib/models/) · [Theme](app/lib/theme/) · [Assets](app/assets/) |
| Android build and tests | [Android](app/android/) · [Tests](app/test/) |
| Update checker | [Website updates service](app/lib/services/friday_website_updates.dart) |

## License and attribution

Friday Music is based on [Musify](https://github.com/gokadzev/Musify), which credits [Harsh-23/Musify](https://github.com/Harsh-23/Musify) as its original inspiration. Upstream code: Copyright © 2026 Valeri Gokadze and contributors. See the included [GNU General Public License](app/LICENSE). The album art visible in the screenshots belongs to its respective rights holders.

The immersive Home, floating dock, and Now Playing presentation were independently recreated in Flutter with visual inspiration from YumaPlayer by MuwMx. This branch does not import YumaPlayer code, assets, or services.
