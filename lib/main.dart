import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:get/get.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'src/app.dart';
import 'src/config/app_config.dart';
import 'src/data/loan_repository.dart';
import 'src/data/staff_repository.dart';
import 'src/data/supabase_loan_repository.dart';
import 'src/data/supabase_staff_repository.dart';
import 'src/services/auth_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = true;
  await dotenv.load(fileName: '.env', isOptional: true);

  if (!AppConfig.hasSupabase) {
    runApp(const _InvalidDatabaseConfiguration());
    return;
  }

  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    publishableKey: AppConfig.supabasePublishableKey,
  );

  Get.put(AuthService(), permanent: true);
  Get.put<LoanRepository>(SupabaseLoanRepository(), permanent: true);
  Get.put<StaffRepository>(SupabaseStaffRepository(), permanent: true);
  runApp(const LoanPlanApp());
}

class _InvalidDatabaseConfiguration extends StatelessWidget {
  const _InvalidDatabaseConfiguration();

  @override
  Widget build(BuildContext context) => const MaterialApp(
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Database configuration is incomplete.\n'
              'Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY in .env, '
              'or pass a configuration file with --dart-define-from-file.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ),
  );
}
