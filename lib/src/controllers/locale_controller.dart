import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocaleController extends GetxController {
  final current = const Locale('km', 'KH').obs;
  var _userToggled = false;

  @override
  void onInit() {
    super.onInit();
    _restore();
  }

  Future<void> _restore() async {
    final code = (await SharedPreferences.getInstance()).getString('locale');
    if (_userToggled) return;
    if (code == 'en') {
      const english = Locale('en', 'US');
      current.value = english;
      _applyLocale(english);
    }
  }

  Future<void> toggle() async {
    _userToggled = true;
    final next = current.value.languageCode == 'km'
        ? const Locale('en', 'US')
        : const Locale('km', 'KH');
    current.value = next;
    _applyLocale(next);
    (await SharedPreferences.getInstance()).setString(
      'locale',
      next.languageCode,
    );
  }

  void _applyLocale(Locale locale) {
    Get.locale = locale;
    final binding = WidgetsBinding.instance;
    if (binding.rootElement == null) return;
    void rebuildTree() {
      final root = binding.rootElement;
      if (current.value != locale || root == null) return;
      Get.appUpdate();
      void mark(Element element) {
        element.markNeedsBuild();
        element.visitChildren(mark);
      }

      mark(root);
    }

    if (binding.schedulerPhase == SchedulerPhase.idle) {
      rebuildTree();
    } else {
      binding.addPostFrameCallback((_) => rebuildTree());
      binding.ensureVisualUpdate();
    }
  }
}
