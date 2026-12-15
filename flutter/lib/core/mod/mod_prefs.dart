// SPDX-License-Identifier: GPL-3.0-only
// Mod port (Windows): user preferences for ported features.
// All values are user-entered / user-toggled; nothing is bundled.
import 'dart:io' show Platform;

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
}
