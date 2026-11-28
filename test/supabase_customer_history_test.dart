import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loan_plan/src/data/supabase_loan_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test(
    'customer history queries every loan and restores capped installments',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final client = SupabaseClient(
        'http://127.0.0.1:${server.port}',
        'test-key',
      );
      addTearDown(() async {
        await client.dispose();
        await server.close(force: true);
      });
      final requests = <Uri>[];
      server.listen((request) async {
        final uri = request.uri;
        requests.add(uri);
        final offset = int.parse(uri.queryParameters['offset'] ?? '0');
        // Simulate an API limit of one row per response, below the requested range.
        final rows = uri.path.endsWith('/loans')
            ? [
                _loanRow('newer', 2, const [_first]),
                _loanRow('older', 1, [_paid]),
              ]
            : [_first, _second];
        request.response
          ..headers.contentType = ContentType.json
          ..headers.set('content-range', '$offset-$offset/${rows.length}')
          ..write(jsonEncode(offset < rows.length ? [rows[offset]] : []));
        await request.response.close();
      });

      final repository = SupabaseLoanRepository(client: client);
      final history = await repository.loansForCustomer('selected-customer');
      expect(history.map((loan) => loan.id), ['newer', 'older']);
      expect(history.first.installments.map((item) => item.number), [1, 2]);
      expect(history.last.isSettled, isTrue);
      expect(history.first.isSettled, isFalse);
      final loanRequests = requests.where((uri) => uri.path.endsWith('/loans'));
      expect(loanRequests.length, 2);
      expect(
        loanRequests.map((uri) => uri.queryParameters['customer_id']),
        everyElement('eq.selected-customer'),
      );
      expect(
        loanRequests.map((uri) => uri.queryParameters['order']),
        everyElement(contains('disbursed_at.desc')),
      );
      expect(loanRequests.map((uri) => uri.queryParameters['offset']), [
        '0',
        '1',
      ]);
      final installments = requests.where(
        (uri) => uri.path.endsWith('/loan_installments'),
      );
      expect(installments.length, 2);
      expect(
        installments.map((uri) => uri.queryParameters['loan_id']),
        everyElement('eq.newer'),
      );
    },
  );
}

Map<String, dynamic> _loanRow(
  String id,
  int term,
  List<Map<String, dynamic>> installments,
) => {
  'id': id,
  'reference': 'LN-$id',
  'application_id': 'application-$id',
  'customer_id': 'selected-customer',
  'product_name': 'Product',
  'repayment_frequency': 'monthly',
  'currency': 'USD',
  'principal': 1000,
  'term': term,
  'periodic_rate_percent': 1.75,
  'disbursed_at': '2026-01-01T00:00:00Z',
  'disbursed_by': 'manager',
  'loan_installments': installments,
};

const _first = {
  'id': 'installment-first',
  'installment_number': 1,
  'due_date': '2026-02-01',
  'principal_due': 500,
  'interest_due': 17.5,
  'principal_paid': 0,
  'interest_paid': 0,
  'scheduled_remaining_principal': 500,
};

final _second = {
  ..._first,
  'id': 'installment-second',
  'installment_number': 2,
  'scheduled_remaining_principal': 0,
};

final _paid = {
  ..._first,
  'id': 'older-paid-installment',
  'principal_due': 1000,
  'principal_paid': 1000,
  'interest_paid': 17.5,
  'fully_paid_at': '2026-02-01T00:00:00Z',
  'scheduled_remaining_principal': 0,
};
