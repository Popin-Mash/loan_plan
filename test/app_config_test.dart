import 'package:flutter_test/flutter_test.dart';
import 'package:loan_plan/src/config/app_config.dart';

void main() {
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
