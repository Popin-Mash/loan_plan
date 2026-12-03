import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'controllers/home_controller.dart';
import 'controllers/locale_controller.dart';
import 'routes/app_routes.dart';
import 'services/auth_service.dart';
import 'theme/app_theme.dart';
import 'translations/app_translations.dart';

class CashLoanApp extends StatelessWidget {
  const CashLoanApp({super.key});

  @override
  Widget build(BuildContext context) {
    final locale = Get.put(LocaleController(), permanent: true);
    final auth = Get.find<AuthService>();
    return Obx(
      () => GetMaterialApp(
        title: 'Cash Loan',
        debugShowCheckedModeBanner: false,
        translations: AppTranslations(),
        locale: locale.current.value,
        fallbackLocale: const Locale('en', 'US'),
        theme: AppTheme.light,
        initialBinding: BindingsBuilder(() {
          Get.lazyPut<HomeController>(HomeController.new, fenix: true);
        }),
        initialRoute: auth.hasSession ? AppRoutes.home : AppRoutes.login,
        getPages: AppRoutes.pages,
      ),
    );
  }
}
