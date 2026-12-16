import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_el.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_et.dart';
import 'app_localizations_fr.dart';
import 'app_localizations_he.dart';
import 'app_localizations_hi.dart';
import 'app_localizations_hu.dart';
import 'app_localizations_id.dart';
import 'app_localizations_it.dart';
import 'app_localizations_ja.dart';
import 'app_localizations_ko.dart';
import 'app_localizations_pl.dart';
import 'app_localizations_pt.dart';
import 'app_localizations_ru.dart';
import 'app_localizations_sv.dart';
import 'app_localizations_ta.dart';
import 'app_localizations_tr.dart';
import 'app_localizations_uk.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'localization/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('el'),
    Locale('en'),
    Locale('es'),
    Locale('et'),
    Locale('fr'),
    Locale('he'),
    Locale('hi'),
    Locale('hu'),
    Locale('id'),
    Locale('it'),
    Locale('ja'),
    Locale('ko'),
    Locale('pl'),
    Locale('pt'),
    Locale('ru'),
    Locale('sv'),
    Locale('ta'),
    Locale('tr'),
    Locale('uk'),
    Locale('zh'),
  ];

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @accentChangeMsg.
  ///
  /// In en, this message translates to:
  /// **'Accent color updated successfully'**
  String get accentChangeMsg;

  /// No description provided for @accentColor.
  ///
  /// In en, this message translates to:
  /// **'Accent color'**
  String get accentColor;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @addPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Add playlist'**
  String get addPlaylist;

  /// No description provided for @addToLikedPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Add to liked playlists'**
  String get addToLikedPlaylists;

  /// No description provided for @addToLikedSongs.
  ///
  /// In en, this message translates to:
  /// **'Add to liked songs'**
  String get addToLikedSongs;

  /// No description provided for @addToPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Add to playlist'**
  String get addToPlaylist;

  /// No description provided for @addToQueue.
  ///
  /// In en, this message translates to:
  /// **'Add to queue'**
  String get addToQueue;

  /// No description provided for @addedPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Added playlists'**
  String get addedPlaylists;

  /// No description provided for @addedSuccess.
  ///
  /// In en, this message translates to:
  /// **'Added successfully'**
  String get addedSuccess;

  /// No description provided for @addedToLikedSongs.
  ///
  /// In en, this message translates to:
  /// **'Added to liked songs'**
  String get addedToLikedSongs;

  /// No description provided for @album.
  ///
  /// In en, this message translates to:
  /// **'Album'**
  String get album;

  /// No description provided for @albums.
  ///
  /// In en, this message translates to:
  /// **'Albums'**
  String get albums;

  /// No description provided for @allSongs.
  ///
  /// In en, this message translates to:
  /// **'All songs'**
  String get allSongs;

  /// No description provided for @alreadyDownloading.
  ///
  /// In en, this message translates to:
  /// **'Already downloading'**
  String get alreadyDownloading;

  /// No description provided for @annualRecap.
  ///
  /// In en, this message translates to:
  /// **'Annual recap'**
  String get annualRecap;

  /// No description provided for @appUpdateIsAvailable.
  ///
  /// In en, this message translates to:
  /// **'An update is available'**
  String get appUpdateIsAvailable;

  /// No description provided for @artist.
  ///
  /// In en, this message translates to:
  /// **'Artist'**
  String get artist;

  /// No description provided for @artistNotFound.
  ///
  /// In en, this message translates to:
  /// **'Artist not found. Check logs or try again.'**
  String get artistNotFound;

  /// No description provided for @artists.
  ///
  /// In en, this message translates to:
  /// **'Artists'**
  String get artists;

  /// No description provided for @audioQuality.
  ///
  /// In en, this message translates to:
  /// **'Audio quality'**
  String get audioQuality;

  /// No description provided for @audioQualityBadge.
  ///
  /// In en, this message translates to:
  /// **'Show audio quality badge'**
  String get audioQualityBadge;

  /// No description provided for @audioQualityBadgeDescription.
  ///
  /// In en, this message translates to:
  /// **'Display a small bitrate/codec badge on the now playing artwork.'**
  String get audioQualityBadgeDescription;

  /// No description provided for @audioQualityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get audioQualityHigh;

  /// No description provided for @audioQualityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get audioQualityLow;

  /// No description provided for @audioQualityMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get audioQualityMedium;

  /// No description provided for @audioQualityMsg.
  ///
  /// In en, this message translates to:
  /// **'Audio quality updated'**
  String get audioQualityMsg;

  /// No description provided for @automaticSongPicker.
  ///
  /// In en, this message translates to:
  /// **'Automatic song picker'**
  String get automaticSongPicker;

  /// No description provided for @automaticSongPickerDescription.
  ///
  /// In en, this message translates to:
  /// **'Automatically play a random song after the current track ends.'**
  String get automaticSongPickerDescription;

  /// No description provided for @automaticUpdateChecks.
  ///
  /// In en, this message translates to:
  /// **'Automatic update checks'**
  String get automaticUpdateChecks;

  /// No description provided for @automaticUpdateChecksDescription.
  ///
  /// In en, this message translates to:
  /// **'Automatically check for app updates on startup.'**
  String get automaticUpdateChecksDescription;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @backToFavorites.
  ///
  /// In en, this message translates to:
  /// **'Back to favorites'**
  String get backToFavorites;

  /// No description provided for @backedupSuccess.
  ///
  /// In en, this message translates to:
  /// **'Data successfully backed up'**
  String get backedupSuccess;

  /// No description provided for @backupError.
  ///
  /// In en, this message translates to:
  /// **'Error occurred while backing up data'**
  String get backupError;

  /// No description provided for @backupUserData.
  ///
  /// In en, this message translates to:
  /// **'Backup user data'**
  String get backupUserData;

  /// No description provided for @becomeSponsor.
  ///
  /// In en, this message translates to:
  /// **'Become a sponsor'**
  String get becomeSponsor;

  /// No description provided for @cacheMsg.
  ///
  /// In en, this message translates to:
  /// **'Cache cleared'**
  String get cacheMsg;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @cancellingDownload.
  ///
  /// In en, this message translates to:
  /// **'Cancelling download...'**
  String get cancellingDownload;

  /// No description provided for @checkForUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for Updates?'**
  String get checkForUpdates;

  /// No description provided for @chooseBackupDir.
  ///
  /// In en, this message translates to:
  /// **'Choose backup folder'**
  String get chooseBackupDir;

  /// No description provided for @chooseBackupFiles.
  ///
  /// In en, this message translates to:
  /// **'Select files for backup'**
  String get chooseBackupFiles;

  /// No description provided for @chooseCsvFile.
  ///
  /// In en, this message translates to:
  /// **'Choose CSV file'**
  String get chooseCsvFile;

  /// No description provided for @clear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clear;

  /// No description provided for @clearCache.
  ///
  /// In en, this message translates to:
  /// **'Clear cache'**
  String get clearCache;

  /// No description provided for @clearListeningStats.
  ///
  /// In en, this message translates to:
  /// **'Clear listening stats'**
  String get clearListeningStats;

  /// No description provided for @clearListeningStatsQuestion.
  ///
  /// In en, this message translates to:
  /// **'This will delete Time Machine listening stats stored on this device. Continue?'**
  String get clearListeningStatsQuestion;

  /// No description provided for @clearQueue.
  ///
  /// In en, this message translates to:
  /// **'Clear queue'**
  String get clearQueue;

  /// No description provided for @clearQueueQuestion.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to clear the queue?'**
  String get clearQueueQuestion;

  /// No description provided for @clearRecentlyPlayed.
  ///
  /// In en, this message translates to:
  /// **'Clear recently played'**
  String get clearRecentlyPlayed;

  /// No description provided for @clearRecentlyPlayedQuestion.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to clear recently played history?'**
  String get clearRecentlyPlayedQuestion;

  /// No description provided for @clearSearchHistory.
  ///
  /// In en, this message translates to:
  /// **'Clear search history'**
  String get clearSearchHistory;

  /// No description provided for @clearSearchHistoryQuestion.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to clear search history?'**
  String get clearSearchHistoryQuestion;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @confirmation.
  ///
  /// In en, this message translates to:
  /// **'Confirmation'**
  String get confirmation;

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get copy;

  /// No description provided for @copyLogs.
  ///
  /// In en, this message translates to:
  /// **'Copy logs'**
  String get copyLogs;

  /// No description provided for @copyLogsNoLogs.
  ///
  /// In en, this message translates to:
  /// **'No logs to copy'**
  String get copyLogsNoLogs;

  /// No description provided for @copyLogsSuccess.
  ///
  /// In en, this message translates to:
  /// **'Logs copied successfully'**
  String get copyLogsSuccess;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @createFolder.
  ///
  /// In en, this message translates to:
  /// **'Create folder'**
  String get createFolder;

  /// No description provided for @custom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get custom;

  /// No description provided for @customPlaylistImgUrl.
  ///
  /// In en, this message translates to:
  /// **'Custom playlist image URL'**
  String get customPlaylistImgUrl;

  /// No description provided for @customPlaylistName.
  ///
  /// In en, this message translates to:
  /// **'Custom playlist name'**
  String get customPlaylistName;

  /// No description provided for @customPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Custom playlists'**
  String get customPlaylists;

  /// No description provided for @dateAdded.
  ///
  /// In en, this message translates to:
  /// **'Date Added'**
  String get dateAdded;

  /// No description provided for @default_.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get default_;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @deleteDownloads.
  ///
  /// In en, this message translates to:
  /// **'Delete downloads'**
  String get deleteDownloads;

  /// No description provided for @deleteDownloadsQuestion.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete all downloads?'**
  String get deleteDownloadsQuestion;

  /// No description provided for @deleteFolder.
  ///
  /// In en, this message translates to:
  /// **'Delete folder'**
  String get deleteFolder;

  /// No description provided for @deleteFolderQuestion.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to delete this folder? Playlists inside will be moved to the main library.'**
  String get deleteFolderQuestion;

  /// No description provided for @deletePlaylist.
  ///
  /// In en, this message translates to:
  /// **'Delete playlist'**
  String get deletePlaylist;

  /// No description provided for @download.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get download;

  /// No description provided for @downloadAppUpdate.
  ///
  /// In en, this message translates to:
  /// **'Download app update'**
  String get downloadAppUpdate;

  /// No description provided for @downloadCancelled.
  ///
  /// In en, this message translates to:
  /// **'Download cancelled'**
  String get downloadCancelled;

  /// No description provided for @downloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Download failed'**
  String get downloadFailed;

  /// No description provided for @downloadPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Download playlist'**
  String get downloadPlaylist;

  /// No description provided for @downloadsDeleted.
  ///
  /// In en, this message translates to:
  /// **'Downloads deleted successfully'**
  String get downloadsDeleted;

  /// No description provided for @dynamicColor.
  ///
  /// In en, this message translates to:
  /// **'Dynamic accent color (Android 12+)'**
  String get dynamicColor;

  /// No description provided for @dynamicColorDescription.
  ///
  /// In en, this message translates to:
  /// **'Use the accent colors from your Android system theme.'**
  String get dynamicColorDescription;

  /// No description provided for @editFolder.
  ///
  /// In en, this message translates to:
  /// **'Edit folder'**
  String get editFolder;

  /// No description provided for @editPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Edit playlist'**
  String get editPlaylist;

  /// No description provided for @emptyFolderMsg.
  ///
  /// In en, this message translates to:
  /// **'This folder is empty. Add playlists to organize your music.'**
  String get emptyFolderMsg;

  /// No description provided for @enableUpdateChecksDescription.
  ///
  /// In en, this message translates to:
  /// **'Would you like Friday Music to check for updates automatically from GitHub releases? You can always check for updates manually from the settings'**
  String get enableUpdateChecksDescription;

  /// No description provided for @endOfSong.
  ///
  /// In en, this message translates to:
  /// **'End of song'**
  String get endOfSong;

  /// No description provided for @enterFolderName.
  ///
  /// In en, this message translates to:
  /// **'Please enter a folder name'**
  String get enterFolderName;

  /// No description provided for @enterPlaylistName.
  ///
  /// In en, this message translates to:
  /// **'Please enter a playlist name'**
  String get enterPlaylistName;

  /// No description provided for @equalizer.
  ///
  /// In en, this message translates to:
  /// **'Equalizer'**
  String get equalizer;

  /// No description provided for @equalizerAndroidOnly.
  ///
  /// In en, this message translates to:
  /// **'Equalizer is available on Android only.'**
  String get equalizerAndroidOnly;

  /// No description provided for @equalizerBands.
  ///
  /// In en, this message translates to:
  /// **'Bands'**
  String get equalizerBands;

  /// No description provided for @equalizerDisabledHint.
  ///
  /// In en, this message translates to:
  /// **'Band gain adjustments are bypassed.'**
  String get equalizerDisabledHint;

  /// No description provided for @equalizerEnable.
  ///
  /// In en, this message translates to:
  /// **'Enable equalizer'**
  String get equalizerEnable;

  /// No description provided for @equalizerEnabledHint.
  ///
  /// In en, this message translates to:
  /// **'Band gain adjustments are active.'**
  String get equalizerEnabledHint;

  /// No description provided for @equalizerInitFailed.
  ///
  /// In en, this message translates to:
  /// **'Equalizer could not be initialized right now. Try playing a song and reopen this page.'**
  String get equalizerInitFailed;

  /// No description provided for @equalizerPresetBalanced.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get equalizerPresetBalanced;

  /// No description provided for @equalizerPresetBassBoost.
  ///
  /// In en, this message translates to:
  /// **'Bass Boost'**
  String get equalizerPresetBassBoost;

  /// No description provided for @equalizerPresetElectronic.
  ///
  /// In en, this message translates to:
  /// **'Electronic'**
  String get equalizerPresetElectronic;

  /// No description provided for @equalizerPresetPop.
  ///
  /// In en, this message translates to:
  /// **'Pop'**
  String get equalizerPresetPop;

  /// No description provided for @equalizerPresetRock.
  ///
  /// In en, this message translates to:
  /// **'Rock'**
  String get equalizerPresetRock;

  /// No description provided for @equalizerPresetTrebleBoost.
  ///
  /// In en, this message translates to:
  /// **'Treble Boost'**
  String get equalizerPresetTrebleBoost;

  /// No description provided for @equalizerPresetVocal.
  ///
  /// In en, this message translates to:
  /// **'Vocal'**
  String get equalizerPresetVocal;

  /// No description provided for @equalizerPresets.
  ///
  /// In en, this message translates to:
  /// **'Presets'**
  String get equalizerPresets;

  /// No description provided for @equalizerResetBands.
  ///
  /// In en, this message translates to:
  /// **'Reset bands'**
  String get equalizerResetBands;

  /// No description provided for @error.
  ///
  /// In en, this message translates to:
  /// **'An error occurred. Check logs or try again.'**
  String get error;

  /// No description provided for @externalRecommendations.
  ///
  /// In en, this message translates to:
  /// **'External recommendations'**
  String get externalRecommendations;

  /// No description provided for @externalRecommendationsDescription.
  ///
  /// In en, this message translates to:
  /// **'Use the external algorithm for recommendations instead of Friday Music’s own.'**
  String get externalRecommendationsDescription;

  /// No description provided for @failedPlayingRadio.
  ///
  /// In en, this message translates to:
  /// **'Failed to play radio station'**
  String get failedPlayingRadio;

  /// No description provided for @failedToLoadPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Failed to load playlist'**
  String get failedToLoadPlaylist;

  /// No description provided for @fieldsNotEmpty.
  ///
  /// In en, this message translates to:
  /// **'All fields must be filled'**
  String get fieldsNotEmpty;

  /// No description provided for @folderAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'A folder with this name already exists'**
  String get folderAlreadyExists;

  /// No description provided for @folderDeleted.
  ///
  /// In en, this message translates to:
  /// **'Folder deleted successfully'**
  String get folderDeleted;

  /// No description provided for @folderName.
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get folderName;

  /// No description provided for @folderUpdated.
  ///
  /// In en, this message translates to:
  /// **'Folder updated successfully'**
  String get folderUpdated;

  /// No description provided for @goToArtist.
  ///
  /// In en, this message translates to:
  /// **'Go to artist'**
  String get goToArtist;

  /// No description provided for @home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get home;

  /// No description provided for @hours.
  ///
  /// In en, this message translates to:
  /// **'Hours'**
  String get hours;

  /// No description provided for @imagePicked.
  ///
  /// In en, this message translates to:
  /// **'Image selected'**
  String get imagePicked;

  /// No description provided for @importPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Import playlist'**
  String get importPlaylist;

  /// No description provided for @importSpotifyPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Import playlist from Spotify'**
  String get importSpotifyPlaylist;

  /// No description provided for @importSpotifyPlaylistInstructions.
  ///
  /// In en, this message translates to:
  /// **'Export your Spotify playlist as CSV at chosic.com/spotify-playlist-exporter/, then choose the file or paste its contents below. Friday Music will search YouTube for each song.'**
  String get importSpotifyPlaylistInstructions;

  /// No description provided for @importSpotifyPlaylistTitle.
  ///
  /// In en, this message translates to:
  /// **'Import Spotify playlist'**
  String get importSpotifyPlaylistTitle;

  /// No description provided for @invalidYouTubePlaylist.
  ///
  /// In en, this message translates to:
  /// **'Invalid YouTube playlist'**
  String get invalidYouTubePlaylist;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageDe.
  ///
  /// In en, this message translates to:
  /// **'German'**
  String get languageDe;

  /// No description provided for @languageEl.
  ///
  /// In en, this message translates to:
  /// **'Greek'**
  String get languageEl;

  /// No description provided for @languageEn.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEn;

  /// No description provided for @languageEs.
  ///
  /// In en, this message translates to:
  /// **'Spanish'**
  String get languageEs;

  /// No description provided for @languageEt.
  ///
  /// In en, this message translates to:
  /// **'Estonian'**
  String get languageEt;

  /// No description provided for @languageFr.
  ///
  /// In en, this message translates to:
  /// **'French'**
  String get languageFr;

  /// No description provided for @languageHe.
  ///
  /// In en, this message translates to:
  /// **'Hebrew'**
  String get languageHe;

  /// No description provided for @languageHi.
  ///
  /// In en, this message translates to:
  /// **'Hindi'**
  String get languageHi;

  /// No description provided for @languageHu.
  ///
  /// In en, this message translates to:
  /// **'Hungarian'**
  String get languageHu;

  /// No description provided for @languageId.
  ///
  /// In en, this message translates to:
  /// **'Indonesian'**
  String get languageId;

  /// No description provided for @languageIt.
  ///
  /// In en, this message translates to:
  /// **'Italian'**
  String get languageIt;

  /// No description provided for @languageJa.
  ///
  /// In en, this message translates to:
  /// **'Japanese'**
  String get languageJa;

  /// No description provided for @languageKo.
  ///
  /// In en, this message translates to:
  /// **'Korean'**
  String get languageKo;

  /// No description provided for @languageMsg.
  ///
  /// In en, this message translates to:
  /// **'Language updated successfully'**
  String get languageMsg;

  /// No description provided for @languagePl.
  ///
  /// In en, this message translates to:
  /// **'Polish'**
  String get languagePl;

  /// No description provided for @languagePt.
  ///
  /// In en, this message translates to:
  /// **'Portuguese'**
  String get languagePt;

  /// No description provided for @languageRu.
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get languageRu;

  /// No description provided for @languageSv.
  ///
  /// In en, this message translates to:
  /// **'Swedish'**
  String get languageSv;

  /// No description provided for @languageTa.
  ///
  /// In en, this message translates to:
  /// **'Tamil'**
  String get languageTa;

  /// No description provided for @languageTr.
  ///
  /// In en, this message translates to:
  /// **'Turkish'**
  String get languageTr;

  /// No description provided for @languageUk.
  ///
  /// In en, this message translates to:
  /// **'Ukrainian'**
  String get languageUk;

  /// No description provided for @languageZh.
  ///
  /// In en, this message translates to:
  /// **'Chinese (Simplified)'**
  String get languageZh;

  /// No description provided for @languageZhHant.
  ///
  /// In en, this message translates to:
  /// **'Chinese (Traditional)'**
  String get languageZhHant;

  /// No description provided for @library.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get library;

  /// No description provided for @licenses.
  ///
  /// In en, this message translates to:
  /// **'Licenses'**
  String get licenses;

  /// No description provided for @likedPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Liked playlists'**
  String get likedPlaylists;

  /// No description provided for @likedSongs.
  ///
  /// In en, this message translates to:
  /// **'Liked songs'**
  String get likedSongs;

  /// No description provided for @linkCopied.
  ///
  /// In en, this message translates to:
  /// **'Playlist link copied to clipboard'**
  String get linkCopied;

  /// No description provided for @listeningStats.
  ///
  /// In en, this message translates to:
  /// **'Listening stats'**
  String get listeningStats;

  /// No description provided for @listeningStatsCleared.
  ///
  /// In en, this message translates to:
  /// **'Listening stats cleared'**
  String get listeningStatsCleared;

  /// No description provided for @listeningStatsDescription.
  ///
  /// In en, this message translates to:
  /// **'Track local listening stats for monthly and yearly recaps.'**
  String get listeningStatsDescription;

  /// No description provided for @loading.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loading;

  /// No description provided for @lyrics.
  ///
  /// In en, this message translates to:
  /// **'Lyrics'**
  String get lyrics;

  /// No description provided for @lyricsNotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Lyrics not available'**
  String get lyricsNotAvailable;

  /// No description provided for @makeOffline.
  ///
  /// In en, this message translates to:
  /// **'Make available offline'**
  String get makeOffline;

  /// No description provided for @minutes.
  ///
  /// In en, this message translates to:
  /// **'Minutes'**
  String get minutes;

  /// No description provided for @minutesListened.
  ///
  /// In en, this message translates to:
  /// **'minutes listened'**
  String get minutesListened;

  /// No description provided for @monthlyListeners.
  ///
  /// In en, this message translates to:
  /// **'monthly listeners'**
  String get monthlyListeners;

  /// No description provided for @moreOptions.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get moreOptions;

  /// No description provided for @mostPlayed.
  ///
  /// In en, this message translates to:
  /// **'Most played'**
  String get mostPlayed;

  /// No description provided for @moveToFolder.
  ///
  /// In en, this message translates to:
  /// **'Move to folder'**
  String get moveToFolder;

  /// No description provided for @name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// No description provided for @newAnnouncement.
  ///
  /// In en, this message translates to:
  /// **'New announcement posted'**
  String get newAnnouncement;

  /// No description provided for @newFolder.
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get newFolder;

  /// No description provided for @no.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get no;

  /// No description provided for @noCustomPlaylists.
  ///
  /// In en, this message translates to:
  /// **'No custom playlists created yet'**
  String get noCustomPlaylists;

  /// No description provided for @noFolders.
  ///
  /// In en, this message translates to:
  /// **'No folders created yet'**
  String get noFolders;

  /// No description provided for @noListeningStats.
  ///
  /// In en, this message translates to:
  /// **'No listening stats yet'**
  String get noListeningStats;

  /// No description provided for @noOfflineLibraryContent.
  ///
  /// In en, this message translates to:
  /// **'No offline content. Enable online mode or download playlists/songs to use the library.'**
  String get noOfflineLibraryContent;

  /// No description provided for @noPlaylistsAdded.
  ///
  /// In en, this message translates to:
  /// **'No playlists added yet'**
  String get noPlaylistsAdded;

  /// No description provided for @noRadioStations.
  ///
  /// In en, this message translates to:
  /// **'No radio stations available'**
  String get noRadioStations;

  /// No description provided for @noSongsInPlaylist.
  ///
  /// In en, this message translates to:
  /// **'No songs in playlist'**
  String get noSongsInPlaylist;

  /// No description provided for @noSongsInQueue.
  ///
  /// In en, this message translates to:
  /// **'No songs in queue'**
  String get noSongsInQueue;

  /// No description provided for @notYTlist.
  ///
  /// In en, this message translates to:
  /// **'Invalid YouTube playlist ID'**
  String get notYTlist;

  /// No description provided for @offlineMode.
  ///
  /// In en, this message translates to:
  /// **'Offline mode'**
  String get offlineMode;

  /// No description provided for @offlineModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Disable online features and use Friday Music completely offline.'**
  String get offlineModeDescription;

  /// No description provided for @offlinePlaylists.
  ///
  /// In en, this message translates to:
  /// **'Offline playlists'**
  String get offlinePlaylists;

  /// No description provided for @offlineSongs.
  ///
  /// In en, this message translates to:
  /// **'Offline songs'**
  String get offlineSongs;

  /// No description provided for @openChosicExporter.
  ///
  /// In en, this message translates to:
  /// **'Open Chosic Spotify exporter'**
  String get openChosicExporter;

  /// No description provided for @others.
  ///
  /// In en, this message translates to:
  /// **'Others'**
  String get others;

  /// No description provided for @pasteCsv.
  ///
  /// In en, this message translates to:
  /// **'Paste CSV'**
  String get pasteCsv;

  /// No description provided for @pause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @pickImageFromDevice.
  ///
  /// In en, this message translates to:
  /// **'Pick image from device'**
  String get pickImageFromDevice;

  /// No description provided for @pinToLibrary.
  ///
  /// In en, this message translates to:
  /// **'Pin to library'**
  String get pinToLibrary;

  /// No description provided for @pinnedPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get pinnedPlaylists;

  /// No description provided for @pinnedPlaylistsLimit.
  ///
  /// In en, this message translates to:
  /// **'You can pin up to 5 playlists or albums'**
  String get pinnedPlaylistsLimit;

  /// No description provided for @play.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get play;

  /// No description provided for @playNext.
  ///
  /// In en, this message translates to:
  /// **'Play next'**
  String get playNext;

  /// No description provided for @playlist.
  ///
  /// In en, this message translates to:
  /// **'Playlist'**
  String get playlist;

  /// No description provided for @playlistAlreadyDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Playlist already downloaded'**
  String get playlistAlreadyDownloaded;

  /// No description provided for @playlistAlreadyExists.
  ///
  /// In en, this message translates to:
  /// **'Playlist already exists'**
  String get playlistAlreadyExists;

  /// No description provided for @playlistDownloaded.
  ///
  /// In en, this message translates to:
  /// **'Playlist downloaded'**
  String get playlistDownloaded;

  /// No description provided for @playlistEmpty.
  ///
  /// In en, this message translates to:
  /// **'Playlist is empty'**
  String get playlistEmpty;

  /// No description provided for @playlistFolders.
  ///
  /// In en, this message translates to:
  /// **'Playlist folders'**
  String get playlistFolders;

  /// No description provided for @playlistName.
  ///
  /// In en, this message translates to:
  /// **'Playlist name'**
  String get playlistName;

  /// No description provided for @playlistRemovedFromOffline.
  ///
  /// In en, this message translates to:
  /// **'Playlist removed from offline storage'**
  String get playlistRemovedFromOffline;

  /// No description provided for @playlistUpdated.
  ///
  /// In en, this message translates to:
  /// **'Playlist updated successfully'**
  String get playlistUpdated;

  /// No description provided for @playlists.
  ///
  /// In en, this message translates to:
  /// **'Playlists'**
  String get playlists;

  /// No description provided for @preferences.
  ///
  /// In en, this message translates to:
  /// **'Preferences'**
  String get preferences;

  /// No description provided for @provideIdOrNameError.
  ///
  /// In en, this message translates to:
  /// **'Please provide a YouTube ID or custom playlist name'**
  String get provideIdOrNameError;

  /// No description provided for @pureBlackTheme.
  ///
  /// In en, this message translates to:
  /// **'Pure black theme'**
  String get pureBlackTheme;

  /// No description provided for @pureBlackThemeDescription.
  ///
  /// In en, this message translates to:
  /// **'Use a true black background in dark mode for OLED displays.'**
  String get pureBlackThemeDescription;

  /// No description provided for @queue.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get queue;

  /// No description provided for @radioStations.
  ///
  /// In en, this message translates to:
  /// **'Radio Stations'**
  String get radioStations;

  /// No description provided for @recentlyPlayed.
  ///
  /// In en, this message translates to:
  /// **'Recently played'**
  String get recentlyPlayed;

  /// No description provided for @recentlyPlayedMsg.
  ///
  /// In en, this message translates to:
  /// **'Recently played history cleared'**
  String get recentlyPlayedMsg;

  /// No description provided for @recommendedForYou.
  ///
  /// In en, this message translates to:
  /// **'Recommended for you'**
  String get recommendedForYou;

  /// No description provided for @recommendedSongs.
  ///
  /// In en, this message translates to:
  /// **'Recommended songs'**
  String get recommendedSongs;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @removeFromFolder.
  ///
  /// In en, this message translates to:
  /// **'Remove from folder'**
  String get removeFromFolder;

  /// No description provided for @removeFromLikedPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Remove from liked playlists'**
  String get removeFromLikedPlaylists;

  /// No description provided for @removeFromLikedSongs.
  ///
  /// In en, this message translates to:
  /// **'Remove from liked songs'**
  String get removeFromLikedSongs;

  /// No description provided for @removeFromPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Remove from playlist'**
  String get removeFromPlaylist;

  /// No description provided for @removeFromRecentlyPlayed.
  ///
  /// In en, this message translates to:
  /// **'Remove from recently played'**
  String get removeFromRecentlyPlayed;

  /// No description provided for @removeOffline.
  ///
  /// In en, this message translates to:
  /// **'Remove from offline'**
  String get removeOffline;

  /// No description provided for @removeOfflinePlaylist.
  ///
  /// In en, this message translates to:
  /// **'Remove Offline Playlist'**
  String get removeOfflinePlaylist;

  /// No description provided for @removeOfflinePlaylistConfirm.
  ///
  /// In en, this message translates to:
  /// **'This will remove the playlist from offline storage. Songs that are used in other playlists will still be available.'**
  String get removeOfflinePlaylistConfirm;

  /// No description provided for @removePlaylistQuestion.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove this playlist?'**
  String get removePlaylistQuestion;

  /// No description provided for @removeSearchQueryQuestion.
  ///
  /// In en, this message translates to:
  /// **'Are you sure you want to remove this search query?'**
  String get removeSearchQueryQuestion;

  /// No description provided for @removedFromLikedSongs.
  ///
  /// In en, this message translates to:
  /// **'Removed from liked songs'**
  String get removedFromLikedSongs;

  /// No description provided for @renameSong.
  ///
  /// In en, this message translates to:
  /// **'Rename song'**
  String get renameSong;

  /// No description provided for @repeat.
  ///
  /// In en, this message translates to:
  /// **'Repeat'**
  String get repeat;

  /// No description provided for @replay.
  ///
  /// In en, this message translates to:
  /// **'Replay'**
  String get replay;

  /// No description provided for @restoreError.
  ///
  /// In en, this message translates to:
  /// **'Error restoring data'**
  String get restoreError;

  /// No description provided for @restoreUserData.
  ///
  /// In en, this message translates to:
  /// **'Restore user data'**
  String get restoreUserData;

  /// No description provided for @restoredSuccess.
  ///
  /// In en, this message translates to:
  /// **'Data restored successfully'**
  String get restoredSuccess;

  /// No description provided for @search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get search;

  /// No description provided for @searchHistoryMsg.
  ///
  /// In en, this message translates to:
  /// **'Search history cleared'**
  String get searchHistoryMsg;

  /// No description provided for @selectDuration.
  ///
  /// In en, this message translates to:
  /// **'Select duration'**
  String get selectDuration;

  /// No description provided for @setTimer.
  ///
  /// In en, this message translates to:
  /// **'Set timer'**
  String get setTimer;

  /// No description provided for @settingChangedMsg.
  ///
  /// In en, this message translates to:
  /// **'Settings updated successfully'**
  String get settingChangedMsg;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @share.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get share;

  /// No description provided for @shareRecap.
  ///
  /// In en, this message translates to:
  /// **'Share recap'**
  String get shareRecap;

  /// No description provided for @shareTimeMachineText.
  ///
  /// In en, this message translates to:
  /// **'My Friday Music recap'**
  String get shareTimeMachineText;

  /// No description provided for @shuffle.
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get shuffle;

  /// No description provided for @single.
  ///
  /// In en, this message translates to:
  /// **'Single'**
  String get single;

  /// No description provided for @singlesAndEps.
  ///
  /// In en, this message translates to:
  /// **'Singles & EPs'**
  String get singlesAndEps;

  /// No description provided for @skipToNext.
  ///
  /// In en, this message translates to:
  /// **'Skip to next'**
  String get skipToNext;

  /// No description provided for @skipToPrevious.
  ///
  /// In en, this message translates to:
  /// **'Skip to previous'**
  String get skipToPrevious;

  /// No description provided for @sleepTimer.
  ///
  /// In en, this message translates to:
  /// **'Sleep timer'**
  String get sleepTimer;

  /// No description provided for @sleepTimerCancelled.
  ///
  /// In en, this message translates to:
  /// **'Sleep timer cancelled'**
  String get sleepTimerCancelled;

  /// No description provided for @sleepTimerSet.
  ///
  /// In en, this message translates to:
  /// **'Sleep timer set'**
  String get sleepTimerSet;

  /// No description provided for @songAdded.
  ///
  /// In en, this message translates to:
  /// **'Song added'**
  String get songAdded;

  /// No description provided for @songAddedToOffline.
  ///
  /// In en, this message translates to:
  /// **'Song is now available offline'**
  String get songAddedToOffline;

  /// No description provided for @songAlreadyInPlaylist.
  ///
  /// In en, this message translates to:
  /// **'Song is already in the playlist'**
  String get songAlreadyInPlaylist;

  /// No description provided for @songInfoCopied.
  ///
  /// In en, this message translates to:
  /// **'Song info copied to clipboard'**
  String get songInfoCopied;

  /// No description provided for @songRemoved.
  ///
  /// In en, this message translates to:
  /// **'Song removed'**
  String get songRemoved;

  /// No description provided for @songRemovedFromOffline.
  ///
  /// In en, this message translates to:
  /// **'Song is no longer available offline'**
  String get songRemovedFromOffline;

  /// No description provided for @songs.
  ///
  /// In en, this message translates to:
  /// **'Songs'**
  String get songs;

  /// No description provided for @sponsorBlockDescription.
  ///
  /// In en, this message translates to:
  /// **'Skip sponsored segments in supported tracks.'**
  String get sponsorBlockDescription;

  /// No description provided for @sponsorProject.
  ///
  /// In en, this message translates to:
  /// **'Sponsor the project'**
  String get sponsorProject;

  /// No description provided for @spotifyCsvHint.
  ///
  /// In en, this message translates to:
  /// **'Paste CSV content here'**
  String get spotifyCsvHint;

  /// No description provided for @spotifyPlaylistAlreadyImporting.
  ///
  /// In en, this message translates to:
  /// **'An import is already in progress'**
  String get spotifyPlaylistAlreadyImporting;

  /// No description provided for @spotifyPlaylistEmpty.
  ///
  /// In en, this message translates to:
  /// **'Choose a CSV file or paste CSV content first'**
  String get spotifyPlaylistEmpty;

  /// No description provided for @spotifyPlaylistImportFailed.
  ///
  /// In en, this message translates to:
  /// **'Playlist import failed'**
  String get spotifyPlaylistImportFailed;

  /// No description provided for @spotifyPlaylistImportResult.
  ///
  /// In en, this message translates to:
  /// **'{found} of {total} songs imported'**
  String spotifyPlaylistImportResult(Object found, Object total);

  /// No description provided for @spotifyPlaylistImporting.
  ///
  /// In en, this message translates to:
  /// **'Importing playlist...'**
  String get spotifyPlaylistImporting;

  /// No description provided for @spotifyPlaylistInvalid.
  ///
  /// In en, this message translates to:
  /// **'The CSV does not contain Song and Artist columns'**
  String get spotifyPlaylistInvalid;

  /// No description provided for @spotifyPlaylistMissingSongs.
  ///
  /// In en, this message translates to:
  /// **'Songs not found'**
  String get spotifyPlaylistMissingSongs;

  /// No description provided for @spotifyPlaylistNameHint.
  ///
  /// In en, this message translates to:
  /// **'Imported Spotify playlist'**
  String get spotifyPlaylistNameHint;

  /// No description provided for @spotifyPlaylistProgress.
  ///
  /// In en, this message translates to:
  /// **'Searching {done} of {total}'**
  String spotifyPlaylistProgress(Object done, Object total);

  /// No description provided for @suggestedArtists.
  ///
  /// In en, this message translates to:
  /// **'Suggested artists'**
  String get suggestedArtists;

  /// No description provided for @suggestedPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Suggested playlists'**
  String get suggestedPlaylists;

  /// No description provided for @syncAllNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncAllNow;

  /// No description provided for @syncAllNowDescription.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{With the paired device that is online} other{With the {count} paired devices online}}'**
  String syncAllNowDescription(int count);

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get syncNow;

  /// No description provided for @syncOnline.
  ///
  /// In en, this message translates to:
  /// **'{address} · Online'**
  String syncOnline(String address);

  /// No description provided for @syncSyncedAll.
  ///
  /// In en, this message translates to:
  /// **'Synced with your devices'**
  String get syncSyncedAll;

  /// No description provided for @syncThisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get syncThisDevice;

  /// No description provided for @syncTitle.
  ///
  /// In en, this message translates to:
  /// **'Local sync'**
  String get syncTitle;

  /// No description provided for @syncData.
  ///
  /// In en, this message translates to:
  /// **'Choose what to sync'**
  String get syncData;

  /// No description provided for @syncSelections.
  ///
  /// In en, this message translates to:
  /// **'Only categories selected on both devices are exchanged. Settings and downloaded files stay on each device.'**
  String get syncSelections;

  /// No description provided for @syncFavourites.
  ///
  /// In en, this message translates to:
  /// **'Liked songs'**
  String get syncFavourites;

  /// No description provided for @syncPlaylists.
  ///
  /// In en, this message translates to:
  /// **'Playlists, folders and pins'**
  String get syncPlaylists;

  /// No description provided for @syncRecent.
  ///
  /// In en, this message translates to:
  /// **'Recently played'**
  String get syncRecent;

  /// No description provided for @syncRecap.
  ///
  /// In en, this message translates to:
  /// **'Listening recap'**
  String get syncRecap;

  /// No description provided for @syncSearches.
  ///
  /// In en, this message translates to:
  /// **'Search history'**
  String get syncSearches;

  /// No description provided for @syncRadio.
  ///
  /// In en, this message translates to:
  /// **'Liked radio stations'**
  String get syncRadio;

  /// No description provided for @syncPairTitle.
  ///
  /// In en, this message translates to:
  /// **'Pair with this device?'**
  String get syncPairTitle;

  /// No description provided for @syncPinInstructions.
  ///
  /// In en, this message translates to:
  /// **'Enter the six-digit PIN shown on the other device.'**
  String get syncPinInstructions;

  /// No description provided for @syncPairDescription.
  ///
  /// In en, this message translates to:
  /// **'{device} wants to pair. Type this PIN there; cancel if you did not start it.'**
  String syncPairDescription(String device);

  /// No description provided for @syncUnchanged.
  ///
  /// In en, this message translates to:
  /// **'No selected data changed.'**
  String get syncUnchanged;

  /// No description provided for @syncOverNetwork.
  ///
  /// In en, this message translates to:
  /// **'Sync over local network'**
  String get syncOverNetwork;

  /// No description provided for @syncOffDescription.
  ///
  /// In en, this message translates to:
  /// **'Sync your library and listening recap between your devices over Wi-Fi. No account or cloud server.'**
  String get syncOffDescription;

  /// No description provided for @syncDevices.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get syncDevices;

  /// No description provided for @syncFindDevices.
  ///
  /// In en, this message translates to:
  /// **'Find devices on this network and pair them.'**
  String get syncFindDevices;

  /// No description provided for @syncLastSynced.
  ///
  /// In en, this message translates to:
  /// **'Last sync: {time}'**
  String syncLastSynced(String time);

  /// No description provided for @syncAutomatic.
  ///
  /// In en, this message translates to:
  /// **'Automatic sync'**
  String get syncAutomatic;

  /// No description provided for @syncAutomaticDescription.
  ///
  /// In en, this message translates to:
  /// **'With paired devices that are online: at startup, shortly after a change and every 30 minutes.'**
  String get syncAutomaticDescription;

  /// No description provided for @syncCouldNotStart.
  ///
  /// In en, this message translates to:
  /// **'Could not start local sync'**
  String get syncCouldNotStart;

  /// No description provided for @syncIsOff.
  ///
  /// In en, this message translates to:
  /// **'Turn on local sync to make this device visible to your other Friday Music devices on the same network.'**
  String get syncIsOff;

  /// No description provided for @syncVisible.
  ///
  /// In en, this message translates to:
  /// **'This device is visible to other Friday Music devices on the same network.'**
  String get syncVisible;

  /// No description provided for @syncNotVisible.
  ///
  /// In en, this message translates to:
  /// **'Not visible right now. Local sync could not start.'**
  String get syncNotVisible;

  /// No description provided for @syncScanAgain.
  ///
  /// In en, this message translates to:
  /// **'Scan again'**
  String get syncScanAgain;

  /// No description provided for @syncScanning.
  ///
  /// In en, this message translates to:
  /// **'Looking for devices on your network...'**
  String get syncScanning;

  /// No description provided for @syncConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get syncConnecting;

  /// No description provided for @syncPreparing.
  ///
  /// In en, this message translates to:
  /// **'Preparing your library...'**
  String get syncPreparing;

  /// No description provided for @syncSending.
  ///
  /// In en, this message translates to:
  /// **'Sending it to the other device...'**
  String get syncSending;

  /// No description provided for @syncMerging.
  ///
  /// In en, this message translates to:
  /// **'Merging what came back...'**
  String get syncMerging;

  /// No description provided for @syncSyncingWith.
  ///
  /// In en, this message translates to:
  /// **'Syncing with {device}'**
  String syncSyncingWith(String device);

  /// No description provided for @syncSyncedWith.
  ///
  /// In en, this message translates to:
  /// **'Synced with {device}'**
  String syncSyncedWith(String device);

  /// No description provided for @syncPairWith.
  ///
  /// In en, this message translates to:
  /// **'Pair with {device}'**
  String syncPairWith(String device);

  /// No description provided for @syncPairedWith.
  ///
  /// In en, this message translates to:
  /// **'Paired with {device}'**
  String syncPairedWith(String device);

  /// No description provided for @syncPair.
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get syncPair;

  /// No description provided for @syncDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get syncDone;

  /// No description provided for @syncOfflineDevice.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get syncOfflineDevice;

  /// No description provided for @syncNoDevices.
  ///
  /// In en, this message translates to:
  /// **'No other Friday Music device found. Turn on local sync on the other device and make sure both are on the same Wi-Fi.'**
  String get syncNoDevices;

  /// No description provided for @syncForget.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get syncForget;

  /// No description provided for @syncForgetConfirm.
  ///
  /// In en, this message translates to:
  /// **'Forget {device}? You will need to pair again with a PIN before syncing with it.'**
  String syncForgetConfirm(String device);

  /// No description provided for @syncForgetAll.
  ///
  /// In en, this message translates to:
  /// **'Forget all devices'**
  String get syncForgetAll;

  /// No description provided for @syncForgetAllConfirm.
  ///
  /// In en, this message translates to:
  /// **'Forget every paired device? Each one will ask for a PIN again.'**
  String get syncForgetAllConfirm;

  /// No description provided for @syncErrorNotRunning.
  ///
  /// In en, this message translates to:
  /// **'Turn on local sync on this device first.'**
  String get syncErrorNotRunning;

  /// No description provided for @syncErrorIncorrectPin.
  ///
  /// In en, this message translates to:
  /// **'Incorrect PIN. Check the code shown on {device}.'**
  String syncErrorIncorrectPin(String device);

  /// No description provided for @syncErrorRejected.
  ///
  /// In en, this message translates to:
  /// **'{device} rejected the pairing.'**
  String syncErrorRejected(String device);

  /// No description provided for @syncErrorBusy.
  ///
  /// In en, this message translates to:
  /// **'{device} is busy with another pairing attempt. Wait a few seconds and try again.'**
  String syncErrorBusy(String device);

  /// No description provided for @syncErrorUntrusted.
  ///
  /// In en, this message translates to:
  /// **'{device} no longer trusts this device. Forget it in the device list, then pair again.'**
  String syncErrorUntrusted(String device);

  /// No description provided for @syncErrorUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update Friday Music on both devices to use local sync.'**
  String get syncErrorUpdate;

  /// No description provided for @syncErrorNoCategories.
  ///
  /// In en, this message translates to:
  /// **'Select at least one category that is enabled on both devices.'**
  String get syncErrorNoCategories;

  /// No description provided for @syncErrorTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The selected data is too large. Choose fewer categories.'**
  String get syncErrorTooLarge;

  /// No description provided for @syncErrorUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Could not reach {device}. Your data is safe; make sure both devices are on the same network.'**
  String syncErrorUnreachable(String device);

  /// No description provided for @syncErrorFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync with {device} failed. Try again.'**
  String syncErrorFailed(String device);

  /// No description provided for @syncedLyrics.
  ///
  /// In en, this message translates to:
  /// **'Synced lyrics'**
  String get syncedLyrics;

  /// No description provided for @syncedLyricsDescription.
  ///
  /// In en, this message translates to:
  /// **'Highlight the current line and scroll along with the song when timed lyrics are available.'**
  String get syncedLyricsDescription;

  /// No description provided for @tapToView.
  ///
  /// In en, this message translates to:
  /// **'Tap to view'**
  String get tapToView;

  /// No description provided for @themeMode.
  ///
  /// In en, this message translates to:
  /// **'Theme mode'**
  String get themeMode;

  /// No description provided for @themeModeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeModeDark;

  /// No description provided for @themeModeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeModeLight;

  /// No description provided for @themeModeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeModeSystem;

  /// No description provided for @timeMachine.
  ///
  /// In en, this message translates to:
  /// **'Time Machine'**
  String get timeMachine;

  /// No description provided for @tools.
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get tools;

  /// No description provided for @topSongs.
  ///
  /// In en, this message translates to:
  /// **'Top songs'**
  String get topSongs;

  /// No description provided for @translate.
  ///
  /// In en, this message translates to:
  /// **'Translate'**
  String get translate;

  /// No description provided for @translateDescription.
  ///
  /// In en, this message translates to:
  /// **'Help translate Friday Music into your language on Crowdin.'**
  String get translateDescription;

  /// No description provided for @understand.
  ///
  /// In en, this message translates to:
  /// **'I understand'**
  String get understand;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @unpinFromLibrary.
  ///
  /// In en, this message translates to:
  /// **'Unpin from library'**
  String get unpinFromLibrary;

  /// No description provided for @update.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get update;

  /// No description provided for @useProxy.
  ///
  /// In en, this message translates to:
  /// **'Use proxy'**
  String get useProxy;

  /// No description provided for @useProxyDescription.
  ///
  /// In en, this message translates to:
  /// **'Use the proxy only when streaming fails, unnecessary use may break playback.'**
  String get useProxyDescription;

  /// No description provided for @userPlaylists.
  ///
  /// In en, this message translates to:
  /// **'User playlists'**
  String get userPlaylists;

  /// No description provided for @wrappedIntro.
  ///
  /// In en, this message translates to:
  /// **'Let\'s look back at your year on Friday Music'**
  String get wrappedIntro;

  /// No description provided for @wrappedListenedFor.
  ///
  /// In en, this message translates to:
  /// **'You listened for'**
  String get wrappedListenedFor;

  /// No description provided for @wrappedNoPlays.
  ///
  /// In en, this message translates to:
  /// **'Your Wrapped will show up here once you have listened to some music this year'**
  String get wrappedNoPlays;

  /// No description provided for @wrappedOpen.
  ///
  /// In en, this message translates to:
  /// **'Your {year} Wrapped'**
  String wrappedOpen(String year);

  /// No description provided for @wrappedPlays.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 play} other{{count} plays}}'**
  String wrappedPlays(int count);

  /// No description provided for @wrappedRepeatSong.
  ///
  /// In en, this message translates to:
  /// **'Your repeat anthem'**
  String get wrappedRepeatSong;

  /// No description provided for @wrappedRepeatSongMonths.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Your top song was number one once} other{Your top song was number one in {count} months}}'**
  String wrappedRepeatSongMonths(int count);

  /// No description provided for @wrappedRepeatSongNoMonths.
  ///
  /// In en, this message translates to:
  /// **'A year-long favorite, even without taking the monthly top spot.'**
  String get wrappedRepeatSongNoMonths;

  /// No description provided for @wrappedRepeatLevelTakeover.
  ///
  /// In en, this message translates to:
  /// **'Repeat takeover'**
  String get wrappedRepeatLevelTakeover;

  /// No description provided for @wrappedRepeatLevelClearFavorite.
  ///
  /// In en, this message translates to:
  /// **'Clear favorite'**
  String get wrappedRepeatLevelClearFavorite;

  /// No description provided for @wrappedRepeatLevelNeckAndNeck.
  ///
  /// In en, this message translates to:
  /// **'Neck-and-neck'**
  String get wrappedRepeatLevelNeckAndNeck;

  /// No description provided for @wrappedRepeatLevelSoloFavorite.
  ///
  /// In en, this message translates to:
  /// **'Solo favorite'**
  String get wrappedRepeatLevelSoloFavorite;

  /// No description provided for @wrappedRepeatPlayComparison.
  ///
  /// In en, this message translates to:
  /// **'{top} plays · #2 had {runnerUp}'**
  String wrappedRepeatPlayComparison(String top, String runnerUp);

  /// No description provided for @wrappedRepeatDataNote.
  ///
  /// In en, this message translates to:
  /// **'Compared with tracks retained in your recap.'**
  String get wrappedRepeatDataNote;

  /// No description provided for @wrappedSongOfTheMonth.
  ///
  /// In en, this message translates to:
  /// **'Song of the month'**
  String get wrappedSongOfTheMonth;

  /// No description provided for @wrappedTopArtist.
  ///
  /// In en, this message translates to:
  /// **'Your top artist'**
  String get wrappedTopArtist;

  /// No description provided for @wrappedTopArtists.
  ///
  /// In en, this message translates to:
  /// **'Top artists'**
  String get wrappedTopArtists;

  /// No description provided for @wrappedTopMonth.
  ///
  /// In en, this message translates to:
  /// **'Your biggest month: {month}'**
  String wrappedTopMonth(String month);

  /// No description provided for @wrappedTopSongs.
  ///
  /// In en, this message translates to:
  /// **'Your top songs'**
  String get wrappedTopSongs;

  /// No description provided for @localFiles.
  ///
  /// In en, this message translates to:
  /// **'Local files'**
  String get localFiles;

  /// No description provided for @addLocalFiles.
  ///
  /// In en, this message translates to:
  /// **'Add files'**
  String get addLocalFiles;

  /// No description provided for @localFilesToggle.
  ///
  /// In en, this message translates to:
  /// **'Show local files'**
  String get localFilesToggle;

  /// No description provided for @localFilesToggleDescription.
  ///
  /// In en, this message translates to:
  /// **'Play audio files stored on this device from the library without copying them. They are never downloaded, liked, synced or counted in your recap.'**
  String get localFilesToggleDescription;

  /// No description provided for @localFilesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No local files yet. Add audio files from this device to play them here.'**
  String get localFilesEmpty;

  /// No description provided for @localFileUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Local file unavailable. It may have been moved, renamed, or deleted.'**
  String get localFileUnavailable;

  /// No description provided for @localFilesImportResult.
  ///
  /// In en, this message translates to:
  /// **'{added} added, {failed} could not be added.'**
  String localFilesImportResult(int added, int failed);

  /// No description provided for @removeLocalFile.
  ///
  /// In en, this message translates to:
  /// **'Remove from this list'**
  String get removeLocalFile;

  /// No description provided for @removeLocalFileQuestion.
  ///
  /// In en, this message translates to:
  /// **'Remove this file from the app? The original file on your device is not deleted.'**
  String get removeLocalFileQuestion;

  /// No description provided for @yes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get yes;

  /// No description provided for @youtubePlaylistLinkOrId.
  ///
  /// In en, this message translates to:
  /// **'YouTube playlist link or ID'**
  String get youtubePlaylistLinkOrId;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>[
    'de',
    'el',
    'en',
    'es',
    'et',
    'fr',
    'he',
    'hi',
    'hu',
    'id',
    'it',
    'ja',
    'ko',
    'pl',
    'pt',
    'ru',
    'sv',
    'ta',
    'tr',
    'uk',
    'zh',
  ].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return AppLocalizationsDe();
    case 'el':
      return AppLocalizationsEl();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'et':
      return AppLocalizationsEt();
    case 'fr':
      return AppLocalizationsFr();
    case 'he':
      return AppLocalizationsHe();
    case 'hi':
      return AppLocalizationsHi();
    case 'hu':
      return AppLocalizationsHu();
    case 'id':
      return AppLocalizationsId();
    case 'it':
      return AppLocalizationsIt();
    case 'ja':
      return AppLocalizationsJa();
    case 'ko':
      return AppLocalizationsKo();
    case 'pl':
      return AppLocalizationsPl();
    case 'pt':
      return AppLocalizationsPt();
    case 'ru':
      return AppLocalizationsRu();
    case 'sv':
      return AppLocalizationsSv();
    case 'ta':
      return AppLocalizationsTa();
    case 'tr':
      return AppLocalizationsTr();
    case 'uk':
      return AppLocalizationsUk();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
