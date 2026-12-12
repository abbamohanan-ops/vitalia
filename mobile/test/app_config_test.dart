import 'package:flutter_test/flutter_test.dart';
import 'package:vitalia_mobile/config/app_config.dart';

void main() {
  group('AppConfig', () {
    test('cloud mode is disabled when build-time credentials are absent', () {
      expect(AppConfig.supabaseUrl, isEmpty);
      expect(AppConfig.supabaseAnonKey, isEmpty);
      expect(AppConfig.hasSupabase, isFalse);
    });

    test('does not accept an incomplete Supabase configuration', () {
      expect(AppConfig.hasSupabase, isFalse);
    });
  });
}
