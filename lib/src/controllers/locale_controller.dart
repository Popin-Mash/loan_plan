import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocaleController extends GetxController {
  final current = const Locale('km', 'KH').obs;

  @override
  void onInit() {
    super.onInit();
    _restore();
  }

  Future<void> _restore() async {
    final code = (await SharedPreferences.getInstance()).getString('locale');
    if (code == 'en') current.value = const Locale('en', 'US');
  }

  Future<void> toggle() async {
    current.value = current.value.languageCode == 'km'
        ? const Locale('en', 'US')
        : const Locale('km', 'KH');
    Get.updateLocale(current.value);
    (await SharedPreferences.getInstance()).setString(
      'locale',
      current.value.languageCode,
    );
  }
}
