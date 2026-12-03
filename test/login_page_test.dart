import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:loan_plan/src/features/auth/pages/login_page.dart';
import 'package:loan_plan/src/services/auth_service.dart';
import 'package:loan_plan/src/translations/app_translations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  testWidgets('sign-in validates fields and handles one request at a time', (
    tester,
  ) async {
    Get.testMode = true;
    addTearDown(Get.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 740);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final auth = Get.put<AuthService>(_PendingAuth()) as _PendingAuth;
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: const Locale('en', 'US'),
        home: const LoginPage(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
      ),
    );
    final action = find.byType(FilledButton);
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(auth.calls, 0);
    expect(find.text('Enter your email address.'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'staff@example.com');
    await tester.enterText(fields.last, 'test password');
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.tap(action);
    await tester.pump();
    expect(auth.calls, 1);
    expect(tester.widget<FilledButton>(action).onPressed, isNull);

    auth.result.completeError(
      AuthRetryableFetchException(
        message:
            'ClientException with SocketException: Failed host lookup, '
            'uri=https://dcohohdkwnirkjfpgvfd.supabase.co/auth/v1/token?grant_type=refresh_token',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Check Wi-Fi or mobile data'), findsOneWidget);
    expect(find.textContaining('supabase.co'), findsNothing);
    expect(find.textContaining('uri='), findsNothing);
    expect(tester.widget<FilledButton>(action).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sign-in shows simple invalid email or password message', (
    tester,
  ) async {
    Get.testMode = true;
    addTearDown(Get.reset);
    final auth = Get.put<AuthService>(_FailingAuth()) as _FailingAuth;
    auth.error = const AuthException(
      'Invalid login credentials',
      statusCode: '400',
      code: 'invalid_credentials',
    );
    await tester.pumpWidget(
      GetMaterialApp(
        translations: AppTranslations(),
        locale: const Locale('en', 'US'),
        home: const LoginPage(),
      ),
    );
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.first, 'staff@example.com');
    await tester.enterText(fields.last, 'wrong-password');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('Invalid email or password'), findsOneWidget);
    expect(find.textContaining('statusCode'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _PendingAuth extends AuthService {
  final result = Completer<void>();
  int calls = 0;

  @override
  Future<void> signIn(String email, String password) {
    calls++;
    return result.future;
  }
}

class _FailingAuth extends AuthService {
  Object error = const AuthException('Invalid login credentials');

  @override
  Future<void> signIn(String email, String password) async {
    throw error;
  }
}
