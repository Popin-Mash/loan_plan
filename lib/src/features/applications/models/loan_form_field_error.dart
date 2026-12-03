import 'registration_field.dart';

class LoanFormFieldError implements Exception {
  const LoanFormFieldError(this.field);

  final RegistrationField field;
}
