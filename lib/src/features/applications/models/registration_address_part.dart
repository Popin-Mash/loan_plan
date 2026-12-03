enum RegistrationAddressPart {
  group('Group', 'ក្រុម'),
  village('Village', 'ភូមិ'),
  commune('Commune / Sangkat', 'ឃុំ/សង្កាត់'),
  district('District / Khan', 'ស្រុក/ខណ្ឌ'),
  province('Province / Capital', 'ខេត្ត/រាជធានី');

  const RegistrationAddressPart(this.english, this.khmer);
  final String english;
  final String khmer;
}
