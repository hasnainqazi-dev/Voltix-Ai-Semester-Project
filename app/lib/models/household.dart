import 'json_utils.dart';

/// GET /health
class Health {
  const Health({
    required this.status,
    required this.database,
    required this.modelsLoaded,
    required this.slabModel,
    required this.tariffSlabs,
  });

  final String status;
  final String database;
  final bool modelsLoaded;
  final String slabModel;
  final int tariffSlabs;

  bool get isOk => status == 'ok' && database == 'ok' && modelsLoaded;

  factory Health.fromJson(Json json) => Health(
        status: asString(json['status'], 'unknown'),
        database: asString(json['database'], 'unknown'),
        modelsLoaded: asBool(json['models_loaded']),
        slabModel: asString(json['slab_model'], '-'),
        tariffSlabs: asInt(json['tariff_slabs']),
      );
}

/// One entry of GET /households (POST /households returns only id and name).
class Household {
  const Household({
    required this.id,
    required this.name,
    this.readingCount = 0,
    this.firstDate,
    this.lastDate,
  });

  final int id;
  final String name;
  final int readingCount;
  final DateTime? firstDate;
  final DateTime? lastDate;

  bool get hasReadings => readingCount > 0;

  factory Household.fromJson(Json json) => Household(
        id: asInt(json['id']),
        name: asString(json['name'], 'Household'),
        readingCount: asInt(json['reading_count']),
        firstDate: asDate(json['first_date']),
        lastDate: asDate(json['last_date']),
      );
}

/// POST /households/{id}/readings
class ReadingSaveResult {
  const ReadingSaveResult({
    required this.saved,
    required this.totalReadings,
    this.firstDate,
    this.lastDate,
  });

  final int saved;
  final int totalReadings;
  final DateTime? firstDate;
  final DateTime? lastDate;

  factory ReadingSaveResult.fromJson(Json json) => ReadingSaveResult(
        saved: asInt(json['saved']),
        totalReadings: asInt(json['total_readings']),
        firstDate: asDate(json['first_date']),
        lastDate: asDate(json['last_date']),
      );
}
