import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../data/staff_repository.dart';
import '../models/entities.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'employee_form_page.dart';

class EmployeesPage extends StatefulWidget {
  const EmployeesPage({super.key});

  @override
  State<EmployeesPage> createState() => _EmployeesPageState();
}

class _EmployeesPageState extends State<EmployeesPage> {
  final _repository = Get.find<StaffRepository>();
  final _search = TextEditingController();
  var _members = const <StaffMemberEntity>[];
  var _query = '';
  var _loading = true;
  String? _error;

  List<StaffMemberEntity> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _members;
    return _members.where((member) {
      return '${member.fullName} ${member.email} ${member.phone} '
              '${member.employeeCode} ${member.jobTitle}'
          .toLowerCase()
          .contains(query);
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final members = await _repository.list();
      if (mounted) setState(() => _members = members);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<EmployeeFormResult?> _openForm([StaffMemberEntity? member]) =>
      Navigator.of(context).push<EmployeeFormResult>(
        MaterialPageRoute(
          builder: (_) => EmployeeFormPage(member: member),
          fullscreenDialog: member == null,
        ),
      );

  Future<void> _create() async {
    final result = await _openForm();
    if (result == null) return;
    await _mutate(
      () => _repository.create(
        NewStaffMember(
          fullName: result.fullName,
          email: result.email,
          password: result.password,
          role: result.role,
          phone: result.phone,
          gender: result.gender,
          dateOfBirth: result.dateOfBirth,
          nationalId: result.nationalId,
          address: result.address,
          jobTitle: result.jobTitle,
          startDate: result.startDate,
          notes: result.notes,
          isActive: result.isActive,
        ),
      ),
      'Employee created',
    );
  }

  Future<void> _edit(StaffMemberEntity member) async {
    final result = await _openForm(member);
    if (result == null) return;
    await _mutate(
      () => _repository.update(
        member.id,
        StaffMemberChanges(
          fullName: result.fullName,
          email: result.email,
          role: result.role,
          isActive: result.isActive,
          password: result.password,
          phone: result.phone,
          gender: result.gender,
          dateOfBirth: result.dateOfBirth,
          nationalId: result.nationalId,
          address: result.address,
          jobTitle: result.jobTitle,
          startDate: result.startDate,
          notes: result.notes,
        ),
      ),
      'Employee updated',
    );
  }

  Future<void> _delete(StaffMemberEntity member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete employee?'),
        content: Text(
          '${member.fullName} will be deleted if unused. If this employee has '
          'loan history, the account will be deactivated to preserve the audit trail.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _mutate(() => _repository.delete(member.id), 'Employee removed');
  }

  Future<void> _mutate(Future<void> Function() action, String message) async {
    setState(() => _loading = true);
    try {
      await action();
      await _load();
      Get.snackbar('Success', message, snackPosition: SnackPosition.BOTTOM);
    } catch (error) {
      if (mounted) setState(() => _loading = false);
      Get.snackbar(
        'Employee operation failed',
        error.toString(),
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = AuthService.instance.currentUser.value;
    if (current?.role != StaffRole.manager) {
      return Scaffold(
        appBar: AppBar(title: const Text('Employees')),
        body: const Center(child: Text('Manager access is required.')),
      );
    }
    final filtered = _filtered;
    final active = _members.where((member) => member.isActive).length;
    final managers = _members
        .where((member) => member.role == StaffRole.manager)
        .length;
    return Scaffold(
      appBar: AppBar(title: const Text('Employees')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _loading ? null : _create,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('New employee'),
      ),
      body: AsyncBody(
        loading: _loading && _members.isEmpty,
        error: _error,
        onRetry: _load,
        child: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1040),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const PageHeading(
                            title: 'Employee management',
                            subtitle:
                                'Create accounts and manage employee access',
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              _SummaryCard(
                                label: 'Total employees',
                                value: _members.length,
                                icon: Icons.groups_outlined,
                              ),
                              _SummaryCard(
                                label: 'Active accounts',
                                value: active,
                                icon: Icons.verified_user_outlined,
                                color: AppColors.success,
                              ),
                              _SummaryCard(
                                label: 'Managers',
                                value: managers,
                                icon: Icons.admin_panel_settings_outlined,
                                color: AppColors.teal,
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _search,
                            onChanged: (value) =>
                                setState(() => _query = value),
                            decoration: InputDecoration(
                              labelText: 'Search employees',
                              hintText: 'Name, ID, phone, email, or job title',
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: _query.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear search',
                                      onPressed: () {
                                        _search.clear();
                                        setState(() => _query = '');
                                      },
                                      icon: const Icon(Icons.close),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (filtered.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.person_search_outlined,
                            size: 48,
                            color: AppColors.muted,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _members.isEmpty
                                ? 'No employees found.'
                                : 'No employees match your search.',
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.crossAxisExtent >= 900
                          ? 2
                          : 1;
                      final textScale =
                          MediaQuery.textScalerOf(context).scale(14) / 14;
                      final cardHeight =
                          200.0 + 72 * (textScale - 1).clamp(0.0, 1.0);
                      return SliverGrid.builder(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          mainAxisExtent: cardHeight,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final member = filtered[index];
                          return _EmployeeCard(
                            member: member,
                            isCurrentUser: member.id == current?.id,
                            busy: _loading,
                            onEdit: () => _edit(member),
                            onDelete: () => _delete(member),
                          );
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.icon,
    this.color = AppColors.navy,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 190,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.line),
    ),
    child: Row(
      children: [
        CircleAvatar(
          backgroundColor: color.withValues(alpha: .1),
          foregroundColor: color,
          child: Icon(icon, size: 21),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value.toString(),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _EmployeeCard extends StatelessWidget {
  const _EmployeeCard({
    required this.member,
    required this.isCurrentUser,
    required this.busy,
    required this.onEdit,
    required this.onDelete,
  });

  final StaffMemberEntity member;
  final bool isCurrentUser;
  final bool busy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: member.isActive
                    ? AppColors.tealBackground
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Icon(
                  member.role == StaffRole.manager
                      ? Icons.admin_panel_settings_outlined
                      : Icons.badge_outlined,
                  color: member.isActive ? AppColors.teal : AppColors.muted,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${member.fullName}${isCurrentUser ? ' (you)' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      member.jobTitle.isEmpty
                          ? (member.role == StaffRole.manager
                                ? 'Manager'
                                : 'Loan Officer')
                          : member.jobTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              if (!isCurrentUser)
                PopupMenuButton<String>(
                  enabled: !busy,
                  onSelected: (value) =>
                      value == 'edit' ? onEdit() : onDelete(),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit employee')),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete employee'),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            [
              if (member.employeeCode.isNotEmpty) member.employeeCode,
              member.email,
            ].join('  ·  '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Text(
            'Staff ID: ${member.id}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (member.phone.isNotEmpty)
            Text(
              member.phone,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const Spacer(),
          Wrap(
            spacing: 8,
            children: [
              StatusChip(
                member.role == StaffRole.manager ? 'Manager' : 'Officer',
                color: AppColors.teal,
              ),
              StatusChip(
                member.isActive ? 'Active' : 'Inactive',
                color: member.isActive ? AppColors.success : AppColors.muted,
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
