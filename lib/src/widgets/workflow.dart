import 'dart:ui' show SemanticsRole;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

import '../controllers/home_controller.dart';
import '../controllers/locale_controller.dart';
import '../models/entities.dart';
import '../theme/app_theme.dart';
import 'common.dart';

String workflowText(String en, String km) =>
    Get.locale?.languageCode == 'km' ? km : en;

String workflowDate(DateTime date) =>
    DateFormat('dd MMM yyyy', 'en_US').format(date);

bool workflowDesktop(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  return width >= 920 &&
      width >= 680 * (MediaQuery.textScalerOf(context).scale(16) / 16);
}

class WorkflowScaffold extends StatelessWidget {
  const WorkflowScaffold({
    super.key,
    required this.section,
    required this.body,
    this.onSelect,
  });

  final int section;
  final Widget body;
  final ValueChanged<int>? onSelect;

  static const _order = [0, 2, 1, 5, 3, 4];
  static const _mobileOrder = [0, 2, 1, 3, 4];
  static const _labels = [
    'dashboard',
    'applications',
    'customers',
    'collections',
    'more',
  ];
  static const _mobileLabels = [
    'Home',
    'Loans',
    'Customers',
    'Collections',
    'More',
  ];
  static const _mobileLabelsKm = [
    'ទំព័រដើម',
    'ឥណទាន',
    'អតិថិជន',
    'ប្រមូលប្រាក់',
    'ច្រើនទៀត',
  ];
  static const _assets = ['home', 'loans', 'customers', 'collections', 'more'];
  static const _glyphs = [
    Icons.home_outlined,
    Icons.list_alt_outlined,
    Icons.person_outline,
    Icons.south_west,
    Icons.settings_outlined,
    Icons.check,
  ];

  void _select(BuildContext context, int index) {
    if (onSelect != null) {
      onSelect!(index);
      return;
    }
    final route = ModalRoute.of(context);
    if (route != null && route.popDisposition == RoutePopDisposition.doNotPop) {
      return;
    }
    final home = HomeController.ensure();
    final target =
        index == 5 && home.auth.currentUser.value?.role != StaffRole.manager
        ? 1
        : index;
    home.selectedTab.value = target;
    Get.until((route) => route.settings.name == '/home' || route.isFirst);
  }

  String _label(int index) => index == 5
      ? workflowText('Approvals', 'ការអនុម័ត')
      : index == 0 && Get.locale?.languageCode == 'km'
      ? 'ទំព័រដើម'
      : _labels[index].tr;

  Widget _side(BuildContext context, {bool desktop = false}) {
    final selected = section;
    final manager =
        Get.isRegistered<HomeController>() &&
        Get.find<HomeController>().auth.currentUser.value?.role ==
            StaffRole.manager;
    return ColoredBox(
      color: AppColors.navy,
      child: Semantics(
        key: desktop ? const ValueKey('desktop-navigation') : null,
        role: SemanticsRole.navigation,
        child: FocusTraversalGroup(
          child: ListView(
            primary: false,
            padding: const EdgeInsets.fromLTRB(14, 20, 14, 20),
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: AppLogo(size: 40),
              ),
              const SizedBox(height: 12),
              const Text(
                'Cash Loan',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                workflowText('LOAN OPERATIONS', 'ប្រតិបត្តិការឥណទាន'),
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
              const SizedBox(height: 36),
              for (final index in _order)
                if (index != 5 || manager)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Semantics(
                      selected: selected == index,
                      child: TextButton.icon(
                        onPressed: () {
                          if (!desktop) Scaffold.of(context).closeDrawer();
                          _select(context, index);
                        },
                        style:
                            TextButton.styleFrom(
                              alignment: AlignmentDirectional.centerStart,
                              foregroundColor: Colors.white,
                              backgroundColor: selected == index
                                  ? AppColors.teal
                                  : null,
                              minimumSize: const Size(48, 48),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              textStyle: TextStyle(
                                fontFamily: 'KantumruyPro',
                                fontSize: 13,
                                fontWeight: selected == index
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ).copyWith(
                              side: WidgetStateProperty.resolveWith(
                                (states) => BorderSide(
                                  color: states.contains(WidgetState.focused)
                                      ? Colors.white
                                      : Colors.transparent,
                                ),
                              ),
                            ),
                        icon: Icon(_glyphs[index], size: 15),
                        label: Text(
                          _label(index),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ),
              const SizedBox(height: 9),
              Text(
                workflowText('Loan workspace', 'ការគ្រប់គ្រងឥណទាន'),
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
              if (Get.isRegistered<HomeController>() &&
                  Get.find<HomeController>().auth.currentUser.value?.id
                          .startsWith('demo-') ==
                      true) ...[
                const SizedBox(height: 16),
                Text(
                  workflowText(
                    'DEMO WORKSPACE\nFictional records only',
                    'របៀបសាកល្បង\nទិន្នន័យគំរូប៉ុណ្ណោះ',
                  ),
                  style: const TextStyle(color: Colors.white, fontSize: 11),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _navIcon(int index, {bool active = false}) {
    final variant = active && index != 4 ? '_active' : '';
    return SvgPicture.asset(
      'assets/figma/${_assets[index]}$variant.svg',
      colorFilter: index == 4
          ? ColorFilter.mode(
              active ? AppColors.teal : AppColors.muted,
              BlendMode.srcIn,
            )
          : null,
      excludeFromSemantics: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final desktop = workflowDesktop(context);
    final width = MediaQuery.sizeOf(context).width;
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final drawer =
        !desktop && (width < (onSelect == null ? 380 : 340) || scale > 1.15);
    final tablet = !desktop && !drawer && width >= 680;
    final canPop = Navigator.canPop(context);
    final manager =
        Get.isRegistered<HomeController>() &&
        Get.find<HomeController>().auth.currentUser.value?.role ==
            StaffRole.manager;
    final tabletTabs = [
      for (final index in _order)
        if (index != 5 || manager) index,
    ];
    final mobileIndex = _mobileOrder.indexOf(section == 5 ? 1 : section);
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: desktop
          ? null
          : AppBar(
              automaticallyImplyLeading: drawer || canPop,
              leading: canPop ? const BackButton() : null,
              toolbarHeight: onSelect != null && !tablet ? 58 : 76,
              backgroundColor: AppColors.navy,
              foregroundColor: Colors.white,
              systemOverlayStyle: SystemUiOverlayStyle.light,
              title: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (width >= 160) ...[
                    const AppLogo(size: 30),
                    const SizedBox(width: 10),
                  ],
                  const Flexible(
                    child: Text(
                      'Cash Loan',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              // The window can be briefly resized to a sliver (e.g. while
              // returning from the camera or gallery after picking a profile
              // photo). Drop the locale toggle rather than overflowing.
              actions: width < 160
                  ? null
                  : const [_LocaleButton(light: true), SizedBox(width: 16)],
              bottom: tablet
                  ? PreferredSize(
                      preferredSize: const Size.fromHeight(58),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: Row(
                          children: [
                            for (final index in tabletTabs)
                              Expanded(
                                child: TextButton(
                                  onPressed: () => _select(context, index),
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    backgroundColor: section == index
                                        ? AppColors.teal
                                        : null,
                                    textStyle: const TextStyle(
                                      fontFamily: 'KantumruyPro',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  child: Text(
                                    _label(index),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    )
                  : null,
            ),
      drawer: drawer && !canPop
          ? Drawer(
              child: SafeArea(child: Builder(builder: _side)),
            )
          : null,
      body: SafeArea(
        top: desktop,
        bottom: desktop || drawer || tablet,
        child: Row(
          children: [
            if (desktop)
              SizedBox(width: 160, child: _side(context, desktop: true)),
            Expanded(
              key: const ValueKey('home-content'),
              child: Semantics(role: SemanticsRole.main, child: body),
            ),
          ],
        ),
      ),
      bottomNavigationBar: desktop || drawer || tablet
          ? null
          : NavigationBar(
              selectedIndex: mobileIndex < 0 ? 0 : mobileIndex,
              onDestinationSelected: (index) =>
                  _select(context, _mobileOrder[index]),
              destinations: [
                for (final index in _mobileOrder)
                  NavigationDestination(
                    icon: _navIcon(index),
                    selectedIcon: _navIcon(index, active: true),
                    label: workflowText(
                      _mobileLabels[index],
                      _mobileLabelsKm[index],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _LocaleButton extends StatelessWidget {
  const _LocaleButton({this.light = false});
  final bool light;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: Get.isRegistered<LocaleController>()
        ? Get.find<LocaleController>().toggle
        : null,
    style: TextButton.styleFrom(
      foregroundColor: light ? Colors.white : AppColors.ink,
      textStyle: const TextStyle(
        fontFamily: 'KantumruyPro',
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
    child: Text(light ? workflowText('ខ្មែរ', 'EN') : 'ខ្មែរ  |  EN'),
  );
}

class WorkflowHeader extends StatelessWidget {
  const WorkflowHeader({
    super.key,
    required this.title,
    required this.caption,
    this.subtitle,
    this.action,
  });
  final String title;
  final String caption;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final desktop = workflowDesktop(context);
    final user = Get.isRegistered<HomeController>()
        ? Get.find<HomeController>().auth.currentUser.value
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (desktop)
          Row(
            children: [
              if (Navigator.canPop(context)) ...[
                IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back, size: 20),
                ),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Text(
                  '${workflowText('Loan workspace', 'ការគ្រប់គ្រងឥណទាន')} / $caption',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ),
              const _LocaleButton(),
              if (user != null)
                Text(
                  user.role == StaffRole.manager
                      ? workflowText('Manager', 'អ្នកគ្រប់គ្រង')
                      : workflowText('Loan officer', 'មន្ត្រីឥណទាន'),
                  style: const TextStyle(fontSize: 13),
                ),
            ],
          ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  headingLevel: 1,
                  child: Text(
                    title,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontSize: desktop ? 30 : 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle ?? '$caption  •  ${workflowDate(DateTime.now())}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
            ?action,
          ],
        ),
      ],
    );
  }
}

class WorkflowPage extends StatelessWidget {
  const WorkflowPage({
    super.key,
    required this.section,
    required this.title,
    required this.caption,
    required this.children,
    this.subtitle,
    this.footer,
  });
  final int section;
  final String title;
  final String caption;
  final String? subtitle;
  final Widget? footer;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final desktop = workflowDesktop(context);
    final content = ListView(
      padding: EdgeInsets.fromLTRB(
        desktop ? 32 : 16,
        desktop ? 16 : 16,
        desktop ? 32 : 16,
        32,
      ),
      children: [
        WorkflowHeader(title: title, caption: caption, subtitle: subtitle),
        const SizedBox(height: 16),
        ...children,
      ],
    );
    return WorkflowScaffold(
      section: section,
      body: footer == null
          ? content
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: content),
                footer!,
              ],
            ),
    );
  }
}

class WorkflowPanel extends StatelessWidget {
  const WorkflowPanel({
    super.key,
    required this.child,
    this.color = Colors.white,
    this.padding = 20,
  });
  final Widget child;
  final Color color;
  final double padding;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(padding: EdgeInsets.all(padding), child: child),
  );
}

class WorkflowColumns extends StatelessWidget {
  const WorkflowColumns({
    super.key,
    required this.children,
    this.weights,
    this.breakpoint = 680,
  });
  final List<Widget> children;
  final List<int>? weights;
  final double breakpoint;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide =
          constraints.maxWidth >=
          breakpoint * (MediaQuery.textScalerOf(context).scale(16) / 16);
      return Flex(
        direction: wide ? Axis.horizontal : Axis.vertical,
        crossAxisAlignment: wide
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.stretch,
        children: [
          for (final (index, child) in children.indexed) ...[
            if (index > 0) const SizedBox(width: 12, height: 12),
            if (wide)
              Expanded(flex: weights?[index] ?? 1, child: child)
            else
              child,
          ],
        ],
      );
    },
  );
}

class WorkflowTable extends StatelessWidget {
  const WorkflowTable({
    super.key,
    required this.headers,
    required this.rows,
    this.onSelect,
    this.selectedIndex,
    this.onSort,
    this.minimumWidth = 520,
    this.rowHeight = 46,
  });
  final List<String> headers;
  final List<List<String>> rows;
  final ValueChanged<int>? onSelect;
  final int? selectedIndex;
  final VoidCallback? onSort;
  final double minimumWidth;
  final double rowHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
      final width = constraints.maxWidth
          .clamp(minimumWidth * scale, double.infinity)
          .toDouble();
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          width: width,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.line),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _row(headers, header: true),
              for (final (index, row) in rows.indexed)
                Material(
                  color: index == selectedIndex
                      ? AppColors.tealBackground
                      : Colors.white,
                  child: InkWell(
                    onTap: onSelect == null ? null : () => onSelect!(index),
                    child: _row(row),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _row(List<String> values, {bool header = false}) => Container(
    decoration: BoxDecoration(
      color: header ? AppColors.canvas : null,
      border: const Border(bottom: BorderSide(color: AppColors.line)),
    ),
    constraints: BoxConstraints(minHeight: header ? 43 : rowHeight),
    child: Row(
      children: [
        for (final (index, value) in values.indexed)
          Expanded(
            child: header && index == 0 && onSort != null
                ? TextButton(
                    onPressed: onSort,
                    style: TextButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: Text(
                      value,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.muted,
                      ),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: 13,
                        color: header ? AppColors.muted : AppColors.ink,
                        fontWeight: header ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ),
          ),
      ],
    ),
  );
}

class WorkflowButton extends StatelessWidget {
  const WorkflowButton(
    this.label, {
    super.key,
    this.onPressed,
    this.primary = false,
    this.color,
    this.width = 180,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final Color? color;
  final double width;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      minimumSize: Size(width, 48),
      backgroundColor: color ?? (primary ? AppColors.teal : Colors.white),
      foregroundColor: primary || color != null ? Colors.white : AppColors.ink,
      side: !primary && color == null
          ? const BorderSide(color: AppColors.line)
          : null,
    ),
    onPressed: onPressed,
    child: Text(label, textAlign: TextAlign.center),
  );
}
