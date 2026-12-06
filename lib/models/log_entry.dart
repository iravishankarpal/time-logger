import 'package:cloud_firestore/cloud_firestore.dart';

/// Outcome rating recorded *before* checking any Panchapakshi/astrology window
/// so the dataset stays unbiased.
enum LogOutcome {
  good(1, 'Good', '+1'),
  neutral(0, 'Neutral', '0'),
  bad(-1, 'Bad', '-1');

  const LogOutcome(this.score, this.label, this.shortLabel);

  final int score;
  final String label;
  final String shortLabel;

  static LogOutcome fromScore(int score) {
    if (score > 0) return LogOutcome.good;
    if (score < 0) return LogOutcome.bad;
    return LogOutcome.neutral;
  }
}

enum LogCategory {
  work('Work'),
  finance('Finance'),
  health('Health'),
  personal('Personal'),
  other('Other');

  const LogCategory(this.label);

  final String label;

  static LogCategory fromName(String? value) {
    return LogCategory.values.firstWhere(
      (c) => c.name == value,
      orElse: () => LogCategory.personal,
    );
  }
}

class LogEntry {
  final String id;
  final DateTime timestamp;
  final String event;
  final LogCategory category;
  final LogOutcome outcome;
  final String source; // 'app', 'notification', or 'widget'
  final bool synced;

  const LogEntry({
    required this.id,
    required this.timestamp,
    required this.event,
    required this.category,
    required this.outcome,
    this.source = 'app',
    this.synced = false,
  });

  LogEntry copyWith({bool? synced}) {
    return LogEntry(
      id: id,
      timestamp: timestamp,
      event: event,
      category: category,
      outcome: outcome,
      source: source,
      synced: synced ?? this.synced,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'timestamp': timestamp.toIso8601String(),
      'event': event,
      'category': category.name,
      'outcome': outcome.score,
      'source': source,
      'synced': synced,
    };
  }

  factory LogEntry.fromJson(Map<String, dynamic> json) {
    return LogEntry(
      id: json['id'] as String? ?? '',
      timestamp: (DateTime.tryParse(json['timestamp'] as String? ?? '') ??
              DateTime.now())
          .toLocal(),
      event: json['event'] as String? ?? '',
      category: LogCategory.fromName(json['category'] as String?),
      outcome: LogOutcome.fromScore((json['outcome'] as num?)?.toInt() ?? 0),
      source: json['source'] as String? ?? 'app',
      synced: json['synced'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'timestamp': Timestamp.fromDate(timestamp.toUtc()),
      'isoTimestamp': timestamp.toIso8601String(),
      'event': event,
      'category': category.name,
      'outcome': outcome.score,
      'outcomeLabel': outcome.label,
      'source': source,
    };
  }

  factory LogEntry.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final ts = data['timestamp'];
    return LogEntry(
      id: doc.id,
      timestamp: ts is Timestamp ? ts.toDate().toLocal() : DateTime.now(),
      event: data['event'] as String? ?? '',
      category: LogCategory.fromName(data['category'] as String?),
      outcome: LogOutcome.fromScore((data['outcome'] as num?)?.toInt() ?? 0),
      source: data['source'] as String? ?? 'app',
      synced: true,
    );
  }

  String toCsvRow() {
    final escapedEvent = '"${event.replaceAll('"', '""')}"';
    return '${timestamp.toIso8601String()},${outcome.score},${category.name},$source,$escapedEvent';
  }
}
