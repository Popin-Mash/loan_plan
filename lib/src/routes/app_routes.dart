import 'package:get/get.dart';

import '../controllers/home_controller.dart';
import '../models/entities.dart';
import '../features/applications/pages/application_form_page.dart';
import '../features/customers/pages/customer_loan_history_page.dart';
import '../features/staff/pages/employees_page.dart';
import '../features/home/pages/home_page.dart';
import '../features/loans/pages/loan_detail_page.dart';
import '../features/auth/pages/login_page.dart';
import '../features/customers/pages/map_picker_page.dart';

abstract final class AppRoutes {
  static const login = '/login';
  static const home = '/home';
  static const applicationForm = '/applications/new';
  static const borrowerForm = '/applications/new-borrower';
  static const customerLoanHistory = '/customers/loan-history';
  static const loanDetail = '/loans/detail';
  static const mapPicker = '/map-picker';
  static const employees = '/employees';

  static BindingsBuilder _homeBinding({bool refreshExisting = false}) =>
      BindingsBuilder(() {
        final alreadyRegistered = Get.isRegistered<HomeController>();
        final controller = HomeController.ensure();
        if (refreshExisting && alreadyRegistered && !controller.loading.value) {
          controller.load();
        }
      });

  static final pages = <GetPage<dynamic>>[
    GetPage(name: login, page: LoginPage.new),
    GetPage(
      name: home,
      page: HomePage.new,
      binding: _homeBinding(refreshExisting: true),
    ),
    GetPage(
      name: applicationForm,
      binding: _homeBinding(),
      page: () => ApplicationFormPage(
        existingCustomer: Get.arguments as CustomerEntity?,
        guided: Get.arguments == null,
      ),
    ),
    GetPage(
      name: borrowerForm,
      binding: _homeBinding(),
      page: () =>
          const ApplicationFormPage(startWithNewCustomer: true, guided: true),
    ),
    GetPage(
      name: customerLoanHistory,
      binding: _homeBinding(),
      page: () => Get.arguments is CustomerEntity
          ? CustomerLoanHistoryPage(customer: Get.arguments as CustomerEntity)
          : const HomePage(),
    ),
    GetPage(
      name: loanDetail,
      binding: _homeBinding(),
      page: LoanDetailPage.new,
    ),
    GetPage(name: mapPicker, page: MapPickerPage.new),
    GetPage(name: employees, page: EmployeesPage.new),
  ];
}
