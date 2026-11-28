import 'package:flutter/material.dart';

import '../providers/loadable.dart';
import '../theme.dart';

// ---------------------------------------------------------------- brand

/// The WattWise logo: an amber bolt on a teal rounded square.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 36, this.showName = false});

  final double size;
  final bool showName;

  @override
  Widget build(BuildContext context) {
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.tealMid, AppColors.teal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: Icon(Icons.bolt_rounded, color: AppColors.amber, size: size * 0.68),
    );
    if (!showName) return mark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 10),
        Text(
          'WattWise',
          style: TextStyle(
            fontSize: size * 0.5,
            fontWeight: FontWeight.w800,
            color: AppColors.text,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}

/// An icon in a soft, tinted rounded square.
class IconBadge extends StatelessWidget {
  const IconBadge({super.key, required this.icon, this.color = AppColors.teal, this.background, this.size = 36});

  final IconData icon;
  final Color color;
  final Color? background;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: background ?? color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(size * 0.3),
    ),
    child: Icon(icon, color: color, size: size * 0.55),
  );
}

/// A small rounded label, for example "Connected" or "Slab 2".
class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.label, this.color = AppColors.teal, this.background, this.icon});

  final String label;
  final Color color;
  final Color? background;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: background ?? color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 14, color: color), const SizedBox(width: 5)],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------- states

/// A small spinner with a label (used inside cards and while the app starts).
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.label = 'Loading...'});

  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.6)),
          const SizedBox(height: 12),
          Text(label, style: const TextStyle(color: AppColors.muted)),
        ],
      ),
    ),
  );
}

/// A grey rounded block that gently pulses while content loads.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.height = 14, this.width, this.radius = 8});

  final double height;
  final double? width;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: 0.45, end: 1.0).animate(_controller),
    child: Container(
      height: widget.height,
      width: widget.width,
      decoration: BoxDecoration(color: AppColors.skeleton, borderRadius: BorderRadius.circular(widget.radius)),
    ),
  );
}

/// A few skeleton lines, used inside a card while its list loads.
class SkeletonLines extends StatelessWidget {
  const SkeletonLines({super.key, this.lines = 3});

  final int lines;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < lines; i++) ...[
        Row(
          children: [
            const Skeleton(height: 32, width: 32, radius: 10),
            const SizedBox(width: 12),
            Expanded(child: Skeleton(height: 14, width: i.isEven ? 220 : 160)),
          ],
        ),
        if (i < lines - 1) const SizedBox(height: 14),
      ],
    ],
  );
}

/// Placeholder cards for a whole screen while it loads.
class SkeletonScreen extends StatelessWidget {
  const SkeletonScreen({super.key});

  @override
  Widget build(BuildContext context) => ScreenBody(
    children: [
      ResponsiveRow(
        children: [
          for (var i = 0; i < 4; i++)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [Skeleton(width: 90), SizedBox(height: 14), Skeleton(height: 26, width: 130)],
                ),
              ),
            ),
        ],
      ),
      const Card(
        child: Padding(padding: EdgeInsets.all(18), child: Skeleton(height: 220)),
      ),
      const Card(
        child: Padding(padding: EdgeInsets.all(18), child: SkeletonLines()),
      ),
    ],
  );
}

/// An icon in a soft circle, a title, a message and an optional button.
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
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.10), shape: BoxShape.circle),
              child: Icon(icon, size: 40, color: color),
            ),
            const SizedBox(height: 20),
            Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted, height: 1.5),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 24),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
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
    icon: Icons.cloud_off_rounded,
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
    this.icon = Icons.info_outline_rounded,
    this.color = AppColors.teal,
    this.background = AppColors.tealLight,
  });

  const InfoBanner.warning({super.key, required this.text})
    : icon = Icons.warning_amber_rounded,
      color = AppColors.amberDark,
      background = AppColors.amberLight;

  const InfoBanner.error({super.key, required this.text})
    : icon = Icons.error_outline_rounded,
      color = AppColors.danger,
      background = AppColors.dangerLight;

  const InfoBanner.success({super.key, required this.text})
    : icon = Icons.check_circle_outline_rounded,
      color = AppColors.success,
      background = AppColors.successLight;

  final String text;
  final IconData icon;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(AppSizes.radiusSmall)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: color, height: 1.4, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------- cards

/// A white card with an icon badge, a title, an optional subtitle and trailing widget.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
    this.icon,
    this.padding = const EdgeInsets.all(18),
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? trailing;
  final IconData? icon;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[IconBadge(icon: icon!, size: 34), const SizedBox(width: 12)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(subtitle!, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                      ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    ),
  );
}

/// A metric card: icon badge, label, big value and an optional caption.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.label, required this.value, this.subtitle, this.icon, this.accent = false});

  final String label;
  final String value;
  final String? subtitle;
  final IconData? icon;
  final bool accent;

  @override
  Widget build(BuildContext context) => Card(
    color: accent ? AppColors.amberLight : AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSizes.radius),
      side: BorderSide(color: accent ? const Color(0xFFF2DFB0) : AppColors.border),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                IconBadge(
                  icon: icon!,
                  size: 30,
                  color: accent ? AppColors.amberDark : AppColors.teal,
                  background: accent ? Colors.white.withValues(alpha: 0.7) : null,
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w500, fontSize: 13),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                color: accent ? AppColors.amberDark : AppColors.text,
                fontFeatures: tabularFigures,
              ),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.35)),
          ],
        ],
      ),
    ),
  );
}

/// A label and a value on one line (used in detail lists).
class DetailRow extends StatelessWidget {
  const DetailRow({super.key, required this.label, required this.value, this.emphasis = false});

  final String label;
  final String value;
  final bool emphasis;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: AppColors.muted)),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontWeight: emphasis ? FontWeight.w800 : FontWeight.w600,
              color: emphasis ? AppColors.teal : AppColors.text,
              fontFeatures: tabularFigures,
            ),
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------- layout

/// Shows loading, error or data for a [Loadable]. With old data and a new error,
/// it shows the data with an error banner above it.
class LoadableView<T> extends StatelessWidget {
  const LoadableView({
    super.key,
    required this.value,
    required this.builder,
    this.onRetry,
    this.loadingLabel,
    this.skeleton,
  });

  final Loadable<T> value;
  final Widget Function(BuildContext context, T data) builder;
  final VoidCallback? onRetry;
  final String? loadingLabel;

  /// What to show while loading the first time (default: a few skeleton lines).
  final Widget? skeleton;

  @override
  Widget build(BuildContext context) {
    final data = value.data;
    if (data == null) {
      if (value.error != null) return ErrorView(message: value.error!, onRetry: onRetry);
      return skeleton ?? const SkeletonLines();
    }
    final content = builder(context, data);
    if (value.error == null) return content;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InfoBanner.error(text: value.error!),
        const SizedBox(height: 12),
        content,
      ],
    );
  }
}

/// Wraps a screen's content: scrollable, pull-to-refresh, and not too wide on the web.
class ScreenBody extends StatelessWidget {
  const ScreenBody({super.key, required this.children, this.onRefresh, this.maxWidth = AppSizes.contentMaxWidth});

  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(wide ? 28 : 16, wide ? 24 : 16, wide ? 28 : 16, 32),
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
    for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(height: AppSizes.gap), items[i]],
  ];
}

/// Tiles side by side on wide screens, two per row on phones, one on very small ones.
class ResponsiveRow extends StatelessWidget {
  const ResponsiveRow({super.key, required this.children, this.minChildWidth = 220, this.spacing = 12});

  final List<Widget> children;
  final double minChildWidth;
  final double spacing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final perRow = (constraints.maxWidth / minChildWidth).floor().clamp(1, children.length);
      final width = (constraints.maxWidth - spacing * (perRow - 1)) / perRow;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [for (final child in children) SizedBox(width: width, child: child)],
      );
    },
  );
}

/// A small uppercase heading between groups of cards.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            text.toUpperCase(),
            style: const TextStyle(
              color: AppColors.subtle,
              fontWeight: FontWeight.w700,
              fontSize: 12,
              letterSpacing: 0.8,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}
