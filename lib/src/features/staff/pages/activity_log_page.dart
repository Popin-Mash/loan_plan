import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../../../data/staff_repository.dart';
import '../../../models/entities.dart';
import '../../../services/auth_service.dart';
import '../../../services/error_messages.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/workflow.dart';

enum _Filter {
  all,
  payments,
  applications,
  employees;

  String get label => switch (this) {
    all => workflowText('All', 'ទាំងអស់'),
    payments => workflowText('Payments', 'ការបង់ប្រាក់'),
    applications => workflowText('Applications', 'ពាក្យស្នើសុំ'),
    employees => workflowText('Employees', 'បុគ្គលិក'),
  };

  IconData? get icon => switch (this) {
    all => null,
    payments => Icons.payments_outlined,
    applications => Icons.description_outlined,
    employees => Icons.badge_outlined,
  };

  bool matches(StaffAuditEvent event) => switch (this) {
    all => true,
    payments => event.entityType == 'loan_payment',
    applications => const {
      'loan_application',
      'loan',
    }.contains(event.entityType),
    employees => event.entityType == 'staff_profile',
  };
}

class ActivityLogPage extends StatefulWidget {
  const ActivityLogPage({super.key});

  @override
  State<ActivityLogPage> createState() => _ActivityLogPageState();
}

class _ActivityLogPageState extends State<ActivityLogPage> {
  final _search = TextEditingController();
  Worker? _authWorker;
  Future<List<StaffAuditEvent>>? _events;
  _Filter _filter = _Filter.all;
  String _query = '';

  bool get _canView =>
      AuthService.instance.currentUser.value?.role == StaffRole.manager;

  @override
  void initState() {
    super.initState();
    _syncAccess(notify: false);
    _authWorker = ever(AuthService.instance.currentUser, (_) => _syncAccess());
  }

  void _syncAccess({bool notify = true}) {
    if (!mounted) return;
    if (_canView) {
      if (_events == null) {
        final next = Get.find<StaffRepository>().auditEvents();
        if (notify) {
          setState(() {
            _events = next;
          });
        } else {
          _events = next;
        }
      }
    } else if (_events != null) {
      if (notify) {
        setState(() {
          _events = null;
        });
      } else {
        _events = null;
      }
    }
  }

  @override
  void dispose() {
    _authWorker?.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!_canView) return;
    final next = Get.find<StaffRepository>().auditEvents();
    setState(() {
      _events = next;
    });
    try {
      await next;
    } catch (_) {
      // The list displays a retry action when the request fails.
    }
  }

  void _clear() {
    _search.clear();
    setState(() {
      _query = '';
      _filter = _Filter.all;
    });
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final allowed = _canView;
    return Scaffold(
      appBar: AppBar(
        title: Text(workflowText('Activity log', 'កំណត់ហេតុសកម្មភាព')),
        actions: [
          if (allowed)
            IconButton(
              tooltip: workflowText('Refresh activity', 'ផ្ទុកកំណត់ហេតុឡើងវិញ'),
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: SafeArea(
        child: allowed
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: FutureBuilder<List<StaffAuditEvent>>(
                    future: _events,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  snapshot.error == null
                                      ? workflowText(
                                          'Could not load the activity log.',
                                          'មិនអាចផ្ទុកកំណត់ហេតុសកម្មភាពបានទេ។',
                                        )
                                      : friendlyErrorMessage(
                                          snapshot.error!,
                                          fallbackEn:
                                              'Could not load the activity log.',
                                          fallbackKm:
                                              'មិនអាចផ្ទុកកំណត់ហេតុសកម្មភាពបានទេ។',
                                        ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 12),
                                OutlinedButton(
                                  onPressed: _refresh,
                                  child: Text('retry'.tr),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      return _activityList(snapshot.data ?? const []);
                    },
                  ),
                ),
              )
            : Center(
                child: Text(
                  workflowText(
                    'Manager access required',
                    'ត្រូវការសិទ្ធិអ្នកគ្រប់គ្រង',
                  ),
                ),
              ),
      ),
    );
  });

  Widget _activityList(List<StaffAuditEvent> events) {
    final visible = events.where((event) {
      if (!_filter.matches(event)) return false;
      return _query.isEmpty ||
          [
            event.actor,
            event.actorEmail,
            event.action,
            _appearance(event.action).label,
            _details(event),
          ].any((value) => value.toLowerCase().contains(_query));
    }).toList();

    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: ColoredBox(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _search,
                      onChanged: (text) =>
                          setState(() => _query = text.trim().toLowerCase()),
                      decoration: InputDecoration(
                        fillColor: AppColors.canvas,
                        prefixIcon: const Icon(Icons.search),
                        hintText: workflowText(
                          'Search staff, email or activity',
                          'ស្វែងរកបុគ្គលិក អ៊ីមែល ឬសកម្មភាព',
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final filter in _Filter.values)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                selected: _filter == filter,
                                showCheckmark: false,
                                selectedColor: AppColors.navy,
                                labelPadding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                ),
                                side: const BorderSide(color: AppColors.line),
                                avatar: filter.icon == null
                                    ? null
                                    : Icon(
                                        filter.icon,
                                        size: 16,
                                        color: _filter == filter
                                            ? Colors.white
                                            : AppColors.ink,
                                      ),
                                label: Text(
                                  filter == _Filter.all
                                      ? '(${events.length})'
                                      : filter.label,
                                  semanticsLabel: filter == _Filter.all
                                      ? '${filter.label} (${events.length})'
                                      : null,
                                  style: TextStyle(
                                    color: _filter == filter
                                        ? Colors.white
                                        : AppColors.ink,
                                  ),
                                ),
                                onSelected: (_) =>
                                    setState(() => _filter = filter),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            workflowText(
                              'Showing ${visible.length} of ${events.length} events',
                              'បង្ហាញ ${visible.length} នៃ ${events.length} កំណត់ហេតុ',
                            ),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        TextButton(
                          onPressed: _query.isEmpty && _filter == _Filter.all
                              ? null
                              : _clear,
                          child: Text(
                            workflowText('Clear filters', 'សម្អាតតម្រង'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (visible.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(
                  workflowText(
                    'No matching activity',
                    'មិនមានសកម្មភាពត្រូវនឹងតម្រង',
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverList.builder(
                itemCount: visible.length,
                itemBuilder: (_, index) => _ActivityCard(visible[index]),
              ),
            ),
        ],
      ),
    );
  }
}

({String label, IconData icon, Color color}) _appearance(String action) {
  final (label, icon, color) = switch (action) {
    'create_employee' => (
      workflowText('Employee created', 'បង្កើតគណនីបុគ្គលិក'),
      Icons.check_circle_outline,
      const Color(0xFF1768A6),
    ),
    'update_employee' => (
      workflowText('Employee updated', 'កែប្រែព័ត៌មានបុគ្គលិក'),
      Icons.edit_outlined,
      AppColors.warning,
    ),
    'deactivate_employee' => (
      workflowText('Employee deactivated', 'បិទគណនីបុគ្គលិក'),
      Icons.person_off_outlined,
      AppColors.warning,
    ),
    'delete_employee' => (
      workflowText('Employee deleted', 'លុបគណនីបុគ្គលិក'),
      Icons.delete_outline,
      AppColors.danger,
    ),
    'submit_application' => (
      workflowText('Application submitted', 'ដាក់ស្នើពាក្យសុំ'),
      Icons.description_outlined,
      AppColors.navy,
    ),
    'approve_application' => (
      workflowText('Application approved', 'អនុម័តពាក្យស្នើសុំ'),
      Icons.check_circle_outline,
      AppColors.success,
    ),
    'reject_application' => (
      workflowText('Application rejected', 'បដិសេធពាក្យស្នើសុំ'),
      Icons.cancel_outlined,
      AppColors.danger,
    ),
    'request_application_changes' => (
      workflowText('Changes requested', 'ស្នើកែប្រែ'),
      Icons.edit_outlined,
      AppColors.warning,
    ),
    'disburse_loan' => (
      workflowText('Loan disbursed', 'បញ្ចេញប្រាក់កម្ចី'),
      Icons.account_balance_wallet_outlined,
      AppColors.teal,
    ),
    'record_payment' => (
      workflowText('Payment recorded', 'កត់ត្រាការបង់ប្រាក់'),
      Icons.payments_outlined,
      AppColors.success,
    ),
    _ => (action.replaceAll('_', ' '), Icons.history, AppColors.muted),
  };
  return (label: label, icon: icon, color: color);
}

String _details(StaffAuditEvent event) {
  final data = event.details;
  return [
    if (data['role'] case final String role) role,
    if (data['email'] case final String email when email.isNotEmpty) email,
    if (data['is_active'] case final bool active)
      active
          ? workflowText('Active', 'សកម្ម')
          : workflowText('Inactive', 'អសកម្ម'),
    if ((data['amount'] ?? data['principal']) case final num amount)
      '${data['currency'] ?? ''} ${NumberFormat.decimalPattern().format(amount)}'
          .trim(),
    if (data['reason'] case final String reason when reason.trim().isNotEmpty)
      reason,
  ].join(' · ');
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard(this.event);

  final StaffAuditEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final style = _appearance(event.action);
    final details = _details(event);
    final tint = style.color.withValues(alpha: .09);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.line),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: tint,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(style.icon, color: style.color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 5,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        event.actor.isEmpty
                            ? workflowText('Staff member', 'បុគ្គលិក')
                            : event.actor,
                        style: theme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: tint,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          child: Text(
                            style.label,
                            style: theme.labelMedium?.copyWith(
                              color: style.color,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (details.isNotEmpty)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(top: 8),
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: AppColors.canvas,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(details, style: theme.bodySmall),
                    ),
                  const SizedBox(height: 7),
                  Row(
                    children: [
                      const Icon(
                        Icons.schedule,
                        size: 14,
                        color: AppColors.muted,
                      ),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          DateFormat(
                            'yyyy-MM-dd HH:mm',
                          ).format(event.createdAt.toLocal()),
                          style: theme.bodySmall?.copyWith(
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
