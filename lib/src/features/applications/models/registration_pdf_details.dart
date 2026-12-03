import 'dart:typed_data';

import 'registration_address.dart';
import 'registration_address_part.dart';
import 'registration_field.dart';

export 'registration_address.dart';
export 'registration_address_part.dart';
export 'registration_field.dart';

class RegistrationPdfDetails {
  const RegistrationPdfDetails({
    this.fields = const {},
    this.addresses = const {},
    this.sketch,
  });

  final Map<RegistrationField, String> fields;
  final Map<RegistrationAddress, Map<RegistrationAddressPart, String>>
  addresses;
  final Uint8List? sketch;

  static String composeAddress(Map<RegistrationAddressPart, String>? parts) {
    if (parts == null || parts.isEmpty) return '';
    return [
      for (final part in RegistrationAddressPart.values)
        if ((parts[part]?.trim() ?? '').isNotEmpty) parts[part]!.trim(),
    ].join(', ');
  }

  String composedAddress(RegistrationAddress type) =>
      composeAddress(addresses[type]);
}
