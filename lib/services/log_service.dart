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
  static const String _collectionName = 'event_logs';

  final AuthService authService = AuthService();
  FirebaseFirestore? _firestore;

  bool get isFirebaseReady => _firestore != null;
  bool get isSignedIn => authService.currentUser != null;

  Future<void> init({bool initFirebase = true}) async {
    if (initFirebase) {
      await _initFirebase();
    }
  }

  Future<void> _initFirebase() async {
    if (!FirebaseConfig.isConfigured) {
      _firestore = null;
      await authService.init(null);
      return;
    }

    try {
      final app = Firebase.apps.isNotEmpty
          ? Firebase.apps.first
          : await Firebase.initializeApp(options: FirebaseConfig.options);
      _firestore = FirebaseFirestore.instanceFor(app: app);
      await authService.init(
        app,
        serverClientId: FirebaseConfig.webClientId,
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

  Future<List<LogEntry>> _loadAllRaw() => loadLogs();

  Future<List<LogEntry>> loadVisibleLogs() async {
    final all = await _loadAllRaw();
    return all.where((e) => !e.deleted).toList();
  }

  Future<List<LogEntry>> addLog({
    required String event,
    LogCategory? category,
    required LogOutcome outcome,
    String source = 'app',
  }) async {
    final cleanedEvent =
        event.trim().isEmpty ? '${outcome.label} moment' : event.trim();
    final inferredCategory = category ?? LogCategory.inferFromText(cleanedEvent);
    final entry = LogEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      timestamp: DateTime.now(),
      event: cleanedEvent,
      category: inferredCategory,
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

  Future<void> _ensureUserProfile() async {
    final user = authService.currentUser;
    if (_firestore == null || user == null) return;
    try {
      await _firestore!.collection('users').doc(user.uid).set({
        'displayName': user.displayName ?? '',
        'email': user.email ?? '',
        'updatedAt': Timestamp.fromDate(DateTime.now().toUtc()),
      }, SetOptions(merge: true));
    } catch (_) {
      // Ignore if offline.
    }
  }

  Future<List<LogEntry>> syncPending([List<LogEntry>? existing]) async {
    final logs = existing ?? await loadLogs();
    final col = _userLogsCollection();
    if (col == null) return logs.where((e) => !e.deleted).toList();

    await _ensureUserProfile();

    var changed = false;
    final byId = <String, LogEntry>{};

    for (final entry in logs) {
      if (entry.synced) {
        byId[entry.id] = entry;
        continue;
      }
      try {
        await col.doc(entry.id).set(entry.toFirestore(), SetOptions(merge: true));
        byId[entry.id] = entry.copyWith(synced: true);
        changed = true;
      } catch (_) {
        byId[entry.id] = entry;
      }
    }

    // Pull down any remote entries missing locally (e.g., new device or reinstall).
    try {
      final snapshot =
          await col.orderBy('timestamp', descending: true).limit(500).get();
      for (final doc in snapshot.docs) {
        if (!byId.containsKey(doc.id)) {
          byId[doc.id] = LogEntry.fromFirestore(doc);
          changed = true;
        }
      }
    } catch (_) {
      // Ignore pull failure when offline.
    }

    final result = byId.values.toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    if (changed) {
      final prefs = await SharedPreferences.getInstance();
      await _persistLocal(prefs, result);
    }
    return result.where((e) => !e.deleted).toList();
  }

  Future<List<LogEntry>> deleteLog(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final logs = await loadLogs();
    final now = DateTime.now();
    final updated = logs.map((e) {
      if (e.id != id) return e;
      return e.copyWith(deleted: true, deletedAt: now, synced: false);
    }).toList();
    await _persistLocal(prefs, updated);

    final col = _userLogsCollection();
    final target = updated.where((e) => e.id == id).firstOrNull;
    if (col != null && target != null) {
      try {
        await col.doc(id).set(target.toFirestore(), SetOptions(merge: true));
        final syncedList = updated.map((e) {
          if (e.id != id) return e;
          return e.copyWith(synced: true);
        }).toList();
        await _persistLocal(prefs, syncedList);
        return syncedList.where((e) => !e.deleted).toList();
      } catch (_) {
        // Remains queued locally as soft-deleted until next sync.
      }
    }
    return updated.where((e) => !e.deleted).toList();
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
