import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:loan_plan/src/config/app_config.dart';

void main() {
  test('reads .env defaults and gives Dart defines precedence', () {
    addTearDown(dotenv.clean);
    dotenv.loadFromString(
      envString: '''
APP_ENV=development
SUPABASE_URL=https://dotenv-project.supabase.co
SUPABASE_PUBLISHABLE_KEY=sb_publishable_test
GOOGLE_MAPS_API_KEY=dotenv-map-key
''',
    );

    expect(
      AppConfig.environment,
      const String.fromEnvironment('APP_ENV', defaultValue: 'development'),
    );
    expect(
      AppConfig.supabaseUrl,
      const String.fromEnvironment(
        'SUPABASE_URL',
        defaultValue: 'https://dotenv-project.supabase.co',
      ),
    );
    expect(
      AppConfig.supabasePublishableKey,
      const String.fromEnvironment(
        'SUPABASE_PUBLISHABLE_KEY',
        defaultValue: 'sb_publishable_test',
      ),
    );
    expect(
      AppConfig.googleMapsApiKey,
      const String.fromEnvironment(
        'GOOGLE_MAPS_API_KEY',
        defaultValue: 'dotenv-map-key',
      ),
    );
    expect(AppConfig.hasSupabase, isTrue);
  });

  test('only explicit local mode permits loopback HTTP', () {
    for (final host in ['localhost', '127.0.0.1', '[::1]', '10.0.2.2']) {
      expect(
        AppConfig.supportsSupabaseUrl(
          'http://$host:54321',
          environment: 'local',
        ),
        isTrue,
      );
      expect(
        AppConfig.supportsSupabaseUrl(
          'http://$host:54321',
          environment: 'production',
        ),
        isFalse,
      );
    }
    expect(
      AppConfig.supportsSupabaseUrl(
        'http://192.0.2.1:54321',
        environment: 'local',
      ),
      isFalse,
    );
    expect(
      AppConfig.supportsSupabaseUrl(
        'https://project.supabase.co',
        environment: 'production',
      ),
      isTrue,
    );
    expect(
      AppConfig.supportsSupabaseUrl('https://', environment: 'development'),
      isFalse,
    );
  });
}
