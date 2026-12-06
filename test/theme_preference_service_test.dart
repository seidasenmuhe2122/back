import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:royal_pro_flutter/services/theme_preference_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('defaults to the system theme', () async {
    expect(await ThemePreferenceService.load(), ThemeMode.system);
  });

  for (final mode in ThemeMode.values) {
    test('persists and restores the ${mode.name} theme', () async {
      await ThemePreferenceService.save(mode);
      expect(await ThemePreferenceService.load(), mode);
    });
  }
}
