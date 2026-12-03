import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:loan_plan/src/data/demo_staff_repository.dart';
import 'package:loan_plan/src/data/staff_repository.dart';
import 'package:loan_plan/src/data/supabase_staff_repository.dart';
import 'package:loan_plan/src/models/entities.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test(
    'audit query reads all pages with numeric IDs and staff details',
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
        requests.add(request.uri);
        final offset = int.parse(request.uri.queryParameters['offset'] ?? '0');
        request.response
          ..headers.contentType = ContentType.json
          ..headers.set('content-range', '$offset-$offset/2')
          ..write(
            jsonEncode([
              {
                'id': 2 - offset,
                'action': offset == 0 ? 'update_employee' : 'record_payment',
                'entity_type': offset == 0 ? 'staff_profile' : 'loan_payment',
                'created_at': '2026-12-02T10:00:00Z',
                'actor': {
                  'full_name': 'Sample user',
                  'email': 'sample@example.test',
                },
                'details': {'email': 'employee@example.test'},
              },
            ]),
          );
        await request.response.close();
      });

      final events = await SupabaseStaffRepository(
        client: client,
      ).auditEvents();
      expect(events.map((event) => event.action), [
        'update_employee',
        'record_payment',
      ]);
      expect(events.first.actor, 'Sample user');
      expect(events.first.details['email'], 'employee@example.test');
      expect(
        requests.map((uri) => uri.path),
        everyElement('/rest/v1/staff_audit_events'),
      );
      expect(
        requests.first.queryParameters['order'],
        'created_at.desc.nullslast,id.desc.nullslast',
      );
      expect(requests.map((uri) => uri.queryParameters['offset']), ['0', '1']);
    },
  );

  test(
    'manager can create, change role, deactivate, and delete staff',
    () async {
      final repository = DemoStaffRepository();
      await repository.create(
        const NewStaffMember(
          fullName: 'Srey Mom',
          email: 'sreymom@example.kh',
          password: 'temporary123',
          role: StaffRole.officer,
        ),
      );
      var employee = (await repository.list()).singleWhere(
        (item) => item.email == 'sreymom@example.kh',
      );
      expect(employee.role, StaffRole.officer);
      expect(employee.employeeCode, 'EMP-003');

      await repository.create(
        const NewStaffMember(
          fullName: 'Dara Sok',
          email: 'darasok@example.kh',
          password: 'temporary123',
          role: StaffRole.officer,
        ),
      );
      expect(
        (await repository.list())
            .singleWhere((item) => item.email == 'darasok@example.kh')
            .employeeCode,
        'EMP-004',
      );

      await repository.update(
        employee.id,
        const StaffMemberChanges(
          fullName: 'Srey Mom Manager',
          email: 'sreymom@example.kh',
          role: StaffRole.manager,
          isActive: false,
        ),
      );
      employee = (await repository.list()).singleWhere(
        (item) => item.id == employee.id,
      );
      expect(employee.role, StaffRole.manager);
      expect(employee.isActive, isFalse);
      expect(employee.employeeCode, 'EMP-003');

      await repository.delete(employee.id);
      expect(
        (await repository.list()).where((item) => item.id == employee.id),
        isEmpty,
      );
    },
  );
}
