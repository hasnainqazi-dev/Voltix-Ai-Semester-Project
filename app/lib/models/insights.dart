import 'json_utils.dart';

/// The household group from K-Means (null cluster when there is no profile).
class ClusterInfo {
  const ClusterInfo({this.cluster, this.name, this.reason});

  final int? cluster;
  final String? name; // low / medium / high
  final String? reason; // why there is no cluster

  bool get hasCluster => cluster != null && name != null;

  factory ClusterInfo.fromJson(Json json) => ClusterInfo(
        cluster: asIntOrNull(json['cluster']),
        name: asStringOrNull(json['cluster_name']),
        reason: asStringOrNull(json['reason']),
      );
}

/// One day checked by WattWise.is_unusual.
class UnusualDay {
  const UnusualDay({
    required this.date,
    required this.actualKwh,
    required this.predictedKwh,
    required this.differenceKwh,
    required this.thresholdKwh,
    required this.isUnusual,
  });

  final DateTime? date;
  final double actualKwh;
  final double predictedKwh;
  final double differenceKwh;
  final double thresholdKwh;
  final bool isUnusual;

  factory UnusualDay.fromJson(Json json) => UnusualDay(
        date: asDate(json['date']),
        actualKwh: asDouble(json['actual_kwh']),
        predictedKwh: asDouble(json['predicted_kwh']),
        differenceKwh: asDouble(json['difference_kwh']),
        thresholdKwh: asDouble(json['threshold_kwh']),
        isUnusual: asBool(json['is_unusual']),
      );
}

class UnusualSummary {
  const UnusualSummary({
    required this.checkedDays,
    required this.skippedDays,
    required this.thresholdKwh,
    required this.alerts,
  });

  final int checkedDays;
  final int skippedDays;
  final double thresholdKwh;
  final List<UnusualDay> alerts;

  factory UnusualSummary.fromJson(Json json) => UnusualSummary(
        checkedDays: asInt(json['checked_days']),
        skippedDays: asInt(json['skipped_days']),
        thresholdKwh: asDouble(json['threshold_kwh']),
        alerts: asJsonList(json['alerts']).map(UnusualDay.fromJson).toList(),
      );
}

class Tip {
  const Tip({required this.id, required this.message});

  final String id;
  final String message;

  factory Tip.fromJson(Json json) => Tip(id: asString(json['id']), message: asString(json['message']));
}

/// GET /households/{id}/insights
class Insights {
  const Insights({required this.cluster, required this.unusual, required this.tips, required this.notes});

  final ClusterInfo cluster;
  final UnusualSummary unusual;
  final List<Tip> tips;
  final List<String> notes;

  factory Insights.fromJson(Json json) => Insights(
        cluster: ClusterInfo.fromJson(asJson(json['cluster'])),
        unusual: UnusualSummary.fromJson(asJson(json['unusual_days'])),
        tips: asJsonList(json['tips']).map(Tip.fromJson).where((tip) => tip.message.isNotEmpty).toList(),
        notes: asStringList(json['notes']),
      );
}
