import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loan_plan/src/data/supabase_loan_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test(
    'customers() ignores missing storage object errors instead of crashing',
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
      server.listen((request) async {
        await request.drain<void>();
        if (request.uri.path == '/rest/v1/customers') {
          request.response
            ..headers.set('content-range', '0-0/1')
            ..headers.contentType = ContentType.json
            ..write(
              jsonEncode([
                {
                  'id': 'cust-missing-photo',
                  'full_name': 'Dara Test',
                  'gender': 'male',
                  'date_of_birth': '1992-01-01',
                  'place_of_birth': 'Phnom Penh',
                  'current_address': 'Phnom Penh',
                  'phone': '012345678',
                  'latitude': 11.55,
                  'longitude': 104.92,
                  'officer_id': 'off-1',
                  'face_photo_path': 'missing/photo.jpg',
                },
              ]),
            );
        } else {
          request.response
            ..statusCode = HttpStatus.notFound
            ..headers.contentType = ContentType.json
            ..write(jsonEncode({'error': 'Object not found'}));
        }
        await request.response.close();
      });

      final customers = await SupabaseLoanRepository(
        client: client,
      ).customers();
      expect(customers, hasLength(1));
      expect(customers.single.fullName, 'Dara Test');
      expect(customers.single.photoUrl, isNull);
    },
  );

  test(
    'recorded payment is read by ID, outside the payment list cap',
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
        await request.drain<void>();
        final response = switch (uri.path) {
          '/rest/v1/rpc/record_loan_payment' => {'payment_id': 'payment-test'},
          '/rest/v1/loan_payments'
              when uri.queryParameters['id'] == 'eq.payment-test' =>
            {
              'id': 'payment-test',
              'request_id': 'request-test',
              'loan_id': 'loan-test',
              'receipt_reference': 'RECEIPT-100',
              'amount': 10000,
              'payment_date': '2026-12-01',
              'recorded_by': 'officer-test',
            },
          _ => [],
        };
        request.response
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(response));
        await request.response.close();
      });

      final receipt = await SupabaseLoanRepository(client: client)
          .recordPayment(
            loanId: 'loan-test',
            amount: 10000,
            paymentDate: DateTime(2026, 12, 1),
            requestId: 'request-test',
            reference: 'RECEIPT-100',
          );
      expect(receipt.id, 'payment-test');
      expect(receipt.amount, 10000);
      expect(requests, hasLength(2));
      expect(requests.last.queryParameters['id'], 'eq.payment-test');
    },
  );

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
