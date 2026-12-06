import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/firebase_config.dart';
import '../models/log_entry.dart';
import 'auth_service.dart';

class LogService {
  static const String _logsKey = 'event_logs_v1';
  static const String _nativePendingKey = 'native_pending_json';
  static const String _envKey = 'app_environment';
  static const String _collectionName = 'event_logs';

  final AuthService authService = AuthService();
  FirebaseFirestore? _firestore;
  AppEnvironment _environment = AppEnvironment.dev;

  AppEnvironment get environment => _environment;
  bool get isFirebaseReady => _firestore != null;
  bool get isSignedIn => authService.currentUser != null;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    final savedEnv = prefs.getString(_envKey);
    _environment = savedEnv == 'prod' ? AppEnvironment.prod : AppEnvironment.dev;
    await _initFirebase(_environment);
  }

  Future<void> switchEnvironment(AppEnvironment env) async {
    _environment = env;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_envKey, env.name);
    await _initFirebase(env);
  }

  Future<void> _initFirebase(AppEnvironment env) async {
    if (!FirebaseConfig.isConfigured(env)) {
      _firestore = null;
      await authService.init(null);
      return;
    }

    try {
      final appName = 'time_logger_${env.name}';
      FirebaseApp app;
      final existing = Firebase.apps.where((a) => a.name == appName);
      if (existing.isNotEmpty) {
        app = existing.first;
      } else {
        app = await Firebase.initializeApp(
          name: appName,
          options: FirebaseConfig.optionsFor(env),
        );
      }
      _firestore = FirebaseFirestore.instanceFor(app: app);
      await authService.init(
        app,
        serverClientId: FirebaseConfig.webClientIdFor(env),
      );
    } catch (_) {
      _firestore = null;
      await authService.init(null);
    }
  }

  Future<List<LogEntry>> loadLogs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();

    // Merge any logs captured natively from Lock Screen / Notification / Widget.
    final nativeJsonStr = prefs.getString(_nativePendingKey);
    final localRaw = prefs.getStringList(_logsKey) ?? <String>[];

    final entries = <LogEntry>[
      for (final item in localRaw)
        LogEntry.fromJson(jsonDecode(item) as Map<String, dynamic>),
    ];

    if (nativeJsonStr != null && nativeJsonStr.isNotEmpty) {
      final decoded = jsonDecode(nativeJsonStr) as List<dynamic>;
      for (final item in decoded) {
        entries.add(LogEntry.fromJson(item as Map<String, dynamic>));
      }
      await prefs.remove(_nativePendingKey);
      await _persistLocal(prefs, entries);
    }

    entries.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return entries;
  }

  Future<List<LogEntry>> addLog({
    required String event,
    required LogCategory category,
    required LogOutcome outcome,
    String source = 'app',
  }) async {
    final entry = LogEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      timestamp: DateTime.now(),
      event: event.trim().isEmpty ? '${outcome.label} moment' : event.trim(),
      category: category,
      outcome: outcome,
      source: source,
      synced: false,
    );

    final prefs = await SharedPreferences.getInstance();
    final current = await loadLogs();
    final updated = [entry, ...current];
    await _persistLocal(prefs, updated);

    return syncPending(updated);
  }

  CollectionReference<Map<String, dynamic>>? _userLogsCollection() {
    if (_firestore == null) return null;
    final uid = authService.currentUser?.uid;
    if (uid == null) return null;
    return _firestore!.collection('users').doc(uid).collection(_collectionName);
  }

  Future<List<LogEntry>> syncPending([List<LogEntry>? existing]) async {
    final logs = existing ?? await loadLogs();
    final col = _userLogsCollection();
    if (col == null) return logs;

    var changed = false;
    final result = <LogEntry>[];

    for (final entry in logs) {
      if (entry.synced) {
        result.add(entry);
        continue;
      }
      try {
        await col.doc(entry.id).set(entry.toFirestore());
        result.add(entry.copyWith(synced: true));
        changed = true;
      } catch (_) {
        result.add(entry);
      }
    }

    if (changed) {
      final prefs = await SharedPreferences.getInstance();
      await _persistLocal(prefs, result);
    }
    return result;
  }

  Future<List<LogEntry>> deleteLog(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final logs = await loadLogs();
    final updated = logs.where((e) => e.id != id).toList();
    await _persistLocal(prefs, updated);

    final col = _userLogsCollection();
    if (col != null) {
      try {
        await col.doc(id).delete();
      } catch (_) {
        // Ignore remote delete error if offline.
      }
    }
    return updated;
  }

  String exportCsv(List<LogEntry> logs) {
    final buffer = StringBuffer('timestamp,outcome,category,source,event\n');
    for (final entry in logs) {
      buffer.writeln(entry.toCsvRow());
    }
    return buffer.toString();
  }

  Future<void> _persistLocal(
    SharedPreferences prefs,
    List<LogEntry> logs,
  ) async {
    await prefs.setStringList(
      _logsKey,
      logs.map((e) => jsonEncode(e.toJson())).toList(),
    );
  }
}
