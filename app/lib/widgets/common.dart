import 'package:flutter/material.dart';

import '../providers/loadable.dart';
import '../theme.dart';

/// A centred spinner with an optional label.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label = 'Loading...'});

  final String label;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 12),
            Text(label, style: const TextStyle(color: AppColors.muted)),
          ]),
        ),
      );
}

/// An icon, a title, a message and an optional button.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.color = AppColors.teal,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color color;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 56, color: color),
              const SizedBox(height: 12),
              Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, height: 1.4)),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 20),
                FilledButton(onPressed: onAction, child: Text(actionLabel!)),
              ],
            ]),
          ),
        ),
      );
}

/// A full-screen error with a retry button.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => EmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'Could not load this',
        message: message,
        actionLabel: onRetry == null ? null : 'Try again',
        onAction: onRetry,
        color: AppColors.danger,
      );
}

/// A coloured strip with an icon and text (notes, warnings, errors).
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.text,
    this.icon = Icons.info_outline,
    this.color = AppColors.teal,
    this.background = AppColors.tealLight,
  });

  const InfoBanner.warning({super.key, required this.text})
      : icon = Icons.warning_amber_rounded,
        color = const Color(0xFF7A5200),
        background = AppColors.amberLight;

  const InfoBanner.error({super.key, required this.text})
      : icon = Icons.error_outline,
        color = AppColors.danger,
        background = AppColors.dangerLight;

  final String text;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(10)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: color, height: 1.35))),
        ]),
      );
}

/// A white card with a title.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.child, this.trailing, this.icon});

  final String title;
  final Widget child;
  final Widget? trailing;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (icon != null) ...[Icon(icon, color: AppColors.teal, size: 20), const SizedBox(width: 8)],
              Expanded(
                child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
              ),
              ?trailing,
            ]),
            const SizedBox(height: 12),
            child,
          ]),
        ),
      );
}

/// A small card with a label and a big value.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.subtitle, this.icon, this.accent = false});

  final String label;
  final String value;
  final String? subtitle;
  final IconData? icon;
  final bool accent;

  @override
  Widget build(BuildContext context) => Card(
        color: accent ? AppColors.amberLight : Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              if (icon != null) ...[Icon(icon, size: 18, color: AppColors.muted), const SizedBox(width: 6)],
              Expanded(child: Text(label, style: const TextStyle(color: AppColors.muted))),
            ]),
            const SizedBox(height: 6),
            Text(value,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: AppColors.teal)),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
            ],
          ]),
        ),
      );
}

/// Shows loading, error or data for a [Loadable]. With old data and a new error,
/// it shows the data with an error banner above it.
class LoadableView<T> extends StatelessWidget {
  const LoadableView({super.key, required this.value, required this.builder, this.onRetry, this.loadingLabel});

  final Loadable<T> value;
  final Widget Function(BuildContext context, T data) builder;
  final VoidCallback? onRetry;
  final String? loadingLabel;

  @override
  Widget build(BuildContext context) {
    final data = value.data;
    if (data == null) {
      if (value.error != null) return ErrorView(message: value.error!, onRetry: onRetry);
      return LoadingView(label: loadingLabel ?? 'Loading...');
    }
    final content = builder(context, data);
    if (value.error == null) return content;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      InfoBanner.error(text: value.error!),
      const SizedBox(height: 12),
      content,
    ]);
  }
}

/// Wraps a screen's content: scrollable, pull-to-refresh, and not too wide on the web.
class ScreenBody extends StatelessWidget {
  const ScreenBody({super.key, required this.children, this.onRefresh, this.maxWidth = 900});

  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _spaced(children)),
          ),
        ),
      ],
    );
    return onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list);
  }

  static List<Widget> _spaced(List<Widget> items) => [
        for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(height: 12), items[i]],
      ];
}

/// Two or more tiles side by side on wide screens, stacked on narrow ones.
class ResponsiveRow extends StatelessWidget {
  const ResponsiveRow({super.key, required this.children, this.minChildWidth = 220});

  final List<Widget> children;
  final double minChildWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, constraints) {
        final perRow = (constraints.maxWidth / minChildWidth).floor().clamp(1, children.length);
        final width = (constraints.maxWidth - 12 * (perRow - 1)) / perRow;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [for (final child in children) SizedBox(width: width, child: child)],
        );
      });
}
