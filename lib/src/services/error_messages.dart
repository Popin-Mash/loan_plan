import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/applications/models/loan_form_field_error.dart';
import '../widgets/workflow.dart';
import 'auth_service.dart';

/// Patterns that indicate a connectivity or transport-level disconnect rather
/// than an application-level validation failure.
final _networkPatterns = RegExp(
  r'socketexception|clientexception|failed host lookup|connection refused|'
  r'connection reset|connection closed|connection timed out|'
  r'network is unreachable|no route to host|software caused connection abort|'
  r'handshakeexception|tlsexception|httpexception|xmlhttprequest|'
  r'failed to fetch|err_internet_disconnected|broken pipe|'
  r'no address associated with hostname|nodename nor servname',
  caseSensitive: false,
);

/// Patterns that indicate raw URIs, stack internals, or SDK exception dumps
/// that must never be displayed directly to staff.
final _technicalLeakPatterns = RegExp(
  r'https?://|uri=|supabase\.co|statuscode:|postgrestexception|'
  r'authexception|authretryablefetchexception|storageexception|'
  r'functionexception|clientexception|socketexception|os error|'
  r'errno\s*=|stack trace|instance of\b',
  caseSensitive: false,
);

/// Returns true when [error] represents a network outage, timeout, or lost
/// connection to Supabase.
bool isNetworkError(Object error) {
  if (error is TimeoutException) return true;
  if (error is AuthRetryableFetchException) {
    final code = int.tryParse(error.statusCode ?? '');
    if (code != null && code >= 500) return false;
    return true;
  }
  if (error is FunctionException && error.status == 0) return true;
  final raw = error.toString();
  return _networkPatterns.hasMatch(raw);
}

bool _isServerStatus(int? code) => code != null && code >= 500 && code <= 599;

/// Returns true when [error] indicates a temporary backend outage.
bool isServerUnavailableError(Object error) {
  if (error is AuthException) {
    return _isServerStatus(int.tryParse(error.statusCode ?? ''));
  }
  if (error is FunctionException) {
    return _isServerStatus(error.status);
  }
  if (error is StorageException) {
    return _isServerStatus(int.tryParse(error.statusCode ?? ''));
  }
  if (error is PostgrestException) {
    // PostgREST usually supplies a SQLSTATE or PGRST code here. A bare HTTP
    // status is used only when the response has no structured error code.
    final code = error.code ?? '';
    return _isServerStatus(int.tryParse(code)) ||
        const {
          'PGRST000',
          'PGRST001',
          'PGRST002',
          'PGRST003',
          '57P03',
        }.contains(code) ||
        code.startsWith('08');
  }
  return false;
}

/// Simple localized error copy for offline / disconnected states.
String noInternetErrorMessage() => workflowText(
  'No internet connection. Check Wi-Fi or mobile data and try again.',
  'គ្មានការតភ្ជាប់អ៊ីនធឺណិត។ សូមពិនិត្យ Wi-Fi ឬទិន្នន័យចល័ត រួចព្យាយាមម្ដងទៀត។',
);

/// Simple localized error copy when the backend server cannot be reached.
String serverUnavailableErrorMessage() => workflowText(
  'Cannot reach the server right now. Please try again shortly.',
  'មិនអាចភ្ជាប់ទៅម៉ាស៊ីនមេបាននៅពេលនេះទេ។ សូមព្យាយាមម្ដងទៀតបន្តិចទៀត។',
);

/// Simple localized error copy for expired auth sessions.
String sessionExpiredErrorMessage() => workflowText(
  'Your session has expired. Please sign in again.',
  'សម័យប្រើប្រាស់បានផុតកំណត់។ សូមចូលប្រើប្រាស់ម្ដងទៀត។',
);

/// Formats sign-in errors into short, simple Khmer/English messages without
/// exposing raw URLs or transport details.
String friendlyAuthErrorMessage(Object error) {
  if (error is StaffAccessException) {
    return workflowText(
      'Staff access is unavailable for this account. Contact your manager.',
      'គណនីនេះមិនអាចចូលជាបុគ្គលិកបានទេ។ សូមទាក់ទងអ្នកគ្រប់គ្រង។',
    );
  }
  if (isServerUnavailableError(error)) {
    return workflowText(
      'The sign-in service is temporarily unavailable. Try again shortly.',
      'សេវាចូលប្រើប្រាស់មិនអាចប្រើបានបណ្ដោះអាសន្ន។ សូមសាកល្បងម្ដងទៀតបន្តិចទៀត។',
    );
  }
  if (isNetworkError(error)) {
    return noInternetErrorMessage();
  }
  if (error is AuthException) {
    final code = error.code?.toLowerCase();
    final message = error.message.toLowerCase();
    if (code == 'invalid_credentials' ||
        code == 'invalid_grant' ||
        message.contains('invalid login credentials') ||
        message.contains('invalid email or password')) {
      return workflowText(
        'Invalid email or password. Please try again.',
        'អ៊ីមែល ឬពាក្យសម្ងាត់មិនត្រឹមត្រូវ។ សូមព្យាយាមម្ដងទៀត។',
      );
    }
    if (code == 'email_not_confirmed') {
      return workflowText(
        'Confirm your email before signing in.',
        'សូមផ្ទៀងផ្ទាត់អ៊ីមែលរបស់អ្នក មុនពេលចូលប្រើប្រាស់។',
      );
    }
    if (error.statusCode == '429' || code == 'over_request_rate_limit') {
      return workflowText(
        'Too many attempts. Wait a moment and try again.',
        'អ្នកបានព្យាយាមច្រើនដង។ សូមរង់ចាំបន្តិច រួចសាកល្បងម្ដងទៀត។',
      );
    }
    if (code == 'user_banned') {
      return workflowText(
        'This account is disabled. Contact your manager.',
        'គណនីនេះត្រូវបានបិទ។ សូមទាក់ទងអ្នកគ្រប់គ្រង។',
      );
    }
  }
  return workflowText(
    'Invalid email or password, or unable to sign in. Please try again.',
    'អ៊ីមែល ឬពាក្យសម្ងាត់មិនត្រឹមត្រូវ ឬមិនអាចចូលប្រើបានទេ។ សូមព្យាយាមម្ដងទៀត។',
  );
}

/// Formats any runtime, network, or Supabase error into a simple, safe
/// Khmer/English message suitable for display in the UI.
String friendlyErrorMessage(
  Object error, {
  String? fallbackEn,
  String? fallbackKm,
}) {
  if (error is LoanFormFieldError) {
    return workflowText(
      'Check ${error.field.english} in the application details.',
      'សូមពិនិត្យ ${error.field.khmer} ក្នុងព័ត៌មានពាក្យស្នើសុំ។',
    );
  }
  if (error is StaffAccessException) {
    return workflowText(
      'Staff access is unavailable for this account. Contact your manager.',
      'គណនីនេះមិនអាចចូលជាបុគ្គលិកបានទេ។ សូមទាក់ទងអ្នកគ្រប់គ្រង។',
    );
  }
  if (isServerUnavailableError(error)) {
    return serverUnavailableErrorMessage();
  }
  if (isNetworkError(error)) {
    return noInternetErrorMessage();
  }
  if (error is AuthException) {
    final code = error.code?.toLowerCase();
    if (code == 'session_expired' ||
        code == 'refresh_token_not_found' ||
        code == 'invalid_refresh_token' ||
        error.statusCode == '401') {
      return sessionExpiredErrorMessage();
    }
    return friendlyAuthErrorMessage(error);
  }
  if (error is FunctionException) {
    if (error.status == 401) return sessionExpiredErrorMessage();
    final details = error.details;
    if (details is Map && details['error'] is String) {
      final clean = (details['error'] as String).trim();
      if (_isSafeUserMessage(clean)) return clean;
    }
    return serverUnavailableErrorMessage();
  }
  if (error is PostgrestException) {
    final code = error.code;
    final lower = error.message.toLowerCase();
    if (lower.contains('jwt expired') || code == 'PGRST301') {
      return sessionExpiredErrorMessage();
    }
    if (code == '42501' || lower.contains('row-level security')) {
      return workflowText(
        'You do not have permission to perform this action.',
        'អ្នកមិនមានសិទ្ធិអនុវត្តសកម្មភាពនេះទេ។',
      );
    }
    if (code == '42883' || code == 'PGRST202') {
      return workflowText(
        'The server is missing a feature required for this action. Contact your administrator.',
        'ម៉ាស៊ីនមេខ្វះមុខងារសម្រាប់សកម្មភាពនេះ។ សូមទាក់ទងអ្នកគ្រប់គ្រងប្រព័ន្ធ។',
      );
    }
    if (code == 'P0001' && _isSafeUserMessage(error.message.trim())) {
      return error.message.trim();
    }
  }
  if (error is StateError) {
    final clean = error.message.trim();
    if (_isSafeUserMessage(clean)) return clean;
  }
  return workflowText(
    fallbackEn ?? 'Something went wrong. Please try again.',
    fallbackKm ?? 'មានបញ្ហាកើតឡើង។ សូមព្យាយាមម្ដងទៀត។',
  );
}

bool _isSafeUserMessage(String message) =>
    message.isNotEmpty &&
    message.length <= 220 &&
    !_technicalLeakPatterns.hasMatch(message) &&
    !_networkPatterns.hasMatch(message);
