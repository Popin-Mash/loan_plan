import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../../controllers/locale_controller.dart';
import '../../../routes/app_routes.dart';
import '../../../services/auth_service.dart';
import '../../../services/error_messages.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/workflow.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _showPassword = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    if (Get.arguments case final StaffAccessException error) _error = error;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AuthService.instance.signIn(_email.text.trim(), _password.text);
      if (mounted) {
        TextInput.finishAutofillContext();
        Get.offAllNamed<void>(AppRoutes.home);
      }
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _authError(Object error) => friendlyAuthErrorMessage(error);

  void _clearError(String _) {
    if (_error != null) setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.navy,
              Color.lerp(AppColors.navy, Colors.black, 0.25) ?? AppColors.navy,
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // Top bar for language toggle
              if (Get.isRegistered<LocaleController>())
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                  child: Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: OutlinedButton.icon(
                      onPressed: _busy
                          ? null
                          : Get.find<LocaleController>().toggle,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(
                          color: Colors.white.withValues(alpha: 0.25),
                        ),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                      ),
                      icon: const Icon(Icons.language_rounded, size: 18),
                      label: Text(workflowText('ខ្មែរ', 'English')),
                    ),
                  ),
                ),

              // Centered Login Card
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Card(
                            elevation: 12,
                            shadowColor: Colors.black.withValues(alpha: 0.3),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 28,
                                vertical: 32,
                              ),
                              child: AutofillGroup(
                                onDisposeAction: AutofillContextAction.cancel,
                                child: Form(
                                  key: _form,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      // Brand Header
                                      Center(
                                        child: Container(
                                          padding: const EdgeInsets.all(14),
                                          decoration: BoxDecoration(
                                            color: AppColors.navy.withValues(
                                              alpha: 0.06,
                                            ),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const AppLogo(size: 64),
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Text(
                                        'Cash Loan',
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.headlineMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: -0.5,
                                            ),
                                      ),
                                      const SizedBox(height: 6),
                                      Center(
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.navy.withValues(
                                              alpha: 0.08,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                          ),
                                          child: Text(
                                            workflowText(
                                              'Staff sign-in',
                                              'ចូលប្រើសម្រាប់បុគ្គលិក',
                                            ),
                                            style: theme.textTheme.labelMedium
                                                ?.copyWith(
                                                  color: AppColors.muted,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 28),

                                      // Email Field
                                      TextFormField(
                                        controller: _email,
                                        enabled: !_busy,
                                        keyboardType:
                                            TextInputType.emailAddress,
                                        textInputAction: TextInputAction.next,
                                        autofillHints: const [
                                          AutofillHints.username,
                                        ],
                                        autocorrect: false,
                                        onChanged: _clearError,
                                        validator: (value) =>
                                            GetUtils.isEmail(
                                              value?.trim() ?? '',
                                            )
                                            ? null
                                            : workflowText(
                                                'Enter your email address.',
                                                'សូមបញ្ចូលអ៊ីមែលរបស់អ្នក។',
                                              ),
                                        decoration: InputDecoration(
                                          labelText: 'email'.tr,
                                          errorMaxLines: 3,
                                          prefixIcon: const Icon(
                                            Icons.email_outlined,
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 16),

                                      // Password Field
                                      TextFormField(
                                        controller: _password,
                                        enabled: !_busy,
                                        obscureText: !_showPassword,
                                        textInputAction: TextInputAction.done,
                                        autofillHints: const [
                                          AutofillHints.password,
                                        ],
                                        autocorrect: false,
                                        enableSuggestions: false,
                                        onChanged: _clearError,
                                        onFieldSubmitted: (_) => _submit(),
                                        validator: (value) =>
                                            value == null || value.isEmpty
                                            ? workflowText(
                                                'Enter your password.',
                                                'សូមបញ្ចូលពាក្យសម្ងាត់។',
                                              )
                                            : null,
                                        decoration: InputDecoration(
                                          labelText: 'password'.tr,
                                          errorMaxLines: 3,
                                          prefixIcon: const Icon(
                                            Icons.lock_outline,
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                          suffixIcon: IconButton(
                                            onPressed: _busy
                                                ? null
                                                : () => setState(
                                                    () => _showPassword =
                                                        !_showPassword,
                                                  ),
                                            tooltip: _showPassword
                                                ? workflowText(
                                                    'Hide password',
                                                    'លាក់ពាក្យសម្ងាត់',
                                                  )
                                                : workflowText(
                                                    'Show password',
                                                    'បង្ហាញពាក្យសម្ងាត់',
                                                  ),
                                            icon: Icon(
                                              _showPassword
                                                  ? Icons
                                                        .visibility_off_outlined
                                                  : Icons.visibility_outlined,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 20),

                                      // Error Banner
                                      if (_error case final error?) ...[
                                        Semantics(
                                          liveRegion: true,
                                          child: Container(
                                            padding: const EdgeInsets.all(12),
                                            decoration: BoxDecoration(
                                              color: AppColors.dangerBackground,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: AppColors.danger
                                                    .withValues(alpha: .3),
                                              ),
                                            ),
                                            child: Row(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Icon(
                                                  isNetworkError(error)
                                                      ? Icons.wifi_off_rounded
                                                      : Icons
                                                            .error_outline_rounded,
                                                  size: 20,
                                                  color: AppColors.danger,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    _authError(error),
                                                    style: TextStyle(
                                                      color: theme
                                                          .colorScheme
                                                          .error,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                      ],

                                      // Submit Button
                                      FilledButton(
                                        onPressed: _busy ? null : _submit,
                                        style: FilledButton.styleFrom(
                                          minimumSize: const Size.fromHeight(
                                            52,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                        ),
                                        child: _busy
                                            ? Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  const SizedBox(
                                                    width: 18,
                                                    height: 18,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                        ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Text(
                                                    workflowText(
                                                      'Signing in…',
                                                      'កំពុងចូលប្រើប្រាស់…',
                                                    ),
                                                  ),
                                                ],
                                              )
                                            : Text(
                                                'login'.tr,
                                                style: const TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            workflowText(
                              'Authorized staff only',
                              'សម្រាប់តែបុគ្គលិកដែលមានសិទ្ធិប៉ុណ្ណោះ',
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.white.withValues(alpha: 0.65),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
