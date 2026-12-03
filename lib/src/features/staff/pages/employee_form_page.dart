import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../../models/entities.dart';
import '../models/employee_form_result.dart';
import '../../../services/error_messages.dart';
import '../../../theme/app_theme.dart';

export '../models/employee_form_result.dart';

class EmployeeFormPage extends StatefulWidget {
  const EmployeeFormPage({super.key, this.member});

  final StaffMemberEntity? member;

  @override
  State<EmployeeFormPage> createState() => _EmployeeFormPageState();
}

class _EmployeeFormPageState extends State<EmployeeFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _nationalId;
  late final TextEditingController _address;
  late final TextEditingController _jobTitle;
  late final TextEditingController _email;
  late final TextEditingController _password;
  late final TextEditingController _confirmPassword;
  late final TextEditingController _notes;
  late String _gender;
  late DateTime _birthDate;
  late DateTime _startDate;
  late StaffRole _role;
  late bool _active;
  Uint8List? _avatarBytes;
  String _avatarExtension = 'jpg';
  bool _removeAvatar = false;
  bool _showPassword = false;
  bool _showConfirmPassword = false;
  bool _pickingPhoto = false;
  bool _saving = false;

  bool get _creating => widget.member == null;

  @override
  void initState() {
    super.initState();
    final member = widget.member;
    final now = DateTime.now();
    _name = TextEditingController(text: member?.fullName);
    _phone = TextEditingController(text: member?.phone);
    _nationalId = TextEditingController(text: member?.nationalId);
    _address = TextEditingController(text: member?.address);
    _jobTitle = TextEditingController(text: member?.jobTitle);
    _email = TextEditingController(text: member?.email);
    _password = TextEditingController()..addListener(_passwordChanged);
    _confirmPassword = TextEditingController();
    _notes = TextEditingController(text: member?.notes);
    final rawGender = (member?.gender ?? '').trim().toLowerCase();
    _gender = const {'female', 'male', 'other'}.contains(rawGender)
        ? rawGender
        : 'female';
    _birthDate =
        member?.dateOfBirth ?? DateTime(now.year - 25, now.month, now.day);
    _startDate = member?.startDate ?? DateTime(now.year, now.month, now.day);
    _role = member?.role ?? StaffRole.officer;
    _active = member?.isActive ?? true;
  }

  @override
  void dispose() {
    _password.removeListener(_passwordChanged);
    for (final controller in [
      _name,
      _phone,
      _nationalId,
      _address,
      _jobTitle,
      _email,
      _password,
      _confirmPassword,
      _notes,
    ]) {
      controller.dispose();
    }
    _scrollController.dispose();
    super.dispose();
  }

  void _passwordChanged() => setState(() {});

  static bool _isValidEmail(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);

  static int _passwordScore(String value) {
    if (value.isEmpty) return 0;
    var score = value.length >= 8 ? 1 : 0;
    if (RegExp('[A-Z]').hasMatch(value) && RegExp('[a-z]').hasMatch(value)) {
      score++;
    }
    if (RegExp('[0-9]').hasMatch(value)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(value)) score++;
    return score;
  }

  String _generatePassword() {
    const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    const lower = 'abcdefghijkmnopqrstuvwxyz';
    const digits = '23456789';
    const symbols = '!@#%&*';
    const all = upper + lower + digits + symbols;
    final random = Random.secure();
    final characters = <String>[
      upper[random.nextInt(upper.length)],
      lower[random.nextInt(lower.length)],
      digits[random.nextInt(digits.length)],
      symbols[random.nextInt(symbols.length)],
      for (var index = 0; index < 8; index++) all[random.nextInt(all.length)],
    ]..shuffle(random);
    return characters.join();
  }

  Future<void> _generateAndCopyPassword() async {
    final value = _generatePassword();
    _password.text = value;
    _confirmPassword.text = value;
    var copied = true;
    try {
      await Clipboard.setData(ClipboardData(text: value));
    } on PlatformException {
      copied = false;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          copied
              ? 'Secure password generated and copied'
              : 'Secure password generated',
        ),
      ),
    );
  }

  static DateTime _clampDate(DateTime value, DateTime first, DateTime last) {
    if (value.isBefore(first)) return first;
    if (value.isAfter(last)) return last;
    return value;
  }

  static DateTime _addYearsClamped(DateTime date, int years) {
    final targetYear = date.year + years;
    final lastDay = DateTime(targetYear, date.month + 1, 0).day;
    return DateTime(targetYear, date.month, min(date.day, lastDay));
  }

  Future<void> _pickBirthDate() async {
    final utc = DateTime.now().toUtc();
    final todayUtc = DateTime(utc.year, utc.month, utc.day);
    final first = DateTime(todayUtc.year - 80);
    final last = _addYearsClamped(todayUtc, -16);
    final date = await showDatePicker(
      context: context,
      initialDate: _clampDate(_birthDate, first, last),
      firstDate: first,
      lastDate: last,
      helpText: 'Select date of birth',
    );
    if (date != null && mounted) setState(() => _birthDate = date);
  }

  Future<void> _pickStartDate() async {
    final utc = DateTime.now().toUtc();
    final todayUtc = DateTime(utc.year, utc.month, utc.day);
    final first = DateTime(todayUtc.year - 30);
    final last = _addYearsClamped(todayUtc, 1);
    final date = await showDatePicker(
      context: context,
      initialDate: _clampDate(_startDate, first, last),
      firstDate: first,
      lastDate: last,
      helpText: 'Select employment start date',
    );
    if (date != null && mounted) setState(() => _startDate = date);
  }

  Future<void> _chooseAvatar() async {
    if (_pickingPhoto) return;
    _pickingPhoto = true;
    try {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Take photo'),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (source == null || !mounted) return;
      final file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 80,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 5 * 1024 * 1024) {
        throw StateError('Choose a photo smaller than 5 MB.');
      }
      final extension = file.name.split('.').last.toLowerCase();
      if (!mounted) return;
      setState(() {
        _avatarBytes = bytes;
        _avatarExtension =
            const {'jpg', 'jpeg', 'png', 'webp'}.contains(extension)
            ? extension
            : 'jpg';
        _removeAvatar = false;
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              error,
              fallbackEn: 'Could not select photo. Please try again.',
              fallbackKm: 'មិនអាចជ្រើសរើសរូបភាពបានទេ។ សូមព្យាយាមម្ដងទៀត។',
            ),
          ),
        ),
      );
    } finally {
      _pickingPhoto = false;
    }
  }

  void _clearAvatar() => setState(() {
    _avatarBytes = null;
    _removeAvatar = true;
  });

  void _save() {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final invalid = _formKey.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      final first = invalid.first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !first.mounted) return;
        Scrollable.ensureVisible(
          first.context,
          alignment: .12,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
        );
      });
      return;
    }
    _saving = true;
    Navigator.pop(
      context,
      EmployeeFormResult(
        fullName: _name.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
        role: _role,
        isActive: _active,
        phone: _phone.text.trim(),
        gender: _gender,
        dateOfBirth: _birthDate,
        nationalId: _nationalId.text.trim(),
        address: _address.text.trim(),
        jobTitle: _jobTitle.text.trim(),
        startDate: _startDate,
        notes: _notes.text.trim(),
        avatarBytes: _avatarBytes,
        avatarExtension: _avatarExtension,
        removeAvatar: _removeAvatar,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final employeeCode = widget.member?.employeeCode ?? '';
    return Scaffold(
      appBar: AppBar(
        title: Text(_creating ? 'Register new employee' : 'Edit employee'),
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: _scrollController,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 920),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _FormHero(creating: _creating),
                          const SizedBox(height: 16),
                          _SectionCard(
                            icon: Icons.account_circle_outlined,
                            title: 'Profile photo',
                            subtitle: 'Shown on the employee profile and list',
                            child: _AvatarEditor(
                              name: _name.text,
                              bytes:
                                  _avatarBytes ??
                                  (_removeAvatar
                                      ? null
                                      : widget.member?.avatarBytes),
                              existingUrl: _removeAvatar
                                  ? null
                                  : widget.member?.avatarUrl,
                              hasAvatar:
                                  _avatarBytes != null ||
                                  (!_removeAvatar &&
                                      (widget.member?.avatarBytes != null ||
                                          widget.member?.avatarUrl != null ||
                                          (widget
                                                  .member
                                                  ?.avatarPath
                                                  ?.isNotEmpty ??
                                              false))),
                              onChoose: _chooseAvatar,
                              onRemove: _clearAvatar,
                            ),
                          ),
                          const SizedBox(height: 16),
                          _SectionCard(
                            icon: Icons.person_outline,
                            title: 'Personal information',
                            subtitle: 'Identity and contact details',
                            child: _ResponsiveFields(
                              children: [
                                _field(
                                  key: const ValueKey('employee-name'),
                                  controller: _name,
                                  label: 'Full name',
                                  icon: Icons.person_outline,
                                  capitalization: TextCapitalization.words,
                                  validator: (value) =>
                                      (value?.trim().length ?? 0) < 2
                                      ? 'Enter the employee full name'
                                      : null,
                                ),
                                _field(
                                  key: const ValueKey('employee-phone'),
                                  controller: _phone,
                                  label: 'Phone number',
                                  icon: Icons.phone_outlined,
                                  keyboard: TextInputType.phone,
                                  validator: (value) {
                                    final trimmed = (value ?? '').trim();
                                    final digits = trimmed.replaceAll(
                                      RegExp(r'\D'),
                                      '',
                                    );
                                    if (digits.length < 8) {
                                      return 'Enter a valid phone number';
                                    }
                                    if (trimmed.length > 32) {
                                      return 'Phone number must be 32 characters or fewer';
                                    }
                                    return null;
                                  },
                                ),
                                DropdownButtonFormField<String>(
                                  key: const ValueKey('employee-gender'),
                                  initialValue: _gender,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Gender',
                                    prefixIcon: Icon(Icons.wc_outlined),
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: 'female',
                                      child: Text('Female'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'male',
                                      child: Text('Male'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'other',
                                      child: Text('Other'),
                                    ),
                                  ],
                                  onChanged: (value) =>
                                      setState(() => _gender = value!),
                                ),
                                _DateField(
                                  key: const ValueKey('employee-birth-date'),
                                  label: 'Date of birth',
                                  value: _birthDate,
                                  icon: Icons.cake_outlined,
                                  onTap: _pickBirthDate,
                                ),
                                _field(
                                  controller: _nationalId,
                                  label: 'National ID (optional)',
                                  icon: Icons.credit_card_outlined,
                                  capitalization: TextCapitalization.characters,
                                  validator: (value) =>
                                      (value?.trim().length ?? 0) > 50
                                      ? 'National ID must be 50 characters or fewer'
                                      : null,
                                ),
                                _field(
                                  key: const ValueKey('employee-address'),
                                  controller: _address,
                                  label: 'Current address',
                                  icon: Icons.location_on_outlined,
                                  capitalization: TextCapitalization.sentences,
                                  validator: (value) {
                                    final length = value?.trim().length ?? 0;
                                    if (length < 4) {
                                      return 'Enter the current address';
                                    }
                                    if (length > 300) {
                                      return 'Address must be 300 characters or fewer';
                                    }
                                    return null;
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          _SectionCard(
                            icon: Icons.badge_outlined,
                            title: 'Employment details',
                            subtitle: 'Position, access level, and status',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _ResponsiveFields(
                                  children: [
                                    InputDecorator(
                                      key: const ValueKey('employee-code'),
                                      decoration: const InputDecoration(
                                        labelText: 'Employee ID',
                                        prefixIcon: Icon(Icons.tag_outlined),
                                      ),
                                      child: Text(
                                        _creating
                                            ? 'Assigned automatically on save'
                                            : employeeCode.isEmpty
                                            ? 'Unassigned'
                                            : employeeCode,
                                      ),
                                    ),
                                    _field(
                                      key: const ValueKey('employee-job-title'),
                                      controller: _jobTitle,
                                      label: 'Job title',
                                      hint: 'Example: Loan Officer',
                                      icon: Icons.work_outline,
                                      capitalization: TextCapitalization.words,
                                      validator: (value) {
                                        final length =
                                            value?.trim().length ?? 0;
                                        if (length < 2) {
                                          return 'Enter a job title';
                                        }
                                        if (length > 100) {
                                          return 'Job title must be 100 characters or fewer';
                                        }
                                        return null;
                                      },
                                    ),
                                    _DateField(
                                      label: 'Start date',
                                      value: _startDate,
                                      icon: Icons.event_outlined,
                                      onTap: _pickStartDate,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  'Access role',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 8),
                                SegmentedButton<StaffRole>(
                                  key: const ValueKey('employee-role'),
                                  segments: const [
                                    ButtonSegment(
                                      value: StaffRole.officer,
                                      icon: Icon(Icons.badge_outlined),
                                      label: Text('Officer'),
                                    ),
                                    ButtonSegment(
                                      value: StaffRole.manager,
                                      icon: Icon(
                                        Icons.admin_panel_settings_outlined,
                                      ),
                                      label: Text('Manager'),
                                    ),
                                  ],
                                  selected: {_role},
                                  onSelectionChanged: (value) =>
                                      setState(() => _role = value.first),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  _role == StaffRole.manager
                                      ? 'Managers can review loans and manage employees.'
                                      : 'Officers can register customers and manage assigned loans.',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: AppColors.muted),
                                ),
                                const SizedBox(height: 12),
                                SwitchListTile(
                                  key: const ValueKey('employee-active-status'),
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(
                                    _creating
                                        ? 'Activate account immediately'
                                        : 'Active account',
                                  ),
                                  subtitle: Text(
                                    _active
                                        ? 'Employee can sign in and work normally.'
                                        : 'Sign-in and account access are disabled.',
                                  ),
                                  value: _active,
                                  activeThumbColor: colors.primary,
                                  onChanged: (value) =>
                                      setState(() => _active = value),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          _SectionCard(
                            icon: Icons.lock_outline,
                            title: 'Account & security',
                            subtitle: _creating
                                ? 'Create the employee sign-in credentials'
                                : 'Update sign-in details or set a new password',
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _field(
                                  key: const ValueKey('employee-email'),
                                  controller: _email,
                                  label: 'Work email',
                                  icon: Icons.email_outlined,
                                  keyboard: TextInputType.emailAddress,
                                  autocorrect: false,
                                  validator: (value) =>
                                      _isValidEmail(value?.trim() ?? '')
                                      ? null
                                      : 'Enter a valid email address',
                                ),
                                const SizedBox(height: 12),
                                _ResponsiveFields(
                                  children: [
                                    TextFormField(
                                      key: const ValueKey('employee-password'),
                                      controller: _password,
                                      obscureText: !_showPassword,
                                      autocorrect: false,
                                      enableSuggestions: false,
                                      decoration: InputDecoration(
                                        labelText: _creating
                                            ? 'Temporary password'
                                            : 'New password (optional)',
                                        prefixIcon: const Icon(
                                          Icons.password_outlined,
                                        ),
                                        suffixIcon: IconButton(
                                          tooltip: _showPassword
                                              ? 'Hide password'
                                              : 'Show password',
                                          onPressed: () => setState(
                                            () =>
                                                _showPassword = !_showPassword,
                                          ),
                                          icon: Icon(
                                            _showPassword
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                          ),
                                        ),
                                      ),
                                      validator: (value) {
                                        if (!_creating &&
                                            (value == null || value.isEmpty)) {
                                          return null;
                                        }
                                        return (value?.length ?? 0) < 8
                                            ? 'Use at least 8 characters'
                                            : null;
                                      },
                                    ),
                                    TextFormField(
                                      key: const ValueKey(
                                        'employee-confirm-password',
                                      ),
                                      controller: _confirmPassword,
                                      obscureText: !_showConfirmPassword,
                                      autocorrect: false,
                                      enableSuggestions: false,
                                      decoration: InputDecoration(
                                        labelText: 'Confirm password',
                                        prefixIcon: const Icon(
                                          Icons.password_outlined,
                                        ),
                                        suffixIcon: IconButton(
                                          tooltip: _showConfirmPassword
                                              ? 'Hide password'
                                              : 'Show password',
                                          onPressed: () => setState(
                                            () => _showConfirmPassword =
                                                !_showConfirmPassword,
                                          ),
                                          icon: Icon(
                                            _showConfirmPassword
                                                ? Icons.visibility_off_outlined
                                                : Icons.visibility_outlined,
                                          ),
                                        ),
                                      ),
                                      validator: (value) {
                                        if (!_creating &&
                                            _password.text.isEmpty &&
                                            (value == null || value.isEmpty)) {
                                          return null;
                                        }
                                        return value != _password.text
                                            ? 'Passwords do not match'
                                            : null;
                                      },
                                    ),
                                  ],
                                ),
                                if (_password.text.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  _PasswordStrength(
                                    score: _passwordScore(_password.text),
                                  ),
                                ],
                                const SizedBox(height: 12),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: OutlinedButton.icon(
                                    onPressed: _generateAndCopyPassword,
                                    icon: const Icon(Icons.auto_awesome),
                                    label: const Text(
                                      'Generate secure password',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          _SectionCard(
                            icon: Icons.notes_outlined,
                            title: 'Additional notes',
                            subtitle: 'Optional internal information',
                            child: TextFormField(
                              controller: _notes,
                              minLines: 3,
                              maxLines: 5,
                              maxLength: 500,
                              textCapitalization: TextCapitalization.sentences,
                              validator: (value) =>
                                  (value?.trim().length ?? 0) > 500
                                  ? 'Notes must be 500 characters or fewer'
                                  : null,
                              decoration: const InputDecoration(
                                labelText: 'Notes',
                                alignLabelWithHint: true,
                                hintText:
                                    'Add onboarding, assignment, or contact notes',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              _BottomActions(
                creating: _creating,
                onCancel: () => Navigator.pop(context),
                onSave: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field({
    Key? key,
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    TextInputType? keyboard,
    TextCapitalization capitalization = TextCapitalization.none,
    bool autocorrect = true,
    String? Function(String?)? validator,
  }) => TextFormField(
    key: key,
    controller: controller,
    keyboardType: keyboard,
    textCapitalization: capitalization,
    autocorrect: autocorrect,
    textInputAction: TextInputAction.next,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
    ),
    validator: validator,
  );
}

class _FormHero extends StatelessWidget {
  const _FormHero({required this.creating});

  final bool creating;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: AppColors.navy,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.person_add_alt_1,
            color: Colors.white,
            size: 28,
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                creating ? 'New employee profile' : 'Update employee profile',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                creating
                    ? 'Complete the details below to create an account.'
                    : 'Review and update the employee information below.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.white.withValues(alpha: .78),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _AvatarEditor extends StatelessWidget {
  const _AvatarEditor({
    required this.name,
    required this.bytes,
    required this.existingUrl,
    required this.hasAvatar,
    required this.onChoose,
    required this.onRemove,
  });

  final String name;
  final Uint8List? bytes;
  final String? existingUrl;
  final bool hasAvatar;
  final VoidCallback onChoose;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ImageProvider? image = bytes != null
        ? MemoryImage(bytes!)
        : existingUrl != null
        ? NetworkImage(existingUrl!)
        : null;
    return Wrap(
      spacing: 20,
      runSpacing: 14,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        CircleAvatar(
          key: const ValueKey('employee-avatar-preview'),
          radius: 44,
          backgroundColor: AppColors.tealBackground,
          foregroundImage: image,
          onForegroundImageError: image == null ? null : (_, _) {},
          child: Text(
            name.trim().characters.firstOrNull?.toUpperCase() ?? '?',
            style: const TextStyle(
              color: AppColors.teal,
              fontSize: 28,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('choose-employee-avatar'),
              onPressed: onChoose,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(hasAvatar ? 'Change photo' : 'Add photo'),
            ),
            if (hasAvatar)
              TextButton.icon(
                onPressed: onRemove,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Remove'),
              ),
          ],
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.tealBackground,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: AppColors.teal, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      subtitle,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          child,
        ],
      ),
    ),
  );
}

class _ResponsiveFields extends StatelessWidget {
  const _ResponsiveFields({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 640) {
        return Column(
          children: [
            for (var index = 0; index < children.length; index++) ...[
              children[index],
              if (index != children.length - 1) const SizedBox(height: 12),
            ],
          ],
        );
      }
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final child in children)
            SizedBox(width: (constraints.maxWidth - 12) / 2, child: child),
        ],
      );
    },
  );
}

class _DateField extends StatelessWidget {
  const _DateField({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final DateTime value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        suffixIcon: const Icon(Icons.arrow_drop_down),
      ),
      child: Text(DateFormat('dd MMM yyyy').format(value)),
    ),
  );
}

class _PasswordStrength extends StatelessWidget {
  const _PasswordStrength({required this.score});

  final int score;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (score) {
      <= 1 => ('Weak', AppColors.danger),
      2 => ('Fair', AppColors.warning),
      3 => ('Good', AppColors.teal),
      _ => ('Strong', AppColors.success),
    };
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: score / 4,
              minHeight: 6,
              color: color,
              backgroundColor: AppColors.line,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _BottomActions extends StatelessWidget {
  const _BottomActions({
    required this.creating,
    required this.onCancel,
    required this.onSave,
  });

  final bool creating;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(top: BorderSide(color: AppColors.line)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Align(
              alignment: Alignment.centerRight,
              child: Wrap(
                alignment: WrapAlignment.end,
                spacing: 12,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: onCancel,
                    child: const Text('Cancel'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('save-employee'),
                    onPressed: onSave,
                    icon: Icon(creating ? Icons.person_add_alt_1 : Icons.save),
                    label: Text(creating ? 'Create employee' : 'Save changes'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
