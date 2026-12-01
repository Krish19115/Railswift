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

class BookingReminder {
  const BookingReminder({required this.id, required this.remindAt, required this.status});

  final int id;
  final DateTime remindAt;
  final String status;

  factory BookingReminder.fromJson(Map<String, dynamic> json) => BookingReminder(
        id: json['id'] as int,
        remindAt: DateTime.parse(json['remind_at'] as String),
        status: json['status'] as String,
      );
}

class BookingPlan {
  const BookingPlan({required this.id, required this.label, required this.source, required this.destination, required this.date, required this.travelClass, required this.quota, required this.status, required this.reminders, required this.handoffUrl});

  final int id;
  final String label;
  final Station source;
  final Station destination;
  final String date;
  final String travelClass;
  final String quota;
  final String status;
  final List<BookingReminder> reminders;
  final String handoffUrl;

  factory BookingPlan.fromJson(Map<String, dynamic> json) => BookingPlan(
        id: json['id'] as int,
        label: json['label'] as String? ?? '',
        source: Station.fromJson(json['source_station'] as Map<String, dynamic>),
        destination: Station.fromJson(json['destination_station'] as Map<String, dynamic>),
        date: json['journey_date'] as String,
        travelClass: json['preferred_class'] as String,
        quota: json['quota'] as String,
        status: json['status'] as String,
        reminders: (json['reminders'] as List<dynamic>).map((item) => BookingReminder.fromJson(item as Map<String, dynamic>)).toList(),
        handoffUrl: json['booking_handoff_url'] as String,
      );
}

class NotificationLog {
  const NotificationLog({required this.id, required this.title, required this.message, required this.channel, required this.status, required this.createdAt});

  final int id;
  final String title;
  final String message;
  final String channel;
  final String status;
  final DateTime createdAt;

  factory NotificationLog.fromJson(Map<String, dynamic> json) => NotificationLog(
        id: json['id'] as int,
        title: json['title'] as String,
        message: json['message'] as String,
        channel: json['channel'] as String,
        status: json['status'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}
