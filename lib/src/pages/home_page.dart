import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/home_controller.dart';
import '../controllers/locale_controller.dart';
import '../models/entities.dart';
import '../routes/app_routes.dart';
import '../services/auth_service.dart';
import '../widgets/workflow.dart';
import 'application_review_page.dart';
import 'applications_page.dart';
import 'collections_page.dart';
import 'customers_page.dart';
import 'dashboard_page.dart';

class HomePage extends GetView<HomeController> {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final manager =
        controller.auth.currentUser.value?.role == StaffRole.manager;
    final tab = controller.selectedTab.value;
    final selected = tab == 5 && !manager ? 1 : tab;
    final pages = [
      const DashboardPage(),
      const ApplicationsPage(),
      const CustomersPage(),
      const CollectionsPage(),
      const _MorePage(),
      if (manager) const ApplicationReviewPage(),
    ];
    return WorkflowScaffold(
      section: selected,
      onSelect: (index) => controller.selectedTab.value = index,
      body: IndexedStack(
        index: selected,
        children: [
          for (final (index, page) in pages.indexed)
            ExcludeFocus(excluding: index != selected, child: page),
        ],
      ),
    );
  });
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
