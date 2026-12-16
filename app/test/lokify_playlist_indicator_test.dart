import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musify/localization/app_localizations.dart';
import 'package:musify/services/playlists_manager.dart';
import 'package:musify/widgets/liquid_glass.dart';
import 'package:musify/widgets/now_playing/bottom_actions_row.dart';

void main() {
  testWidgets('playlist pill reacts to adding, removing and switching tracks', (
    tester,
  ) async {
    final dir = await tester.runAsync(() async {
      final directory = Directory.systemTemp.createTempSync('lokify-playlist-');
      Hive.init(directory.path);
      for (final name in ['settings', 'user', 'userNoBackup']) {
        await Hive.openBox<dynamic>(name);
      }
      return directory;
    });
    addTearDown(() async {
      userCustomPlaylists.value = [];
      await Hive.close();
      await dir?.delete(recursive: true);
    });

    final playlist = {
      'ytid': 'fixture',
      'title': 'Favourite tunes',
      'source': 'user-created',
      'list': <Map>[],
    };
    userCustomPlaylists.value = [playlist];
    final track = ValueNotifier('A');
    addTearDown(track.dispose);
    late BuildContext rowContext;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeData.dark(),
        home: Scaffold(
          body: ValueListenableBuilder<String>(
            valueListenable: track,
            builder: (context, id, _) {
              rowContext = context;
              return BottomActionsRow(
                metadata: MediaItem(id: id, title: id, extras: {'ytid': id}),
                iconSize: 20,
                lyricsController: null,
                pills: true,
                onLyrics: () {},
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final label = find.text('Add to playlist');
    LiquidGlass glass() => tester.widget<LiquidGlass>(
      find.ancestor(of: label, matching: find.byType(LiquidGlass)).first,
    );
    expect(glass().selected, false);

    final song = {'ytid': 'A', 'title': 'A'};
    await tester.runAsync(() async {
      addSongInCustomPlaylist(rowContext, 'fixture', song);
      await Hive.box('user').flush();
    });
    await tester.pumpAndSettle();
    expect(glass().selectedTint, const Color(0xffffd54f));
    expect(
      tester
          .widget<TextButton>(
            find.ancestor(of: label, matching: find.byType(TextButton)).first,
          )
          .style
          ?.foregroundColor
          ?.resolve({}),
      const Color(0xffffd54f),
    );

    track.value = 'B';
    await tester.pumpAndSettle();
    expect(glass().selected, false);

    track.value = 'A';
    await tester.pumpAndSettle();
    expect(glass().selected, true);
    await tester.runAsync(() async {
      expect(removeSongFromPlaylist(playlist, song), true);
      await Hive.box('user').flush();
    });
    await tester.pumpAndSettle();
    expect(glass().selected, false);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
