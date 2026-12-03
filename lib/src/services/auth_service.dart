import 'package:get/get.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../models/entities.dart';

class StaffAccessException implements Exception {
  const StaffAccessException();
}

class AuthService extends GetxService {
  static AuthService get instance => Get.find<AuthService>();
  final currentUser = Rxn<StaffUserEntity>();

  SupabaseClient get _client => Supabase.instance.client;

  bool get hasSession =>
      AppConfig.hasSupabase && _client.auth.currentSession != null;

  Future<void> signIn(String email, String password) async {
    final response = await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    try {
      final user = response.user;
      if (user == null) throw const StaffAccessException();
      currentUser.value = await _readStaffProfile(user);
    } catch (_) {
      await _clearUnverifiedSession();
      rethrow;
    }
  }

  Future<void> restoreProfile() async {
    if (!AppConfig.hasSupabase) return;
    final user = _client.auth.currentUser;
    if (user == null) {
      if (hasSession) {
        await _clearUnverifiedSession();
      }
      throw const StaffAccessException();
    }
    try {
      currentUser.value = await _readStaffProfile(user);
    } on StaffAccessException {
      await _clearUnverifiedSession();
      rethrow;
    }
  }

  Future<StaffUserEntity> _readStaffProfile(User user) async {
    final row = await _client
        .from('staff_profiles')
        .select('full_name, role, is_active')
        .eq('id', user.id)
        .maybeSingle();
    if (row == null || row['is_active'] != true) {
      throw const StaffAccessException();
    }
    return StaffUserEntity(
      id: user.id,
      name: row['full_name'] as String,
      email: user.email ?? '',
      role: row['role'] == 'manager' ? StaffRole.manager : StaffRole.officer,
    );
  }

  Future<void> _clearUnverifiedSession() async {
    try {
      await signOut();
    } on Exception {
      // The SDK clears the local session before attempting remote revocation.
    }
  }

  Future<void> signOut() async {
    try {
      if (AppConfig.hasSupabase) await _client.auth.signOut();
    } finally {
      currentUser.value = null;
    }
  }
}
