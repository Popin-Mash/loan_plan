import 'package:get/get.dart';

import '../controllers/home_controller.dart';
import '../pages/application_form_page.dart';
import '../pages/customer_loan_history_page.dart';
import '../pages/employees_page.dart';
import '../pages/home_page.dart';
import '../pages/loan_detail_page.dart';
import '../pages/login_page.dart';
import '../pages/map_picker_page.dart';
import '../models/entities.dart';

abstract final class AppRoutes {
  static const login = '/login';
  static const home = '/home';
  static const applicationForm = '/applications/new';
  static const borrowerForm = '/applications/new-borrower';
  static const customerLoanHistory = '/customers/loan-history';
  static const loanDetail = '/loans/detail';
  static const mapPicker = '/map-picker';
  static const employees = '/employees';

  static final pages = <GetPage<dynamic>>[
    GetPage(name: login, page: LoginPage.new),
    GetPage(
      name: home,
      page: HomePage.new,
      binding: BindingsBuilder(() {
        Get.put(HomeController());
      }),
    ),
    GetPage(
      name: applicationForm,
      page: () => ApplicationFormPage(
        existingCustomer: Get.arguments as CustomerEntity?,
        guided: Get.arguments == null,
      ),
    ),
    GetPage(
      name: borrowerForm,
      page: () =>
          const ApplicationFormPage(startWithNewCustomer: true, guided: true),
    ),
    GetPage(
      name: customerLoanHistory,
      page: () =>
          CustomerLoanHistoryPage(customer: Get.arguments as CustomerEntity),
    ),
    GetPage(name: loanDetail, page: LoanDetailPage.new),
    GetPage(name: mapPicker, page: MapPickerPage.new),
    GetPage(name: employees, page: EmployeesPage.new),
  ];
}
