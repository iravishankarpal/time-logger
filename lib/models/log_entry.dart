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

  /// Automatically infers a category from the note text in the background
  /// so the UI stays zero-friction.
  static LogCategory inferFromText(String text) {
    final lower = text.toLowerCase();
    if (_matchesAny(lower, const [
      'work', 'office', 'meeting', 'client', 'deploy', 'code', 'bug',
      'project', 'deadline', 'interview', 'boss', 'team', 'job', 'task',
    ])) {
      return LogCategory.work;
    }
    if (_matchesAny(lower, const [
      'money', 'pay', 'paid', 'bank', 'card', 'profit', 'loss', 'rent',
      'bill', 'buy', 'bought', 'spend', 'expense', 'stock', 'loan', 'salary',
      'invest', 'rupee', 'rs', 'income',
    ])) {
      return LogCategory.finance;
    }
    if (_matchesAny(lower, const [
      'health', 'gym', 'walk', 'run', 'exercise', 'workout', 'doctor',
      'medicine', 'sick', 'sleep', 'tired', 'pain', 'headache', 'asthma',
    ])) {
      return LogCategory.health;
    }
    return LogCategory.personal;
  }

  static bool _matchesAny(String text, List<String> keywords) {
    for (final word in keywords) {
      if (RegExp(r'\b' + word + r'\b').hasMatch(text)) {
        return true;
      }
    }
    return false;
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
  final bool deleted;
  final DateTime? deletedAt;

  const LogEntry({
    required this.id,
    required this.timestamp,
    required this.event,
    required this.category,
    required this.outcome,
    this.source = 'app',
    this.synced = false,
    this.deleted = false,
    this.deletedAt,
  });

  LogEntry copyWith({bool? synced, bool? deleted, DateTime? deletedAt}) {
    return LogEntry(
      id: id,
      timestamp: timestamp,
      event: event,
      category: category,
      outcome: outcome,
      source: source,
      synced: synced ?? this.synced,
      deleted: deleted ?? this.deleted,
      deletedAt: deletedAt ?? this.deletedAt,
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
      'deleted': deleted,
      if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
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
      deleted: json['deleted'] as bool? ?? false,
      deletedAt: json['deletedAt'] != null
          ? DateTime.tryParse(json['deletedAt'] as String)?.toLocal()
          : null,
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
      'deleted': deleted,
      if (deletedAt != null) 'deletedAt': Timestamp.fromDate(deletedAt!.toUtc()),
    };
  }

  factory LogEntry.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final ts = data['timestamp'];
    final delTs = data['deletedAt'];
    return LogEntry(
      id: doc.id,
      timestamp: ts is Timestamp ? ts.toDate().toLocal() : DateTime.now(),
      event: data['event'] as String? ?? '',
      category: LogCategory.fromName(data['category'] as String?),
      outcome: LogOutcome.fromScore((data['outcome'] as num?)?.toInt() ?? 0),
      source: data['source'] as String? ?? 'app',
      synced: true,
      deleted: data['deleted'] as bool? ?? false,
      deletedAt: delTs is Timestamp ? delTs.toDate().toLocal() : null,
    );
  }

  String toCsvRow() {
    final escapedEvent = '"${event.replaceAll('"', '""')}"';
    return '${timestamp.toIso8601String()},${outcome.score},${category.name},$source,$escapedEvent';
  }
}
