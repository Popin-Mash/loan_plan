import 'package:flutter_dotenv/flutter_dotenv.dart';

abstract final class AppConfig {
  static const _buildValues = <String, String>{
    if (bool.hasEnvironment('APP_ENV'))
      'APP_ENV': String.fromEnvironment('APP_ENV'),
    if (bool.hasEnvironment('SUPABASE_URL'))
      'SUPABASE_URL': String.fromEnvironment('SUPABASE_URL'),
    if (bool.hasEnvironment('SUPABASE_PUBLISHABLE_KEY'))
      'SUPABASE_PUBLISHABLE_KEY': String.fromEnvironment(
        'SUPABASE_PUBLISHABLE_KEY',
      ),
    if (bool.hasEnvironment('GOOGLE_MAPS_API_KEY'))
      'GOOGLE_MAPS_API_KEY': String.fromEnvironment('GOOGLE_MAPS_API_KEY'),
  };

  static String get environment =>
      _definedOrEnv('APP_ENV', fallback: 'production');
  static String get supabaseUrl => _definedOrEnv('SUPABASE_URL');
  static String get supabasePublishableKey =>
      _definedOrEnv('SUPABASE_PUBLISHABLE_KEY');
  static String get googleMapsApiKey => _definedOrEnv('GOOGLE_MAPS_API_KEY');

  static String _definedOrEnv(String key, {String fallback = ''}) {
    final defined = _buildValues[key];
    if (defined != null) return defined.trim();
    if (dotenv.isInitialized) {
      final loaded = dotenv.env[key]?.trim();
      if (loaded != null && loaded.isNotEmpty) return loaded;
    }
    return fallback;
  }

  static bool get requiresSupabase => true;

  static bool get hasSupabase =>
      supabasePublishableKey.trim().isNotEmpty &&
      supportsSupabaseUrl(supabaseUrl, environment: environment);

  static bool supportsSupabaseUrl(String url, {required String environment}) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      return false;
    }
    if (uri.scheme == 'https') return true;
    // 10.0.2.2 is the Android emulator's alias for the host loopback.
    const localHosts = {'localhost', '127.0.0.1', '::1', '10.0.2.2'};
    return environment == 'local' &&
        uri.scheme == 'http' &&
        localHosts.contains(uri.host);
  }

  static bool get hasGoogleMaps => googleMapsApiKey.isNotEmpty;
  static bool get isDemo => false;
}
