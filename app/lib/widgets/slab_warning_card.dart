import 'package:flutter/material.dart';

import '../models/models.dart';
import '../theme.dart';
import '../utils/format.dart';

/// Expected slab at month end (from the forecast), how close the next slab is,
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
    final textTheme = Theme.of(context).textTheme;

    return Card(
      color: close ? AppColors.amberLight : Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(close ? Icons.warning_amber_rounded : Icons.stacked_bar_chart,
                color: close ? const Color(0xFF7A5200) : AppColors.teal),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Slab warning', style: textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            ),
          ]),
          const SizedBox(height: 12),
          Text('Expected slab at month end', style: const TextStyle(color: AppColors.muted)),
          const SizedBox(height: 4),
          Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 10, children: [
            Text('Slab ${warning.slab}',
                style: textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: AppColors.teal)),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('Rs ${warning.slabRate.toStringAsFixed(2)} per unit',
                  style: const TextStyle(color: AppColors.muted)),
            ),
          ]),
          const SizedBox(height: 12),
          _line('Projected units', Format.units(warning.projectedTotal)),
          _line('Projected bill', Format.rupees(warning.projectedBill)),
          if (warning.inLastSlab)
            _line('Next slab', 'Already in the highest slab')
          else ...[
            _line('Units to next slab', Format.units(left)),
            _line('Next slab rate', 'Slab ${warning.nextSlab}: Rs ${warning.nextSlabRate?.toStringAsFixed(2) ?? '-'} per unit'),
          ],
          if (warning.atSlabLimit)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('You are exactly on the slab limit: the next unit is billed at the next slab rate.',
                  style: TextStyle(color: Color(0xFF7A5200))),
            )
          else if (close)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Close to the next slab: only ${Format.units(left)} left.',
                  style: const TextStyle(color: Color(0xFF7A5200), fontWeight: FontWeight.w600)),
            ),
          const Divider(height: 24),
          Text(
            'Second opinion (${opinion.model}): slab ${opinion.slab ?? '-'}'
            '${opinion.agrees ? ' - agrees' : ''}',
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          if (!opinion.agrees)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'The classifier disagrees with the forecast. The slab above comes from the forecast, which is '
                'the main answer; the classifier was less accurate in testing.',
                style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.35),
              ),
            ),
          if (opinion.note != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(opinion.note!, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ),
        ]),
      ),
    );
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.muted))),
          Flexible(child: Text(value, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}
