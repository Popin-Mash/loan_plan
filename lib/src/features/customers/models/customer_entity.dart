import 'dart:typed_data';

class CustomerEntity {
  CustomerEntity({
    required this.id,
    required this.fullName,
    required this.gender,
    required this.dateOfBirth,
    required this.placeOfBirth,
    required this.address,
    required this.phone,
    required this.latitude,
    required this.longitude,
    required this.officerId,
    this.photoPath,
    this.photoUrl,
    this.photoBytes,
  });

  final String id;
  final String fullName;
  final String gender;
  final DateTime dateOfBirth;
  final String placeOfBirth;
  final String address;
  final String phone;
  final double latitude;
  final double longitude;
  final String officerId;
  final String? photoPath;
  final String? photoUrl;
  final Uint8List? photoBytes;

  int ageOn(DateTime date) {
    var value = date.year - dateOfBirth.year;
    if (date.month < dateOfBirth.month ||
        (date.month == dateOfBirth.month && date.day < dateOfBirth.day)) {
      value--;
    }
    return value;
  }
}
