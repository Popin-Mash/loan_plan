import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../data/staff_repository.dart';
import '../../../models/entities.dart';
import '../../../services/auth_service.dart';
import '../../../services/error_messages.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/workflow.dart';
import 'employee_form_page.dart';

enum _EmployeeFilter { all, active, managers }

class EmployeesPage extends StatefulWidget {
  const EmployeesPage({super.key});

  @override
  State<EmployeesPage> createState() => _EmployeesPageState();
}

class _EmployeesPageState extends State<EmployeesPage> {
  final _repository = Get.find<StaffRepository>();
  final _search = TextEditingController();
  final _tableScroll = ScrollController();
  Worker? _authWorker;
  var _members = const <StaffMemberEntity>[];
  var _query = '';
  var _filter = _EmployeeFilter.all;
  var _ascending = true;
  var _loading = false;
  var _mutating = false;
  String? _error;

  bool get _isManager =>
      AuthService.instance.currentUser.value?.role == StaffRole.manager;

  List<StaffMemberEntity> get _filtered {
    final query = _query.trim().toLowerCase();
    final items = _members.where((member) {
      final matchesFilter = switch (_filter) {
        _EmployeeFilter.all => true,
        _EmployeeFilter.active => member.isActive,
        _EmployeeFilter.managers => member.role == StaffRole.manager,
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;
      return '${member.fullName} ${member.email} ${member.phone} '
              '${member.employeeCode} ${member.jobTitle} ${member.id}'
          .toLowerCase()
          .contains(query);
    }).toList();
    items.sort((a, b) {
      final order = a.fullName.toLowerCase().compareTo(
        b.fullName.toLowerCase(),
      );
      return _ascending ? order : -order;
    });
    return items;
  }

  @override
  void initState() {
    super.initState();
    _authWorker = ever(AuthService.instance.currentUser, (_) => _syncAccess());
    if (_isManager) _load();
  }

  void _syncAccess() {
    if (!mounted) return;
    if (_isManager) {
      if (_members.isEmpty && !_loading && !_mutating) _load();
    } else if (_members.isNotEmpty || _error != null || _loading) {
      setState(() {
        _members = const [];
        _error = null;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _authWorker?.dispose();
    _search.dispose();
    _tableScroll.dispose();
    super.dispose();
  }

  Future<bool> _load({bool allowDuringMutation = false}) async {
    if (!mounted || !_isManager) return false;
    if (_mutating && !allowDuringMutation) return false;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final members = await _repository.list();
      if (!mounted) return false;
      setState(() => _members = members);
      return true;
    } catch (error) {
      if (mounted) setState(() => _error = friendlyErrorMessage(error));
      return false;
    } finally {
      if (mounted && !_mutating) setState(() => _loading = false);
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
    if (result == null || !mounted) return;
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
          avatarBytes: result.avatarBytes,
          avatarExtension: result.avatarExtension,
        ),
      ),
      workflowText('Employee created', 'បានបង្កើតបុគ្គលិក'),
    );
  }

  Future<void> _edit(StaffMemberEntity member) async {
    final result = await _openForm(member);
    if (result == null || !mounted) return;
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
          avatarBytes: result.avatarBytes,
          avatarExtension: result.avatarExtension,
          removeAvatar: result.removeAvatar,
        ),
      ),
      workflowText('Employee updated', 'បានកែប្រែព័ត៌មានបុគ្គលិក'),
    );
  }

  Future<void> _delete(StaffMemberEntity member) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(workflowText('Delete employee?', 'លុបបុគ្គលិក?')),
        content: Text(
          workflowText(
            '${member.fullName} will be deleted if unused. If this employee has '
                'loan history, the account will be deactivated to preserve the audit trail.',
            '${member.fullName} នឹងត្រូវបានលុបប្រសិនបើមិនមានប្រវត្តិការងារ។ ប្រសិនបើមានប្រវត្តិកម្ចី គណនីនឹងត្រូវបិទដំណើរការដើម្បីរក្សាប្រវត្តិសវនកម្ម។',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(workflowText('Cancel', 'បោះបង់')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(workflowText('Delete', 'លុប')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _mutate(
      () => _repository.delete(member.id),
      workflowText('Employee removed', 'បានលុបបុគ្គលិក'),
    );
  }

  Future<void> _mutate(Future<void> Function() action, String message) async {
    if (_loading || _mutating || !mounted) return;
    setState(() {
      _mutating = true;
      _loading = true;
    });
    Object? failure;
    try {
      await action();
    } catch (error) {
      failure = error;
    }
    if (!mounted) return;
    final refreshed = await _load(allowDuringMutation: true);
    if (!mounted) return;
    setState(() {
      _mutating = false;
      _loading = false;
    });
    if (failure != null) {
      Get.snackbar(
        workflowText(
          'Employee operation failed',
          'ប្រតិបត្តិការបុគ្គលិកបរាជ័យ',
        ),
        friendlyErrorMessage(failure),
        snackPosition: SnackPosition.BOTTOM,
      );
    } else if (refreshed) {
      Get.snackbar(
        workflowText('Success', 'ជោគជ័យ'),
        message,
        snackPosition: SnackPosition.BOTTOM,
      );
    }
  }

  void _selectFilter(_EmployeeFilter target) {
    setState(() {
      _filter = _filter == target ? _EmployeeFilter.all : target;
    });
  }

  void _clearFilters() {
    _search.clear();
    setState(() {
      _query = '';
      _filter = _EmployeeFilter.all;
    });
  }

  Future<void> _showDetails(
    StaffMemberEntity member, {
    required bool isCurrentUser,
  }) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (context) => _EmployeeDetailsSheet(
        member: member,
        isCurrentUser: isCurrentUser,
        busy: _loading,
      ),
    );
    if (!mounted) return;
    if (action == 'edit') {
      await _edit(member);
    } else if (action == 'delete') {
      await _delete(member);
    }
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final current = AuthService.instance.currentUser.value;
    if (current?.role != StaffRole.manager) {
      return Scaffold(
        appBar: AppBar(title: Text(workflowText('Employees', 'បុគ្គលិក'))),
        body: Center(
          child: Text(
            workflowText(
              'Manager access is required.',
              'តម្រូវឱ្យមានសិទ្ធិអ្នកគ្រប់គ្រង។',
            ),
          ),
        ),
      );
    }
    final filtered = _filtered;
    final active = _members.where((member) => member.isActive).length;
    final managers = _members
        .where((member) => member.role == StaffRole.manager)
        .length;
    final hasActiveFilters =
        _query.trim().isNotEmpty || _filter != _EmployeeFilter.all;
    final wide = MediaQuery.sizeOf(context).width >= 680;

    return Scaffold(
      appBar: AppBar(
        title: Text(workflowText('Employees', 'បុគ្គលិក')),
        actions: [
          IconButton(
            tooltip: workflowText('Refresh employees', 'ផ្ទុកបុគ្គលិកឡើងវិញ'),
            onPressed: _loading || _mutating ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: AsyncBody(
        loading: _loading && _members.isEmpty,
        error: _error,
        onRetry: _load,
        child: RefreshIndicator(
          onRefresh: () => _load(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              wide ? 24 : 16,
              20,
              wide ? 24 : 16,
              32,
            ),
            children: [
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PageHeading(
                        title: workflowText(
                          'Employee management',
                          'ការគ្រប់គ្រងបុគ្គលិក',
                        ),
                        subtitle: workflowText(
                          'Create accounts and manage employee access',
                          'បង្កើតគណនី និងគ្រប់គ្រងសិទ្ធិចូលប្រើរបស់បុគ្គលិក',
                        ),
                        action: FilledButton.icon(
                          onPressed: _loading ? null : _create,
                          icon: const Icon(Icons.person_add_alt_1, size: 18),
                          label: Text(
                            workflowText('New employee', 'បុគ្គលិកថ្មី'),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _SummaryBar(
                        total: _members.length,
                        active: active,
                        managers: managers,
                        selected: _filter,
                        onSelect: _selectFilter,
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _search,
                        onChanged: (value) => setState(() => _query = value),
                        decoration: InputDecoration(
                          labelText: workflowText(
                            'Search employees',
                            'ស្វែងរកបុគ្គលិក',
                          ),
                          hintText: workflowText(
                            'Name, code, phone, email, or job title',
                            'ឈ្មោះ លេខកូដ ទូរស័ព្ទ អ៊ីមែល ឬតួនាទី',
                          ),
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: workflowText(
                                    'Clear search',
                                    'សម្អាតការស្វែងរក',
                                  ),
                                  onPressed: () {
                                    _search.clear();
                                    setState(() => _query = '');
                                  },
                                  icon: const Icon(Icons.close),
                                ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (filtered.isEmpty)
                        _EmptyEmployeeTable(
                          hasMembers: _members.isNotEmpty,
                          hasFilters: hasActiveFilters,
                          onClearFilters: _clearFilters,
                          onCreate: _loading ? null : _create,
                        )
                      else
                        _EmployeeTableCard(
                          members: filtered,
                          totalCount: _members.length,
                          currentUserId: current?.id,
                          ascending: _ascending,
                          busy: _loading,
                          scrollController: _tableScroll,
                          onToggleSort: () =>
                              setState(() => _ascending = !_ascending),
                          onInspect: (member) => _showDetails(
                            member,
                            isCurrentUser: member.id == current?.id,
                          ),
                          onEdit: _edit,
                          onDelete: _delete,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  });
}

class _SummaryBar extends StatelessWidget {
  const _SummaryBar({
    required this.total,
    required this.active,
    required this.managers,
    required this.selected,
    required this.onSelect,
  });

  final int total;
  final int active;
  final int managers;
  final _EmployeeFilter selected;
  final ValueChanged<_EmployeeFilter> onSelect;

  @override
  Widget build(BuildContext context) => Container(
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.line),
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _SummarySegment(
              label: workflowText('Total', 'សរុប'),
              value: total,
              icon: Icons.groups_outlined,
              color: AppColors.navy,
              selected: selected == _EmployeeFilter.all,
              onTap: () => onSelect(_EmployeeFilter.all),
            ),
          ),
          const VerticalDivider(width: 1, thickness: 1, color: AppColors.line),
          Expanded(
            child: _SummarySegment(
              label: workflowText('Active', 'សកម្ម'),
              value: active,
              icon: Icons.verified_user_outlined,
              color: AppColors.success,
              selected: selected == _EmployeeFilter.active,
              onTap: () => onSelect(_EmployeeFilter.active),
            ),
          ),
          const VerticalDivider(width: 1, thickness: 1, color: AppColors.line),
          Expanded(
            child: _SummarySegment(
              label: workflowText('Managers', 'អ្នកគ្រប់គ្រង'),
              value: managers,
              icon: Icons.admin_panel_settings_outlined,
              color: AppColors.teal,
              selected: selected == _EmployeeFilter.managers,
              onTap: () => onSelect(_EmployeeFilter.managers),
            ),
          ),
        ],
      ),
    ),
  );
}

class _SummarySegment extends StatelessWidget {
  const _SummarySegment({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int value;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? color.withValues(alpha: .07) : Colors.white,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    value.toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.titleLarge?.copyWith(color: color),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: selected ? AppColors.ink : AppColors.muted,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _EmployeeTableCard extends StatelessWidget {
  const _EmployeeTableCard({
    required this.members,
    required this.totalCount,
    required this.currentUserId,
    required this.ascending,
    required this.busy,
    required this.scrollController,
    required this.onToggleSort,
    required this.onInspect,
    required this.onEdit,
    required this.onDelete,
  });

  final List<StaffMemberEntity> members;
  final int totalCount;
  final String? currentUserId;
  final bool ascending;
  final bool busy;
  final ScrollController scrollController;
  final VoidCallback onToggleSort;
  final ValueChanged<StaffMemberEntity> onInspect;
  final ValueChanged<StaffMemberEntity> onEdit;
  final ValueChanged<StaffMemberEntity> onDelete;

  static const _employeeWidth = 210.0;
  static const _roleWidth = 114.0;
  static const _statusWidth = 108.0;
  static const _codeWidth = 104.0;
  static const _phoneWidth = 132.0;
  static const _emailWidth = 210.0;
  static const _actionsWidth = 52.0;
  static const _baseMinWidth =
      _employeeWidth +
      _roleWidth +
      _statusWidth +
      _codeWidth +
      _phoneWidth +
      _emailWidth +
      _actionsWidth;

  @override
  Widget build(BuildContext context) {
    final scale = (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(
      1.0,
      1.6,
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.line),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final minWidth = _baseMinWidth * scale;
          final tableWidth = constraints.maxWidth.clamp(
            minWidth,
            double.infinity,
          );
          final scrollable = minWidth > constraints.maxWidth + 1;
          final extra = (tableWidth - minWidth).clamp(0.0, double.infinity);
          final employeeCol = _employeeWidth * scale + extra * 0.55;
          final emailCol = _emailWidth * scale + extra * 0.45;
          final roleCol = _roleWidth * scale;
          final statusCol = _statusWidth * scale;
          final codeCol = _codeWidth * scale;
          final phoneCol = _phoneWidth * scale;
          final actionsCol = _actionsWidth * scale;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Scrollbar(
                controller: scrollController,
                thumbVisibility: scrollable,
                child: SingleChildScrollView(
                  controller: scrollController,
                  scrollDirection: Axis.horizontal,
                  child: SizedBox(
                    width: tableWidth,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _TableHeaderRow(
                          ascending: ascending,
                          onToggleSort: onToggleSort,
                          employeeWidth: employeeCol,
                          roleWidth: roleCol,
                          statusWidth: statusCol,
                          codeWidth: codeCol,
                          phoneWidth: phoneCol,
                          emailWidth: emailCol,
                          actionsWidth: actionsCol,
                        ),
                        for (final (index, member) in members.indexed)
                          _EmployeeTableRow(
                            key: ValueKey('employee-row-${member.id}'),
                            member: member,
                            isCurrentUser: member.id == currentUserId,
                            striped: index.isOdd,
                            isLast: index == members.length - 1,
                            busy: busy,
                            employeeWidth: employeeCol,
                            roleWidth: roleCol,
                            statusWidth: statusCol,
                            codeWidth: codeCol,
                            phoneWidth: phoneCol,
                            emailWidth: emailCol,
                            actionsWidth: actionsCol,
                            onTap: () => onInspect(member),
                            onEdit: () => onEdit(member),
                            onDelete: () => onDelete(member),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.canvas,
                  border: Border(top: BorderSide(color: AppColors.line)),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      members.length == totalCount
                          ? workflowText(
                              '${members.length} ${members.length == 1 ? 'employee' : 'employees'}',
                              'បុគ្គលិក ${members.length} នាក់',
                            )
                          : workflowText(
                              'Showing ${members.length} of $totalCount employees',
                              'បង្ហាញ ${members.length} នៃបុគ្គលិក $totalCount នាក់',
                            ),
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 12,
                      ),
                    ),
                    if (scrollable)
                      Text(
                        workflowText(
                          'Tap a row for details • Swipe for more columns',
                          'ចុចលើជួរដើម្បីមើលលម្អិត • អូសទៅស្តាំដើម្បីមើលជួរឈរបន្ថែម',
                        ),
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _TableHeaderRow extends StatelessWidget {
  const _TableHeaderRow({
    required this.ascending,
    required this.onToggleSort,
    required this.employeeWidth,
    required this.roleWidth,
    required this.statusWidth,
    required this.codeWidth,
    required this.phoneWidth,
    required this.emailWidth,
    required this.actionsWidth,
  });

  final bool ascending;
  final VoidCallback onToggleSort;
  final double employeeWidth;
  final double roleWidth;
  final double statusWidth;
  final double codeWidth;
  final double phoneWidth;
  final double emailWidth;
  final double actionsWidth;

  static const _headerStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w700,
    color: AppColors.muted,
  );

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 44),
    decoration: const BoxDecoration(
      color: AppColors.canvas,
      border: Border(bottom: BorderSide(color: AppColors.line)),
    ),
    child: Row(
      children: [
        SizedBox(
          width: employeeWidth,
          child: TextButton(
            onPressed: onToggleSort,
            style: TextButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              minimumSize: const Size(0, 44),
            ),
            child: Text(
              '${workflowText('Employee', 'បុគ្គលិក')} ${ascending ? '↑' : '↓'}',
              style: _headerStyle,
            ),
          ),
        ),
        _HeaderCell(label: workflowText('Role', 'តួនាទី'), width: roleWidth),
        _HeaderCell(
          label: workflowText('Status', 'ស្ថានភាព'),
          width: statusWidth,
        ),
        _HeaderCell(label: workflowText('Code', 'លេខកូដ'), width: codeWidth),
        _HeaderCell(
          label: workflowText('Phone', 'ទូរស័ព្ទ'),
          width: phoneWidth,
        ),
        _HeaderCell(label: workflowText('Email', 'អ៊ីមែល'), width: emailWidth),
        SizedBox(width: actionsWidth),
      ],
    ),
  );
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({required this.label, required this.width});

  final String label;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _TableHeaderRow._headerStyle,
      ),
    ),
  );
}

class _EmployeeTableRow extends StatelessWidget {
  const _EmployeeTableRow({
    super.key,
    required this.member,
    required this.isCurrentUser,
    required this.striped,
    required this.isLast,
    required this.busy,
    required this.employeeWidth,
    required this.roleWidth,
    required this.statusWidth,
    required this.codeWidth,
    required this.phoneWidth,
    required this.emailWidth,
    required this.actionsWidth,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  final StaffMemberEntity member;
  final bool isCurrentUser;
  final bool striped;
  final bool isLast;
  final bool busy;
  final double employeeWidth;
  final double roleWidth;
  final double statusWidth;
  final double codeWidth;
  final double phoneWidth;
  final double emailWidth;
  final double actionsWidth;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  String get _subtitle => member.jobTitle.isEmpty
      ? (member.role == StaffRole.manager ? 'Manager' : 'Loan Officer')
      : member.jobTitle;

  @override
  Widget build(BuildContext context) => Material(
    color: striped ? const Color(0xFFFAFCFD) : Colors.white,
    child: InkWell(
      onTap: busy ? null : onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        decoration: BoxDecoration(
          border: isLast
              ? null
              : const Border(bottom: BorderSide(color: AppColors.line)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: employeeWidth,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    StaffPortrait(member, size: 36),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${member.fullName}${isCurrentUser ? ' (you)' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                          Text(
                            _subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(
              width: roleWidth,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: StatusChip(
                    member.role == StaffRole.manager
                        ? workflowText('Manager', 'អ្នកគ្រប់គ្រង')
                        : workflowText('Officer', 'មន្ត្រីឥណទាន'),
                    color: AppColors.teal,
                  ),
                ),
              ),
            ),
            SizedBox(
              width: statusWidth,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: StatusChip(
                    member.isActive
                        ? workflowText('Active', 'សកម្ម')
                        : workflowText('Inactive', 'អសកម្ម'),
                    color: member.isActive
                        ? AppColors.success
                        : AppColors.muted,
                  ),
                ),
              ),
            ),
            _TextCell(
              text: member.employeeCode.isEmpty ? '—' : member.employeeCode,
              width: codeWidth,
              muted: member.employeeCode.isEmpty,
            ),
            _TextCell(
              text: member.phone.isEmpty ? '—' : member.phone,
              width: phoneWidth,
              muted: member.phone.isEmpty,
            ),
            _TextCell(
              text: member.email.isEmpty ? '—' : member.email,
              width: emailWidth,
              muted: member.email.isEmpty,
            ),
            SizedBox(
              width: actionsWidth,
              child: isCurrentUser
                  ? const SizedBox.shrink()
                  : Center(
                      child: PopupMenuButton<String>(
                        tooltip: 'Employee actions',
                        enabled: !busy,
                        onSelected: (value) =>
                            value == 'edit' ? onEdit() : onDelete(),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: 'edit',
                            child: Text('Edit employee'),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete employee'),
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _TextCell extends StatelessWidget {
  const _TextCell({
    required this.text,
    required this.width,
    this.muted = false,
  });

  final String text;
  final double width;
  final bool muted;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 13,
          color: muted ? AppColors.muted : AppColors.ink,
        ),
      ),
    ),
  );
}

class _EmptyEmployeeTable extends StatelessWidget {
  const _EmptyEmployeeTable({
    required this.hasMembers,
    required this.hasFilters,
    required this.onClearFilters,
    required this.onCreate,
  });

  final bool hasMembers;
  final bool hasFilters;
  final VoidCallback onClearFilters;
  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(32),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.line),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.person_search_outlined,
          size: 44,
          color: AppColors.muted,
        ),
        const SizedBox(height: 12),
        Text(
          hasMembers
              ? workflowText(
                  'No employees match your filters.',
                  'មិនមានបុគ្គលិកត្រូវនឹងការស្វែងរកឡើយ។',
                )
              : workflowText('No employees found.', 'មិនទាន់មានបុគ្គលិកឡើយ។'),
          style: Theme.of(context).textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        if (hasFilters)
          OutlinedButton(
            onPressed: onClearFilters,
            child: Text(workflowText('Clear filters', 'សម្អាតតម្រង')),
          )
        else
          FilledButton.icon(
            onPressed: onCreate,
            icon: const Icon(Icons.person_add_alt_1, size: 18),
            label: Text(workflowText('New employee', 'បុគ្គលិកថ្មី')),
          ),
      ],
    ),
  );
}

class _EmployeeDetailsSheet extends StatelessWidget {
  const _EmployeeDetailsSheet({
    required this.member,
    required this.isCurrentUser,
    required this.busy,
  });

  final StaffMemberEntity member;
  final bool isCurrentUser;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      if (member.employeeCode.isNotEmpty)
        ('Employee code', member.employeeCode),
      ('Staff ID', member.id),
      if (member.phone.isNotEmpty) ('Phone', member.phone),
      if (member.email.isNotEmpty) ('Email', member.email),
      if (member.gender.isNotEmpty) ('Gender', member.gender),
      if (member.dateOfBirth != null)
        ('Date of birth', workflowDate(member.dateOfBirth!)),
      if (member.nationalId.isNotEmpty) ('National ID', member.nationalId),
      if (member.address.isNotEmpty) ('Address', member.address),
      if (member.startDate != null)
        ('Start date', workflowDate(member.startDate!)),
      if (member.notes.isNotEmpty) ('Notes', member.notes),
    ];

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  StaffPortrait(member, size: 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${member.fullName}${isCurrentUser ? ' (you)' : ''}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          member.jobTitle.isEmpty
                              ? (member.role == StaffRole.manager
                                    ? 'Manager'
                                    : 'Loan Officer')
                              : member.jobTitle,
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  StatusChip(
                    member.role == StaffRole.manager ? 'Manager' : 'Officer',
                    color: AppColors.teal,
                  ),
                  StatusChip(
                    member.isActive ? 'Active' : 'Inactive',
                    color: member.isActive
                        ? AppColors.success
                        : AppColors.muted,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.canvas,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.line),
                ),
                child: Column(
                  children: [
                    for (final (index, (label, value)) in rows.indexed)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          border: index == rows.length - 1
                              ? null
                              : const Border(
                                  bottom: BorderSide(color: AppColors.line),
                                ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 112,
                              child: Text(
                                label,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.muted,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: SelectableText(
                                value,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (!isCurrentUser) ...[
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  alignment: WrapAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        side: const BorderSide(color: AppColors.danger),
                      ),
                      onPressed: busy
                          ? null
                          : () => Navigator.pop(context, 'delete'),
                      icon: const Icon(Icons.delete_outline, size: 18),
                      label: Text(workflowText('Delete', 'លុប')),
                    ),
                    FilledButton.icon(
                      onPressed: busy
                          ? null
                          : () => Navigator.pop(context, 'edit'),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: Text(
                        workflowText('Edit employee', 'កែប្រែបុគ្គលិក'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
