import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../data/staff_repository.dart';
import '../models/entities.dart';
import '../services/auth_service.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';

class EmployeesPage extends StatefulWidget {
  const EmployeesPage({super.key});

  @override
  State<EmployeesPage> createState() => _EmployeesPageState();
}

class _EmployeesPageState extends State<EmployeesPage> {
  final _repository = Get.find<StaffRepository>();
  var _members = const <StaffMemberEntity>[];
  var _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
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

  Future<void> _create() async {
    final result = await showDialog<_EmployeeFormResult>(
      context: context,
      builder: (_) => const _EmployeeFormDialog(),
    );
    if (result == null) return;
    await _mutate(
      () => _repository.create(
        NewStaffMember(
          fullName: result.fullName,
          email: result.email,
          password: result.password,
          role: result.role,
        ),
      ),
      'Employee created',
    );
  }

  Future<void> _edit(StaffMemberEntity member) async {
    final result = await showDialog<_EmployeeFormResult>(
      context: context,
      builder: (_) => _EmployeeFormDialog(member: member),
    );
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
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
            children: [
              PageHeading(
                title: 'Employee management',
                subtitle: '${_members.length} employees',
              ),
              const SizedBox(height: 16),
              if (_members.isEmpty && !_loading)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: Text('No employees found.')),
                ),
              for (final member in _members)
                _EmployeeCard(
                  member: member,
                  isCurrentUser: member.id == current?.id,
                  busy: _loading,
                  onEdit: () => _edit(member),
                  onDelete: () => _delete(member),
                ),
            ],
          ),
        ),
      ),
    );
  }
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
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
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(member.email),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    children: [
                      StatusChip(
                        member.role == StaffRole.manager
                            ? 'Manager'
                            : 'Officer',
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
                ],
              ),
            ),
            if (!isCurrentUser)
              PopupMenuButton<String>(
                enabled: !busy,
                onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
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
      ),
    ),
  );
}

class _EmployeeFormResult {
  const _EmployeeFormResult({
    required this.fullName,
    required this.email,
    required this.password,
    required this.role,
    required this.isActive,
  });

  final String fullName;
  final String email;
  final String password;
  final StaffRole role;
  final bool isActive;
}

class _EmployeeFormDialog extends StatefulWidget {
  const _EmployeeFormDialog({this.member});

  final StaffMemberEntity? member;

  @override
  State<_EmployeeFormDialog> createState() => _EmployeeFormDialogState();
}

class _EmployeeFormDialogState extends State<_EmployeeFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _password;
  late final TextEditingController _confirmPassword;
  late StaffRole _role;
  late bool _active;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.member?.fullName);
    _email = TextEditingController(text: widget.member?.email);
    _password = TextEditingController();
    _confirmPassword = TextEditingController();
    _role = widget.member?.role ?? StaffRole.officer;
    _active = widget.member?.isActive ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  static bool _isValidEmail(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(
      context,
      _EmployeeFormResult(
        fullName: _name.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
        role: _role,
        isActive: _active,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final creating = widget.member == null;
    return AlertDialog(
      title: Text(creating ? 'New employee' : 'Edit employee'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  validator: (value) => (value?.trim().length ?? 0) < 2
                      ? 'Enter the employee name'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                  autocorrect: false,
                  textInputAction: TextInputAction.next,
                  validator: (value) {
                    final email = value?.trim() ?? '';
                    return _isValidEmail(email) ? null : 'Enter a valid email';
                  },
                ),
                if (creating) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Temporary password',
                      helperText: 'At least 8 characters',
                    ),
                    validator: (value) => (value?.length ?? 0) < 8
                        ? 'Use at least 8 characters'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _confirmPassword,
                    obscureText: true,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Confirm password',
                    ),
                    validator: (value) => value != _password.text
                        ? 'Passwords do not match'
                        : null,
                  ),
                ] else ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'New password',
                      helperText: 'Optional; at least 8 characters',
                    ),
                    validator: (value) =>
                        value != null && value.isNotEmpty && value.length < 8
                        ? 'Use at least 8 characters'
                        : null,
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<StaffRole>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: StaffRole.values
                      .map(
                        (role) => DropdownMenuItem(
                          value: role,
                          child: Text(
                            role == StaffRole.manager ? 'Manager' : 'Officer',
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() => _role = value!),
                ),
                if (!creating)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active account'),
                    value: _active,
                    onChanged: (value) => setState(() => _active = value),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
