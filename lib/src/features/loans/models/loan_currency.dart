enum LoanCurrency { usd, khr }

extension LoanCurrencyX on LoanCurrency {
  String get code => name.toUpperCase();
  int get decimals => this == LoanCurrency.usd ? 2 : 0;
}
