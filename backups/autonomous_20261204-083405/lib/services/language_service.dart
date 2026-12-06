import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LanguageService {
  static const String _localeKey = 'app_locale';

  static const List<Locale> supportedLocales = [Locale('en'), Locale('am')];

  static Future<Locale> loadSavedLocale() async {
    final preferences = await SharedPreferences.getInstance();
    final languageCode = preferences.getString(_localeKey);
    return supportedLocales.firstWhere(
      (locale) => locale.languageCode == languageCode,
      orElse: () => supportedLocales.first,
    );
  }

  static Future<void> saveLocale(Locale locale) async {
    if (!supportedLocales.contains(locale)) {
      throw ArgumentError.value(locale, 'locale', 'Unsupported locale.');
    }

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_localeKey, locale.languageCode);
  }

  static String localeLabel(Locale locale) {
    switch (locale.languageCode) {
      case 'am':
        return 'አማርኛ';
      case 'en':
      default:
        return 'English';
    }
  }
}
