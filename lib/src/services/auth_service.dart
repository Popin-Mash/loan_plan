import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../models/entities.dart';

class AuthService extends GetxService {
  static AuthService get instance => Get.find<AuthService>();
  final currentUser = Rxn<StaffUserEntity>();

  bool get hasSession => Supabase.instance.client.auth.currentSession != null;

  Future<void> signIn(String email, String password) async {
    final response = await Supabase.instance.client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    final user = response.user;
    if (user == null) throw StateError('Authentication did not return a user.');
    final row = await Supabase.instance.client
        .from('staff_profiles')
        .select()
        .eq('id', user.id)
        .single();
    if (row['is_active'] != true) {
      await Supabase.instance.client.auth.signOut();
      throw StateError('This staff account is inactive.');
    }
    currentUser.value = StaffUserEntity(
      id: user.id,
      name: row['full_name'] as String,
      email: email,
      role: row['role'] == 'manager' ? StaffRole.manager : StaffRole.officer,
    );
  }

  Future<void> restoreProfile() async {
    if (!AppConfig.hasSupabase ||
        Supabase.instance.client.auth.currentUser == null) {
      return;
    }
    final user = Supabase.instance.client.auth.currentUser!;
    final row = await Supabase.instance.client
        .from('staff_profiles')
        .select()
        .eq('id', user.id)
        .single();
    if (row['is_active'] != true) {
      await Supabase.instance.client.auth.signOut();
      currentUser.value = null;
      throw StateError('This staff account is inactive.');
    }
    currentUser.value = StaffUserEntity(
      id: user.id,
      name: row['full_name'] as String,
      email: user.email ?? '',
      role: row['role'] == 'manager' ? StaffRole.manager : StaffRole.officer,
    );
  }

  Future<void> signOut() async {
    if (AppConfig.hasSupabase) await Supabase.instance.client.auth.signOut();
    currentUser.value = null;
  }
}
