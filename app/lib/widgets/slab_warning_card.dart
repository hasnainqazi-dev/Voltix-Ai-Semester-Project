import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';
import 'common.dart';

/// Expected slab at month end (from the forecast), a meter towards the next slab,
/// and the classifier's answer as a smaller second opinion.
class SlabWarningCard extends StatelessWidget {
  const SlabWarningCard({super.key, required this.warning});

  /// Below this many units to the next slab, the card turns amber.
  static const closeToNextSlab = 20.0;

  final SlabWarning warning;

  @override
  Widget build(BuildContext context) {
    final left = warning.unitsToNextSlab;
    final close = left != null && left <= closeToNextSlab;
    final opinion = warning.secondOpinion;

    final StatusPill status;
    if (warning.inLastSlab) {
      status = const StatusPill(label: 'Highest slab', color: AppColors.danger, icon: Icons.priority_high_rounded);
    } else if (warning.atSlabLimit) {
      status = const StatusPill(label: 'On the limit', color: AppColors.amberDark, icon: Icons.warning_amber_rounded);
    } else if (close) {
      status = const StatusPill(
        label: 'Close to next slab',
        color: AppColors.amberDark,
        icon: Icons.warning_amber_rounded,
      );
    } else {
      status = const StatusPill(label: 'On track', color: AppColors.success, icon: Icons.check_rounded);
    }

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSizes.radius),
        side: BorderSide(color: close || warning.inLastSlab ? const Color(0xFFF0D9A4) : AppColors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconBadge(
                  icon: close ? Icons.warning_amber_rounded : Icons.speed_rounded,
                  size: 34,
                  color: close ? AppColors.amberDark : AppColors.teal,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Slab warning',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                status,
              ],
            ),
            const SizedBox(height: 16),
            const Text('Expected slab at month end', style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 2),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 10,
              children: [
                Text(
                  'Slab ${warning.slab}',
                  style: Theme.of(context).textTheme.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w800, color: AppColors.teal),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Text(
                    'Rs ${warning.slabRate.toStringAsFixed(2)} per unit',
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ),
              ],
            ),
            if (!warning.inLastSlab && left != null) ...[
              const SizedBox(height: 14),
              _SlabMeter(
                soFar: warning.unitsSoFar,
                projected: warning.projectedTotal,
                limit: warning.projectedTotal + left,
                nextSlab: warning.nextSlab,
                warn: close,
              ),
            ],
            const SizedBox(height: 10),
            DetailRow(label: 'Projected units', value: Format.units(warning.projectedTotal)),
            DetailRow(label: 'Projected bill', value: Format.rupees(warning.projectedBill), emphasis: true),
            if (warning.inLastSlab)
              const DetailRow(label: 'Next slab', value: 'Already in the highest slab')
            else ...[
              DetailRow(label: 'Units to next slab', value: Format.units(left)),
              DetailRow(
                label: 'Next slab rate',
                value: 'Slab ${warning.nextSlab}: Rs ${warning.nextSlabRate?.toStringAsFixed(2) ?? '-'} per unit',
              ),
            ],
            if (warning.atSlabLimit) ...[
              const SizedBox(height: 8),
              const InfoBanner.warning(
                text: 'You are exactly on the slab limit: the next unit is billed at the next slab rate.',
              ),
            ] else if (close) ...[
              const SizedBox(height: 8),
              InfoBanner.warning(text: 'Close to the next slab: only ${Format.units(left)} left.'),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(10)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    opinion.agrees ? Icons.verified_outlined : Icons.compare_arrows_rounded,
                    size: 18,
                    color: AppColors.subtle,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Second opinion (${opinion.model}): slab ${opinion.slab ?? '-'}'
                          '${opinion.agrees ? ' - agrees' : ''}',
                          style: const TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        if (!opinion.agrees)
                          const Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: Text(
                              'The classifier disagrees with the forecast. The slab above comes from the forecast, which is '
                              'the main answer; the classifier was less accurate in testing.',
                              style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.35),
                            ),
                          ),
                        if (opinion.note != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Text(opinion.note!, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A bar from 0 to the next slab's limit: units used so far (solid) and the
/// month-end forecast (lighter).
class _SlabMeter extends StatelessWidget {
  const _SlabMeter({
    required this.soFar,
    required this.projected,
    required this.limit,
    required this.nextSlab,
    required this.warn,
  });

  final double soFar;
  final double projected;
  final double limit;
  final int? nextSlab;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final color = warn ? AppColors.amber : AppColors.teal;
    double fraction(double value) => limit <= 0 ? 0 : (value / limit).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return SizedBox(
              height: 12,
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(color: AppColors.tealLight, borderRadius: BorderRadius.circular(6)),
                  ),
                  Container(
                    width: width * fraction(projected),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  Container(
                    width: width * fraction(soFar),
                    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(6)),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            _Key(color: color, label: 'So far ${Format.number(soFar)}'),
            _Key(color: color.withValues(alpha: 0.4), label: 'Forecast ${Format.number(projected)}'),
            Text(
              'Slab ${nextSlab ?? '-'} starts above ${Format.compact(limit)} kWh',
              style: const TextStyle(fontSize: 12, color: AppColors.subtle),
            ),
          ],
        ),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      ),
      const SizedBox(width: 5),
      Text(
        label,
        style: const TextStyle(fontSize: 12, color: AppColors.muted, fontFeatures: tabularFigures),
      ),
    ],
  );
}
