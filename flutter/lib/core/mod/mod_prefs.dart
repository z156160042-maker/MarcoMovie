// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows): user preferences for ported features.
// All values are user-entered / user-toggled; nothing is bundled.
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ModPrefs {
  static const _kTmdbToken = 'mod_tmdb_read_token';
  static const _kAllWhiteDanmu = 'mod_danmu_all_white';
  static const _kAutoUpdate = 'mod_auto_update_check';
  static const _kIndependentWindow = 'mod_independent_player_window';
  static const _kMinimizeMain = 'mod_minimize_main_on_play';

  static Future<SharedPreferences> _p() => SharedPreferences.getInstance();

  /// User's own TMDB credential: v3 API Key or v4 Read Access Token
  /// (entered by the user, never bundled; auto-detected by TmdbClient).
  static Future<String> tmdbToken() async =>
      (await _p()).getString(_kTmdbToken)?.trim() ?? '';
  static Future<void> setTmdbToken(String v) async =>
      (await _p()).setString(_kTmdbToken, v.trim());
  static Future<void> clearTmdbToken() async =>
      (await _p()).remove(_kTmdbToken);

  static const _kTmdbEnabled = 'mod_tmdb_enabled';
  static const _kTmdbApiBase = 'mod_tmdb_api_base';
  static const _kTmdbImageBase = 'mod_tmdb_image_base';

  static Future<bool> tmdbEnabled() async =>
      (await _p()).getBool(_kTmdbEnabled) ?? true;
  static Future<void> setTmdbEnabled(bool v) async =>
      (await _p()).setBool(_kTmdbEnabled, v);

  /// Optional reverse-proxy bases, e.g. https://api.tmdb.org/3 and
  /// https://image.tmdb.org/t/p. Empty = direct TMDB hosts.
  static Future<String> tmdbApiBase() async =>
      (await _p()).getString(_kTmdbApiBase)?.trim() ?? '';
  static Future<void> setTmdbApiBase(String v) async =>
      (await _p()).setString(_kTmdbApiBase, v.trim());
  static Future<String> tmdbImageBase() async =>
      (await _p()).getString(_kTmdbImageBase)?.trim() ?? '';
  static Future<void> setTmdbImageBase(String v) async =>
      (await _p()).setString(_kTmdbImageBase, v.trim());

  static Future<bool> allWhiteDanmu() async =>
      (await _p()).getBool(_kAllWhiteDanmu) ?? false;
  static Future<void> setAllWhiteDanmu(bool v) async =>
      (await _p()).setBool(_kAllWhiteDanmu, v);

  /// Auto-update check defaults OFF (mod rule: freeze working versions).
  static Future<bool> autoUpdateCheck() async =>
      (await _p()).getBool(_kAutoUpdate) ?? false;
  static Future<void> setAutoUpdateCheck(bool v) async =>
      (await _p()).setBool(_kAutoUpdate, v);

  /// Independent player window + minimize main window while playing.
  static Future<bool> independentPlayerWindow() async {
    // Widget tests expect the in-window player route; never spawn there.
    if (Platform.environment.containsKey('FLUTTER_TEST')) return false;
    return (await _p()).getBool(_kIndependentWindow) ?? true;
  }
  static Future<void> setIndependentPlayerWindow(bool v) async =>
      (await _p()).setBool(_kIndependentWindow, v);

  static Future<bool> minimizeMainOnPlay() async =>
      (await _p()).getBool(_kMinimizeMain) ?? true;
  static Future<void> setMinimizeMainOnPlay(bool v) async =>
      (await _p()).setBool(_kMinimizeMain, v);

  // ---- Feature toggles (settings ↔ feature, live via notifiers) ----
  static final carouselEnabled = ValueNotifier<bool>(true);
  static final carouselIntervalSec = ValueNotifier<int>(6);
  static final depotSiteButtons = ValueNotifier<bool>(true);
  static final playerSlimLayout = ValueNotifier<bool>(true);
  static final movieNoSkip = ValueNotifier<bool>(true);
  static final skipEnabled = ValueNotifier<bool>(true);
  static final badgeTitle = ValueNotifier<bool>(true);
  /// Badge-title group scale in percent (100/150/200, default 100 = 1x).
  static final badgeTitleScale = ValueNotifier<int>(100);
  static final historyDedupe = ValueNotifier<bool>(true);
  static final playerWindowSize = ValueNotifier<int>(1); // 0=1024x576 1=1280x720 2=1600x900
  static final immersiveHome = ValueNotifier<bool>(true);
  static final immersiveDetail = ValueNotifier<bool>(true);
  static final searchExactMatch = ValueNotifier<bool>(false);
  static bool _loaded = false;

  static Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    final p = await _p();
    carouselEnabled.value = p.getBool('mod_carousel_enabled') ?? true;
    carouselIntervalSec.value = p.getInt('mod_carousel_interval') ?? 6;
    depotSiteButtons.value = p.getBool('mod_depot_site_buttons') ?? true;
    playerSlimLayout.value = p.getBool('mod_player_slim_layout') ?? true;
    movieNoSkip.value = p.getBool('mod_movie_no_skip') ?? true;
    skipEnabled.value = p.getBool('mod_skip_enabled') ?? true;
    badgeTitle.value = p.getBool('mod_badge_title') ?? true;
    // One-time migration: the old 2x default shrinks to 1x (图4 size).
    // A stored 100/150 was a manual choice and is kept; after this,
    // picking 2x in settings sticks.
    if (!(p.getBool('mod_badge_scale_v2') ?? false)) {
      await p.setBool('mod_badge_scale_v2', true);
      final old = p.getInt('mod_badge_title_scale');
      if (old == null || old == 200) {
        await p.setInt('mod_badge_title_scale', 100);
      }
    }
    badgeTitleScale.value = p.getInt('mod_badge_title_scale') ?? 100;
    historyDedupe.value = p.getBool('mod_history_dedupe') ?? true;
    playerWindowSize.value = p.getInt('mod_player_window_size') ?? 1;
    immersiveHome.value = p.getBool('mod_immersive_home') ?? true;
    immersiveDetail.value = p.getBool('mod_immersive_detail') ?? true;
    searchExactMatch.value = p.getBool('mod_search_exact_match') ?? false;
  }

  static Future<void> _setBool(String k, ValueNotifier<bool> n, bool v) async {
    n.value = v;
    await (await _p()).setBool(k, v);
  }

  static Future<void> setCarouselEnabled(bool v) =>
      _setBool('mod_carousel_enabled', carouselEnabled, v);
  static Future<void> setDepotSiteButtons(bool v) =>
      _setBool('mod_depot_site_buttons', depotSiteButtons, v);
  static Future<void> setPlayerSlimLayout(bool v) =>
      _setBool('mod_player_slim_layout', playerSlimLayout, v);
  static Future<void> setMovieNoSkip(bool v) =>
      _setBool('mod_movie_no_skip', movieNoSkip, v);
  static Future<void> setSkipEnabled(bool v) =>
      _setBool('mod_skip_enabled', skipEnabled, v);
  static Future<void> setBadgeTitle(bool v) =>
      _setBool('mod_badge_title', badgeTitle, v);
  static Future<void> setBadgeTitleScale(int v) async {
    badgeTitleScale.value = v;
    await (await _p()).setInt('mod_badge_title_scale', v);
  }
  static Future<void> setHistoryDedupe(bool v) =>
      _setBool('mod_history_dedupe', historyDedupe, v);
  static Future<void> setCarouselIntervalSec(int v) async {
    carouselIntervalSec.value = v;
    await (await _p()).setInt('mod_carousel_interval', v);
  }

  static Future<void> setImmersiveHome(bool v) =>
      _setBool('mod_immersive_home', immersiveHome, v);
  static Future<void> setImmersiveDetail(bool v) =>
      _setBool('mod_immersive_detail', immersiveDetail, v);
  static Future<void> setSearchExactMatch(bool v) =>
      _setBool('mod_search_exact_match', searchExactMatch, v);
  static Future<void> setPlayerWindowSize(int v) async {
    playerWindowSize.value = v;
    await (await _p()).setInt('mod_player_window_size', v);
  }
}
