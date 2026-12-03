import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:loan_plan/src/controllers/home_controller.dart';
import 'package:loan_plan/src/data/demo_loan_repository.dart';
import 'package:loan_plan/src/data/loan_repository.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:loan_plan/src/services/auth_service.dart';
import 'package:loan_plan/src/services/error_messages.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  tearDown(Get.reset);

  test(
    'SQLSTATE permissions and constraints are distinguished from outages',
    () {
      Get.locale = const Locale('en', 'US');
      const permission = PostgrestException(
        code: '42501',
        message: 'permission denied for table loan_application_forms',
      );
      const constraint = PostgrestException(
        code: '23514',
        message: 'new row violates a check constraint',
      );
      expect(isServerUnavailableError(permission), isFalse);
      expect(
        friendlyErrorMessage(permission),
        contains('do not have permission'),
      );
      expect(isServerUnavailableError(constraint), isFalse);
      expect(
        friendlyErrorMessage(constraint, fallbackEn: 'Check your application.'),
        'Check your application.',
      );
      for (final code in ['42883', 'PGRST202']) {
        final missingFunction = PostgrestException(
          code: code,
          message: 'function revise_loan_application does not exist',
        );
        expect(isServerUnavailableError(missingFunction), isFalse);
        expect(
          friendlyErrorMessage(missingFunction),
          contains('missing a feature'),
        );
        expect(
          friendlyErrorMessage(missingFunction),
          isNot(contains('revise_loan_application')),
        );
      }
      for (final code in ['503', 'PGRST003', '08006']) {
        final outage = PostgrestException(code: code, message: 'Unavailable');
        expect(isServerUnavailableError(outage), isTrue);
        expect(friendlyErrorMessage(outage), serverUnavailableErrorMessage());
      }
    },
  );

  test(
    'network and Supabase disconnect errors produce simple messages without URIs',
    () {
      Get.locale = const Locale('en', 'US');
      final supabaseRefreshError = AuthRetryableFetchException(
        message:
            'ClientException with SocketException: Failed host lookup: '
            "'dcohohdkwnirkjfpgvfd.supabase.co' (OS Error: No address associated "
            'with hostname, errno = 7), '
            'uri=https://dcohohdkwnirkjfpgvfd.supabase.co/auth/v1/token?grant_type=refresh_token',
      );
      final rawSocketError = Exception(
        'ClientException with SocketException: Connection refused, '
        'uri=https://dcohohdkwnirkjfpgvfd.supabase.co/rest/v1/customers',
      );
      final timeoutError = TimeoutException('timed out');

      for (final err in [supabaseRefreshError, rawSocketError, timeoutError]) {
        expect(isNetworkError(err), isTrue);
        final msg = friendlyErrorMessage(err);
        final authMsg = friendlyAuthErrorMessage(err);
        for (final text in [msg, authMsg]) {
          expect(text, contains('No internet connection'));
          expect(text, contains('Check Wi-Fi or mobile data'));
          expect(text.toLowerCase(), isNot(contains('uri=')));
          expect(text.toLowerCase(), isNot(contains('http')));
          expect(text.toLowerCase(), isNot(contains('supabase')));
          expect(text.toLowerCase(), isNot(contains('socketexception')));
          expect(text.toLowerCase(), isNot(contains('statuscode')));
        }
      }

      Get.locale = const Locale('km', 'KH');
      final kmMsg = friendlyErrorMessage(supabaseRefreshError);
      expect(kmMsg, contains('គ្មានការតភ្ជាប់អ៊ីនធឺណិត'));
      expect(kmMsg.toLowerCase(), isNot(contains('uri=')));
      expect(kmMsg.toLowerCase(), isNot(contains('supabase')));
    },
  );

  test(
    'invalid email or password produces simple localized messages without technical jargon',
    () {
      final invalidCases = [
        const AuthException(
          'Invalid login credentials',
          statusCode: '400',
          code: 'invalid_credentials',
        ),
        const AuthException(
          'Invalid login credentials',
          statusCode: '400',
          code: 'invalid_grant',
        ),
        const AuthException('Invalid login credentials'),
      ];

      Get.locale = const Locale('en', 'US');
      for (final err in invalidCases) {
        final msg = friendlyAuthErrorMessage(err);
        expect(msg, contains('Invalid email or password'));
        expect(msg.toLowerCase(), isNot(contains('uri=')));
        expect(msg.toLowerCase(), isNot(contains('statuscode')));
      }

      Get.locale = const Locale('km', 'KH');
      final kmMsg = friendlyAuthErrorMessage(invalidCases.first);
      expect(kmMsg, contains('អ៊ីមែល ឬពាក្យសម្ងាត់មិនត្រឹមត្រូវ'));
    },
  );

  test(
    'HomeController.load maps Supabase network failure to a clean offline message',
    () async {
      Get.testMode = true;
      Get.locale = const Locale('en', 'US');
      Get.put(AuthService());
      Get.put<LoanRepository>(_DisconnectedRepository());
      final home = Get.put(HomeController());

      await home.load();
      expect(home.error.value, isNotNull);
      expect(home.error.value, contains('No internet connection'));
      expect(home.error.value!.toLowerCase(), isNot(contains('supabase.co')));
      expect(home.error.value!.toLowerCase(), isNot(contains('uri=')));
    },
  );
}

class _DisconnectedRepository extends DemoLoanRepository {
  @override
  Future<List<CustomerEntity>> customers() async {
    throw AuthRetryableFetchException(
      message:
          'ClientException with SocketException: Failed host lookup, '
          'uri=https://dcohohdkwnirkjfpgvfd.supabase.co/auth/v1/token?grant_type=refresh_token',
    );
  }
}
