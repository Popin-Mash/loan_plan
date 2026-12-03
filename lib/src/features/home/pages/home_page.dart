import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../controllers/home_controller.dart';
import '../../../controllers/locale_controller.dart';
import '../../../models/entities.dart';
import '../../../routes/app_routes.dart';
import '../../../services/auth_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/workflow.dart';
import '../../staff/pages/activity_log_page.dart';
import '../../applications/pages/application_review_page.dart';
import '../../applications/pages/applications_page.dart';
import '../../collections/pages/collections_page.dart';
import '../../customers/pages/customers_page.dart';
import 'dashboard_page.dart';
import '../../loans/pages/loan_products_page.dart';

class HomePage extends GetView<HomeController> {
  const HomePage({super.key});

  @override
  HomeController get controller => HomeController.ensure();

  @override
  Widget build(BuildContext context) => Obx(() {
    final tab = controller.selectedTab.value;
    final manager =
        controller.auth.currentUser.value?.role == StaffRole.manager;
    final selected = tab == 5 && !manager ? 1 : tab;
    final pages = [
      const DashboardPage(),
      const ApplicationsPage(),
      const CustomersPage(),
      const CollectionsPage(),
      const _MorePage(),
      if (manager) const ApplicationReviewPage(),
    ];
    final safeIndex = selected.clamp(0, pages.length - 1);
    return WorkflowScaffold(
      section: safeIndex,
      onSelect: (index) => controller.selectedTab.value = index,
      body: IndexedStack(index: safeIndex, children: pages),
    );
  });
}

class _MorePage extends StatefulWidget {
  const _MorePage();

  @override
  State<_MorePage> createState() => _MorePageState();
}

class _MorePageState extends State<_MorePage> {
  var _signingOut = false;

  Future<void> _signOut() async {
    if (_signingOut) return;
    setState(() => _signingOut = true);
    try {
      if (Get.isRegistered<HomeController>()) {
        Get.find<HomeController>().reset();
      }
      await AuthService.instance.signOut();
    } catch (_) {
      // Local user state is cleared in signOut()'s finally block.
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
    Get.offAllNamed<void>(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) => Obx(() {
    final staff = AuthService.instance.currentUser.value;
    final isManager = staff?.role == StaffRole.manager;
    final theme = Theme.of(context).textTheme;
    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: workflowDesktop(context) ? 32 : 16,
        vertical: 14,
      ),
      children: [
        Text('more'.tr, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 12),
        if (staff != null) ...[
          _MoreCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 25,
                      backgroundColor: AppColors.navy.withValues(alpha: .08),
                      foregroundColor: AppColors.navy,
                      child: Text(
                        staff.name
                                .trim()
                                .characters
                                .firstOrNull
                                ?.toUpperCase() ??
                            '•',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(staff.name, style: theme.titleMedium),
                          const SizedBox(height: 2),
                          Text(
                            staff.email,
                            style: theme.bodySmall?.copyWith(
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 6),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: AppColors.tealBackground,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              child: Text(
                                isManager
                                    ? workflowText('Manager', 'អ្នកគ្រប់គ្រង')
                                    : workflowText(
                                        'Loan officer',
                                        'មន្ត្រីឥណទាន',
                                      ),
                                style: theme.labelMedium?.copyWith(
                                  color: AppColors.teal,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        Text(
          workflowText('Management', 'ការគ្រប់គ្រងប្រព័ន្ធ'),
          style: theme.labelMedium,
        ),
        const SizedBox(height: 7),
        _MoreCard(
          children: [
            if (isManager)
              _MoreItem(
                icon: Icons.manage_accounts_outlined,
                title: workflowText(
                  'Employee management',
                  'ការគ្រប់គ្រងបុគ្គលិក',
                ),
                subtitle: workflowText(
                  'Add and manage staff accounts',
                  'បង្កើត និងគ្រប់គ្រងគណនីបុគ្គលិក',
                ),
                onTap: () => Get.toNamed<void>(AppRoutes.employees),
              ),
            _MoreItem(
              icon: Icons.settings_outlined,
              accent: AppColors.teal,
              title: workflowText('System settings', 'ការកំណត់ប្រព័ន្ធ'),
              subtitle: workflowText(
                'Language preferences',
                'កំណត់ភាសាកម្មវិធី',
              ),
              onTap: () => Get.to<void>(_SystemSettingsPage.new),
            ),
            _MoreItem(
              icon: Icons.category_outlined,
              accent: AppColors.warning,
              title: workflowText('Loan products', 'ប្រភេទកម្ចី'),
              subtitle: workflowText(
                'Repayment frequencies and example schedules',
                'ភាពញឹកញាប់នៃការបង់ និងកាលវិភាគគំរូ',
              ),
              onTap: () => Get.to<void>(LoanProductsPage.new),
            ),
            if (isManager)
              _MoreItem(
                icon: Icons.history,
                title: workflowText('Activity log', 'កំណត់ហេតុសកម្មភាព'),
                subtitle: workflowText(
                  'Review activity recorded by staff',
                  'មើលសកម្មភាពរបស់បុគ្គលិក',
                ),
                onTap: () => Get.to<void>(ActivityLogPage.new),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          workflowText('App preferences', 'ការកំណត់កម្មវិធី'),
          style: theme.labelMedium,
        ),
        const SizedBox(height: 7),
        const _MoreCard(children: [_LanguageItem()]),
        const SizedBox(height: 12),
        _MoreCard(
          children: [
            if (isManager)
              _MoreItem(
                icon: Icons.fact_check_outlined,
                title: workflowText('Approval review', 'អនុម័តពាក្យស្នើសុំ'),
                subtitle: workflowText(
                  'Review and disburse loan applications',
                  'ពិនិត្យ និងបញ្ចេញប្រាក់តាមពាក្យស្នើសុំ',
                ),
                onTap: () => HomeController.ensure().selectedTab.value = 5,
              ),
            _MoreItem(
              icon: Icons.logout,
              title: 'logout'.tr,
              onTap: _signingOut ? null : _signOut,
              trailing: _signingOut
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
            ),
          ],
        ),
      ],
    );
  });
}

class _MoreCard extends StatelessWidget {
  const _MoreCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: AppColors.line),
    ),
    child: Column(
      children: [
        for (final (index, child) in children.indexed) ...[
          if (index != 0) const Divider(height: 1),
          child,
        ],
      ],
    ),
  );
}

class _MoreItem extends StatelessWidget {
  const _MoreItem({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.accent = AppColors.navy,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Color accent;

  @override
  Widget build(BuildContext context) => ListTile(
    minVerticalPadding: 11,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14),
    leading: Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 19, color: accent),
    ),
    title: Text(
      title,
      style: Theme.of(
        context,
      ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
    ),
    subtitle: subtitle == null
        ? null
        : Text(
            subtitle!,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
          ),
    trailing: trailing ?? const Icon(Icons.chevron_right, size: 20),
    onTap: onTap,
  );
}

class _LanguageItem extends StatelessWidget {
  const _LanguageItem();

  @override
  Widget build(BuildContext context) => _MoreItem(
    icon: Icons.language,
    accent: AppColors.teal,
    title: 'language'.tr,
    subtitle: workflowText(
      'Current language: English',
      'ភាសាបច្ចុប្បន្ន៖ ខ្មែរ',
    ),
    trailing: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.navy.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(workflowText('ខ្មែរ', 'EN')),
      ),
    ),
    onTap: Get.find<LocaleController>().toggle,
  );
}

class _SystemSettingsPage extends StatelessWidget {
  const _SystemSettingsPage();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(workflowText('System settings', 'ការកំណត់ប្រព័ន្ធ')),
    ),
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: const _MoreCard(children: [_LanguageItem()]),
          ),
        ),
      ),
    ),
  );
}
