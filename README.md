# Friday Music for Android

[Download the complete Flutter and Android source ZIP](https://github.com/rineostorein-max/Friday-Music/releases/download/v14.1.2-source/Friday-Music-14.1.2-source.zip)

This source snapshot is based on Friday Music 14.1.1. It adds the repository link in Developer and removes custom accent editing while keeping built-in colors. The ZIP contains the UI, service/data adapters, Android project, assets, tests, build instructions and license notices. Extract it to browse, modify or build your own copy. It is not an installable APK.

The source is distributed under GNU GPL terms in the included LICENSE. Special thanks to the original creators of [Musify](https://github.com/gokadzev/Musify) and [Echo Music](https://github.com/EchoMusicApp/Echo-Music).

## Browse the v14.2.2 Android source

The [Flutter project](app/) is the unmodified source from the v14.2.2 release.

| Area | Location |
| --- | --- |
| Home | [Home screen](app/lib/screens/home_page.dart) |
| Search UI | [Search screen](app/lib/screens/search_page.dart), [Search bar](app/lib/widgets/custom_search_bar.dart) |
| Search and music data | [Services](app/lib/services/), [result handling](app/lib/services/music_search_results.dart), [search policy](app/lib/services/music_search_policy.dart) |
| Library, player and Settings UI | [Screens](app/lib/screens/), [Settings](app/lib/screens/settings_page.dart), [widgets](app/lib/widgets/) |
| Data and models | [Database](app/lib/database/), [models](app/lib/models/) |
| Theme and assets | [Theme](app/lib/theme/), [assets](app/assets/) |
| Android build and tests | [Android](app/android/), [tests](app/test/) |
| Update checker | [Website updates service](app/lib/services/friday_website_updates.dart) |
| License and attribution | [License](app/LICENSE), [original project README](app/README.md) |

The [APK release](https://github.com/rineostorein-max/Friday-Music/releases/tag/v14.2.2) and [download website](https://github.com/rineostorein-max/FridayMusicApp) are separate from this source layout.
