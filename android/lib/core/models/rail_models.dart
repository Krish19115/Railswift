class Station {
  const Station({required this.code, required this.name, required this.city, required this.state});

  final String code;
  final String name;
  final String city;
  final String state;

  factory Station.fromJson(Map<String, dynamic> json) => Station(
        code: json['code'] as String,
        name: json['name'] as String,
        city: json['city'] as String,
        state: json['state'] as String,
      );
}

class TrainMatch {
  const TrainMatch({required this.number, required this.name, required this.isDemo, required this.fromCode, required this.fromName, required this.departure, required this.toCode, required this.toName, required this.arrival, required this.durationMinutes});

  final String number;
  final String name;
  final bool isDemo;
  final String fromCode;
  final String fromName;
  final String? departure;
  final String toCode;
  final String toName;
  final String? arrival;
  final int? durationMinutes;

  factory TrainMatch.fromJson(Map<String, dynamic> json) {
    final train = json['train'] as Map<String, dynamic>;
    final from = json['from'] as Map<String, dynamic>;
    final to = json['to'] as Map<String, dynamic>;
    return TrainMatch(
      number: train['number'] as String,
      name: train['name'] as String,
      isDemo: train['is_demo'] as bool,
      fromCode: from['station'] as String,
      fromName: from['name'] as String,
      departure: from['departure_time'] as String?,
      toCode: to['station'] as String,
      toName: to['name'] as String,
      arrival: to['arrival_time'] as String?,
      durationMinutes: json['duration_minutes'] as int?,
    );
  }
}

class SavedJourney {
  const SavedJourney({required this.id, required this.label, required this.source, required this.destination, required this.date});

  final int id;
  final String label;
  final Station source;
  final Station destination;
  final String? date;

  factory SavedJourney.fromJson(Map<String, dynamic> json) => SavedJourney(
        id: json['id'] as int,
        label: json['label'] as String? ?? '',
        source: Station.fromJson(json['source_station'] as Map<String, dynamic>),
        destination: Station.fromJson(json['destination_station'] as Map<String, dynamic>),
        date: json['journey_date'] as String?,
      );
}
