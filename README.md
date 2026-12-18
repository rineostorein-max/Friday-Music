<p align="center"><img src="app/assets/icons/friday_music_brand.png" alt="Friday Music logo" width="108"></p>

<h1 align="center">Friday Music</h1>

<p align="center">An Android music player built with Flutter.</p>

<p align="center"><a href="https://rineostorein-max.github.io/FridayMusicApp/">Official website</a> · <a href="https://github.com/rineostorein-max/Friday-Music/releases/download/v16.3.7/Friday-Music.apk">Download APK</a> · <a href="https://github.com/rineostorein-max/Friday-Music/releases/tag/v16.3.7">v16.3.7</a></p>

## Features

- **Home:** Discover music with category filters, Friday Music Selects, and Quick picks.
- **Search:** Find tracks and browse personalized recommendations.
- **Now Playing:** Control playback, view lyrics, and add tracks to playlists.
- **Library:** Manage playlists, liked songs, and recently played tracks.
- **Offline Songs:** Find and play tracks saved on your device.

## Gallery

<p align="center">
<a href="https://rineostorein-max.github.io/FridayMusicApp/gallery-home.webp"><img src="https://rineostorein-max.github.io/FridayMusicApp/gallery-home-thumb.webp" alt="Home and Quick picks" width="155"></a>
<a href="https://rineostorein-max.github.io/FridayMusicApp/gallery-player.webp"><img src="https://rineostorein-max.github.io/FridayMusicApp/gallery-player-thumb.webp" alt="Now playing" width="155"></a>
<a href="https://rineostorein-max.github.io/FridayMusicApp/gallery-search.webp"><img src="https://rineostorein-max.github.io/FridayMusicApp/gallery-search-thumb.webp" alt="Search" width="155"></a>
<a href="https://rineostorein-max.github.io/FridayMusicApp/gallery-settings.webp"><img src="https://rineostorein-max.github.io/FridayMusicApp/gallery-settings-thumb.webp" alt="Settings" width="155"></a>
</p>

## Browse the source

The Flutter project is in [`app/`](app/). No ZIP is needed to browse the code. The [v16.3.7 source tag](https://github.com/rineostorein-max/Friday-Music/tree/v16.3.7) is the exact source snapshot for the published APK.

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
