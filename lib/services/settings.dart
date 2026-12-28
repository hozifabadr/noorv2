import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'ayah_reciters.dart';

/// المظهر، حجم الخط وآخر موضع قراءة.
class Settings {
  static late SharedPreferences _prefs;
  static final lastPage = ValueNotifier<int?>(null);
  static final fontSize = ValueNotifier<double>(26);
  static final themeMode = ValueNotifier<ThemeMode>(ThemeMode.system);
  static final startupDuaSound = ValueNotifier<bool>(true);
  static final nightMushaf = ValueNotifier<bool>(true);
  /// false: صفحات التجويد الملوّنة، true: مصحف المدينة العادي.
  static final madinahMushaf = ValueNotifier<bool>(false);
  static final favoriteAyahReciter = ValueNotifier<AyahReciter>(AyahReciter.all.first);

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    fontSize.value = _prefs.getDouble('fontSize') ?? 26;
    lastPage.value = lastMushafPage;
    themeMode.value = switch (_prefs.getString('themeMode')) {
      'dark' => ThemeMode.dark,
      'light' => ThemeMode.light,
      _ => ThemeMode.system,
    };
    nightMushaf.value = _prefs.getBool('nightMushaf') ?? true;
    // 'digitalMushaf' was the plain choice before the Madinah pages.
    madinahMushaf.value = _prefs.getBool('madinahMushaf') ??
        _prefs.getBool('digitalMushaf') ??
        false;
    startupDuaSound.value = _prefs.getBool('startupDuaSound') ?? true;
    favoriteAyahReciter.value = AyahReciter.byId(_prefs.getString('favoriteAyahReciter'));
  }

  static Future<void> setFavoriteAyahReciter(AyahReciter reciter) async {
    final recognized = AyahReciter.byId(reciter.id);
    if (!await _prefs.setString('favoriteAyahReciter', recognized.id)) {
      throw StateError('Could not save preferred reciter');
    }
    favoriteAyahReciter.value = recognized;
  }

  static Future<void> setStartupDuaSound(bool enabled) async {
    await _prefs.setBool('startupDuaSound', enabled);
    startupDuaSound.value = enabled;
  }

  static Future<void> setThemeMode(ThemeMode mode) async {
    themeMode.value = mode;
    await _prefs.setString('themeMode', mode.name);
  }

  static Future<void> setNightMushaf(bool enabled) async {
    nightMushaf.value = enabled;
    await _prefs.setBool('nightMushaf', enabled);
  }

  static void setFontSize(double v) {
    fontSize.value = v;
    _prefs.setDouble('fontSize', v);
  }

  /// (رقم السورة، رقم الآية) أو null.
  static (int, int)? get lastRead {
    final s = _prefs.getInt('surah');
    final a = _prefs.getInt('ayah');
    return s == null || a == null ? null : (s, a);
  }

  static Future<void> saveLastRead(int surah, int ayah) async {
    await _prefs.setInt('surah', surah);
    await _prefs.setInt('ayah', ayah);
  }

  static int? _validPage(String key) {
    final value = _prefs.getInt(key);
    return value != null && value >= 1 && value <= 604 ? value : null;
  }

  static Future<void> setMadinahMushaf(bool madinah) async {
    madinahMushaf.value = madinah;
    await _prefs.setBool('madinahMushaf', madinah);
  }

  static int? get lastMushafPage => _validPage('mushafPage');
  static int? get mushafBookmark => _validPage('mushafBookmark');

  static Future<void> saveMushafPage(int page) async {
    if (page >= 1 && page <= 604) {
      lastPage.value = page;
      await _prefs.setInt('mushafPage', page);
    }
  }

  static Future<void> saveMushafBookmark(int page) async {
    if (page >= 1 && page <= 604) await _prefs.setInt('mushafBookmark', page);
  }
}
