import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../models/entities.dart';
import '../theme/app_theme.dart';

String money(double value, LoanCurrency currency) =>
    currency == LoanCurrency.usd
    ? '\$${NumberFormat('#,##0.00').format(value)}'
    : '${NumberFormat('#,##0').format(value)} ៛';

String explicitMoney(double value, LoanCurrency currency) =>
    '${currency.code} ${NumberFormat(currency == LoanCurrency.usd ? '#,##0.00' : '#,##0').format(value)}';

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 40});
  static const assetPath = 'assets/branding/cash_loan_logo.png';
  final double size;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.22),
    child: Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.cover,
      semanticLabel: 'Cash Loan logo',
    ),
  );
}

class CustomerPortrait extends StatelessWidget {
  const CustomerPortrait(this.customer, {super.key, required this.size});

  final CustomerEntity customer;
  final double size;

  @override
  Widget build(BuildContext context) {
    final photoUrl = customer.photoUrl;
    final photoAsset = customer.photoPath?.startsWith('asset:') == true
        ? customer.photoPath!.substring('asset:'.length)
        : null;
    final ImageProvider? image = customer.photoBytes != null
        ? MemoryImage(customer.photoBytes!)
        : photoUrl != null
        ? NetworkImage(photoUrl)
        : photoAsset != null
        ? AssetImage(photoAsset)
        : null;
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: AppColors.tealBackground,
        foregroundImage: image,
        onForegroundImageError: image == null ? null : (_, _) {},
        child: Text(
          customer.fullName.characters.firstOrNull ?? '?',
          style: const TextStyle(
            color: AppColors.teal,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class StaffPortrait extends StatelessWidget {
  const StaffPortrait(this.member, {super.key, required this.size});

  final StaffMemberEntity member;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = member.avatarUrl;
    final ImageProvider? image = member.avatarBytes != null
        ? MemoryImage(member.avatarBytes!)
        : url != null
        ? NetworkImage(url)
        : null;
    final activeColor = member.isActive ? AppColors.teal : AppColors.muted;
    return Semantics(
      image: image != null,
      label: '${member.fullName} profile photo',
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: member.isActive
            ? AppColors.tealBackground
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        foregroundImage: image,
        onForegroundImageError: image == null ? null : (_, _) {},
        child: Text(
          member.fullName.characters.firstOrNull?.toUpperCase() ?? '?',
          style: TextStyle(
            color: activeColor,
            fontWeight: FontWeight.w700,
            fontSize: size * .36,
          ),
        ),
      ),
    );
  }
}

String portfolioPhone(CustomerEntity customer, StaffUserEntity? staff) =>
    customer.phone;

String applicationStatusText(ApplicationStatus status) =>
    'application_status_${status.name}'.tr;

class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });

  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: 16,
    runSpacing: 12,
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            headingLevel: 1,
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.muted),
            ),
          ],
        ],
      ),
      ?action,
    ],
  );
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.color});
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: .11),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label
            .replaceAllMapped(
              RegExp(r'(?<=[a-z0-9])([A-Z])'),
              (m) => ' ${m[1]}',
            )
            .trim(),
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class AsyncBody extends StatelessWidget {
  const AsyncBody({
    super.key,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.child,
  });
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: AppColors.navy.withValues(alpha: .08),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.wifi_off_rounded,
                    size: 30,
                    color: AppColors.navy,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  error!,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: Text('retry'.tr),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return child;
  }
}
