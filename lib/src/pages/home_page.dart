import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';

import '../controllers/home_controller.dart';
import '../controllers/locale_controller.dart';
import '../routes/app_routes.dart';
import '../services/auth_service.dart';
import '../models/entities.dart';
import '../theme/app_theme.dart';
import 'applications_page.dart';
import 'collections_page.dart';
import 'customers_page.dart';
import 'dashboard_page.dart';

class HomePage extends GetView<HomeController> {
  const HomePage({super.key});

  static const _destinations = [
    ('dashboard', Icons.home_outlined, Icons.home),
    ('applications', Icons.article_outlined, Icons.article),
    ('customers', Icons.people_outline, Icons.people),
    ('collections', Icons.calendar_month_outlined, Icons.calendar_month),
    ('more', Icons.more_horiz, Icons.more_horiz),
  ];
  static const _navigationOrder = [0, 2, 1, 3, 4];
  static const _mobileLabels = [
    'Home',
    'Loans',
    'Customers',
    'Collections',
    'More',
  ];
  static const _mobileIcons = [
    'home',
    'loans',
    'customers',
    'collections',
    'more',
  ];

  @override
  Widget build(BuildContext context) {
    const pages = [
      DashboardPage(),
      ApplicationsPage(),
      CustomersPage(),
      CollectionsPage(),
      _MorePage(),
    ];
    final colors = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final desktop = width >= 920 && width >= 680 * textScale;
    final useDrawer = !desktop && (width < 380 || textScale > 1.15);
    final focusOverlay = WidgetStateProperty.resolveWith<Color?>(
      (states) => states.contains(WidgetState.focused)
          ? colors.primary.withValues(alpha: .23)
          : null,
    );
    return Obx(() {
      final selected = controller.selectedTab.value;
      void select(int index) => controller.selectedTab.value = index;

      return Semantics(
        localeForSubtree: Get.locale,
        child: Scaffold(
          backgroundColor: colors.surfaceContainerLowest,
          appBar: desktop
              ? null
              : AppBar(
                  toolbarHeight: 76,
                  backgroundColor: AppColors.navy,
                  foregroundColor: Colors.white,
                  systemOverlayStyle: SystemUiOverlayStyle.light,
                  title: const Text(
                    'កម្ចី / LOAN PLAN',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                  excludeHeaderSemantics: true,
                  actions: [
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        minimumSize: const Size(60, 48),
                      ).copyWith(overlayColor: focusOverlay),
                      onPressed: Get.find<LocaleController>().toggle,
                      child: Text(
                        Get.locale?.languageCode == 'km' ? 'EN' : 'ខ្មែរ',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: 16),
                  ],
                ),
          drawer: useDrawer
              ? Builder(
                  builder: (context) => Drawer(
                    child: SafeArea(
                      child: _SectionNavigation(
                        selected: selected,
                        dark: true,
                        onSelected: (index) {
                          Scaffold.of(context).closeDrawer();
                          select(index);
                        },
                      ),
                    ),
                  ),
                )
              : null,
          body: SafeArea(
            top: desktop,
            bottom: desktop || useDrawer,
            child: Row(
              children: [
                if (desktop) ...[
                  ColoredBox(
                    color: AppColors.navy,
                    child: SizedBox(
                      width: 220,
                      child: _SectionNavigation(
                        key: const ValueKey('desktop-navigation'),
                        selected: selected,
                        dark: true,
                        onSelected: select,
                      ),
                    ),
                  ),
                ],
                Expanded(
                  key: const ValueKey('home-content'),
                  child: Semantics(
                    role: SemanticsRole.main,
                    container: true,
                    explicitChildNodes: true,
                    child: Column(
                      children: [
                        if (desktop)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(32, 12, 24, 0),
                            child: Row(
                              children: [
                                Expanded(child: Text('workspace'.tr)),
                                TextButton(
                                  onPressed:
                                      Get.find<LocaleController>().toggle,
                                  child: Text(
                                    Get.locale?.languageCode == 'km'
                                        ? 'EN'
                                        : 'ខ្មែរ',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Expanded(
                          child: IndexedStack(
                            index: selected,
                            children: [
                              for (var index = 0; index < pages.length; index++)
                                ExcludeFocus(
                                  excluding: index != selected,
                                  child: pages[index],
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: desktop || useDrawer
              ? null
              : Semantics(
                  role: SemanticsRole.navigation,
                  container: true,
                  explicitChildNodes: true,
                  child: NavigationBar(
                    selectedIndex: _navigationOrder.indexOf(selected),
                    overlayColor: focusOverlay,
                    onDestinationSelected: (index) =>
                        select(_navigationOrder[index]),
                    destinations: [
                      for (final index in _navigationOrder)
                        NavigationDestination(
                          icon: _navIcon(index),
                          selectedIcon: _navIcon(index, active: true),
                          label: _mobileLabels[index],
                        ),
                    ],
                  ),
                ),
        ),
      );
    });
  }

  static Widget _navIcon(int index, {bool active = false}) {
    final variant = active && index != 4 ? '_active' : '';
    return SvgPicture.asset(
      'assets/figma/${_mobileIcons[index]}$variant.svg',
      width: 24,
      height: 24,
      excludeFromSemantics: true,
    );
  }
}

class _SectionNavigation extends StatelessWidget {
  const _SectionNavigation({
    super.key,
    required this.selected,
    required this.onSelected,
    this.dark = false,
  });

  final int selected;
  final ValueChanged<int> onSelected;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      role: SemanticsRole.navigation,
      container: true,
      explicitChildNodes: true,
      child: ColoredBox(
        color: dark ? AppColors.navy : colors.surface,
        child: FocusTraversalGroup(
          child: ListView(
            primary: false,
            padding: const EdgeInsets.all(24),
            children: [
              if (dark) ...[
                const Text(
                  'កម្ចី / LOAN PLAN',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'MICROFINANCE',
                  style: TextStyle(color: Colors.white70, fontSize: 10),
                ),
                const SizedBox(height: 28),
              ],
              for (final index in HomePage._navigationOrder)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Semantics(
                    selected: selected == index,
                    child: TextButton.icon(
                      onPressed: () => onSelected(index),
                      style:
                          TextButton.styleFrom(
                            alignment: AlignmentDirectional.centerStart,
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            foregroundColor: dark
                                ? Colors.white
                                : selected == index
                                ? colors.onPrimaryContainer
                                : colors.onSurface,
                            backgroundColor: selected == index
                                ? dark
                                      ? AppColors.teal
                                      : colors.primaryContainer
                                : null,
                          ).copyWith(
                            side: WidgetStateProperty.resolveWith(
                              (states) => BorderSide(
                                width: 2,
                                color: states.contains(WidgetState.focused)
                                    ? colors.primary
                                    : Colors.transparent,
                              ),
                            ),
                          ),
                      icon: Icon(HomePage._destinations[index].$2),
                      label: Text(HomePage._destinations[index].$1.tr),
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

class _MorePage extends StatelessWidget {
  const _MorePage();

  @override
  Widget build(BuildContext context) => Obx(() {
    final isManager =
        AuthService.instance.currentUser.value?.role == StaffRole.manager;
    return ListView(
      padding: EdgeInsets.all(
        MediaQuery.sizeOf(context).width >= 920 ? 32 : 16,
      ),
      children: [
        Text('more'.tr, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              if (isManager) ...[
                ListTile(
                  leading: const Icon(Icons.manage_accounts_outlined),
                  title: const Text('Employee management'),
                  subtitle: const Text(
                    'Create, edit, change roles, or remove staff',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Get.toNamed<void>(AppRoutes.employees),
                ),
                const Divider(height: 1),
              ],
              ListTile(
                leading: const Icon(Icons.language),
                title: Text('language'.tr),
                trailing: Text(
                  Get.locale?.languageCode == 'km' ? 'EN' : 'ខ្មែរ',
                ),
                onTap: Get.find<LocaleController>().toggle,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.logout),
                title: Text('logout'.tr),
                onTap: () async {
                  await AuthService.instance.signOut();
                  Get.offAllNamed(AppRoutes.login);
                },
              ),
            ],
          ),
        ),
      ],
    );
  });
}
