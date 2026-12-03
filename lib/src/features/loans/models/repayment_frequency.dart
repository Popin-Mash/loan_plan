enum RepaymentFrequency { daily, weekly, monthly }

extension RepaymentFrequencyX on RepaymentFrequency {
  String get label => switch (this) {
    RepaymentFrequency.daily => 'Daily · ប្រចាំថ្ងៃ',
    RepaymentFrequency.weekly => 'Weekly · ប្រចាំសប្ដាហ៍',
    RepaymentFrequency.monthly => 'Monthly · ប្រចាំខែ',
  };
}
