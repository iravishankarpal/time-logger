import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/log_entry.dart';
import 'services/log_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final logService = LogService();
  await logService.init();
  runApp(TimeLoggerApp(logService: logService));
}

enum LogDateFilter {
  today('Today'),
  thisWeek('This Week'),
  thisMonth('This Month'),
  allTime('All Time');

  const LogDateFilter(this.label);
  final String label;
}

class TimeLoggerApp extends StatelessWidget {
  const TimeLoggerApp({super.key, required this.logService});

  final LogService logService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Time Logger',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: HomePage(logService: logService),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.logService});

  final LogService logService;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  static const _nativeChannel =
      MethodChannel('com.ravishankarpal.time_logger/native');
  static const _notifEnabledKey = 'quick_notification_enabled';

  final _noteController = TextEditingController();
  final _noteFocus = FocusNode();

  LogOutcome _selectedOutcome = LogOutcome.neutral;
  LogDateFilter _dateFilter = LogDateFilter.today;
  List<LogEntry> _logs = [];
  bool _saving = false;
  bool _notificationEnabled = false;

  List<LogEntry> get _filteredLogs {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final weekStart = todayStart.subtract(Duration(days: now.weekday - 1));
    final monthStart = DateTime(now.year, now.month, 1);

    return _logs.where((entry) {
      final local = entry.timestamp.toLocal();
      switch (_dateFilter) {
        case LogDateFilter.today:
          return !local.isBefore(todayStart);
        case LogDateFilter.thisWeek:
          return !local.isBefore(weekStart);
        case LogDateFilter.thisMonth:
          return !local.isBefore(monthStart);
        case LogDateFilter.allTime:
          return true;
      }
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadNotificationState();
    _refreshLogs();
    _checkLaunchAction();
  }

  Future<void> _checkLaunchAction() async {
    try {
      final action =
          await _nativeChannel.invokeMethod<String>('consumeLaunchAction');
      if (action == 'voice' && mounted) {
        await _startVoiceInput();
      }
    } catch (_) {}
  }

  Future<void> _loadNotificationState() async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool(_notifEnabledKey) ?? false;
    if (mounted) {
      setState(() => _notificationEnabled = enabled);
    }
    if (enabled) {
      try {
        await _nativeChannel.invokeMethod('enableQuickNotification');
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _noteController.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshLogs();
      _checkLaunchAction();
    }
  }

  Future<void> _refreshLogs() async {
    final loaded = await widget.logService.syncPending();
    if (mounted) {
      setState(() => _logs = loaded);
    }
  }

  Future<void> _saveLog() async {
    if (_saving) return;
    setState(() => _saving = true);

    final updated = await widget.logService.addLog(
      event: _noteController.text,
      outcome: _selectedOutcome,
      source: 'app',
    );

    if (!mounted) return;
    _noteController.clear();
    setState(() {
      _logs = updated;
      _saving = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          widget.logService.isFirebaseReady
              ? 'Logged & synced to Firestore'
              : 'Logged locally (add Firebase keys to sync)',
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _enableQuickNotification() async {
    try {
      await _nativeChannel.invokeMethod('enableQuickNotification');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_notifEnabledKey, true);
      if (!mounted) return;
      setState(() => _notificationEnabled = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Quick-log notification active on lock screen & notification shade',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not enable notification: $e')),
      );
    }
  }

  Future<void> _openNotificationSettings() async {
    try {
      await _nativeChannel.invokeMethod('openNotificationSettings');
    } catch (_) {}
  }

  Future<void> _startVoiceInput() async {
    try {
      final spoken = await _nativeChannel.invokeMethod<String>('startVoiceInput');
      if (!mounted || spoken == null || spoken.trim().isEmpty) return;
      setState(() {
        _noteController.text = spoken.trim();
        _noteController.selection = TextSelection.fromPosition(
          TextPosition(offset: _noteController.text.length),
        );
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Voice input unavailable: $e')),
      );
    }
  }

  Future<void> _copyCsv() async {
    final csv = widget.logService.exportCsv(_logs);
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copied ${_logs.length} logs as CSV')),
    );
  }

  Future<void> _handleGoogleAuth() async {
    if (!widget.logService.isFirebaseReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Add your Firebase keys in lib/config/firebase_config.dart first',
          ),
        ),
      );
      return;
    }

    try {
      if (widget.logService.isSignedIn) {
        await widget.logService.authService.signOut();
      } else {
        await widget.logService.authService.signInWithGoogle();
      }
      await _refreshLogs();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Google Sign-In error: $e')),
      );
    }
  }

  Color _outcomeColor(LogOutcome outcome) {
    switch (outcome) {
      case LogOutcome.good:
        return Colors.greenAccent.shade400;
      case LogOutcome.neutral:
        return Colors.blueGrey.shade300;
      case LogOutcome.bad:
        return Colors.redAccent.shade200;
    }
  }

  @override
  Widget build(BuildContext context) {
    final firebaseReady = widget.logService.isFirebaseReady;
    final user = widget.logService.authService.currentUser;
    final isConnected = firebaseReady && user != null;
    final visibleLogs = _filteredLogs;
    final pendingCount = _logs.where((e) => !e.synced).length;
    final goodCount =
        visibleLogs.where((e) => e.outcome == LogOutcome.good).length;
    final neutralCount =
        visibleLogs.where((e) => e.outcome == LogOutcome.neutral).length;
    final badCount =
        visibleLogs.where((e) => e.outcome == LogOutcome.bad).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Time Logger'),
        actions: [
          if (isConnected) ...[
            IconButton(
              onPressed: _openNotificationSettings,
              tooltip:
                  'Connected as ${user.email ?? user.displayName ?? 'User'} (tap for lock-screen settings)',
              icon: const Icon(Icons.cloud_done, color: Colors.greenAccent),
            ),
            TextButton.icon(
              onPressed: _handleGoogleAuth,
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Logout'),
            ),
          ] else
            TextButton.icon(
              onPressed: _handleGoogleAuth,
              icon: const Icon(Icons.login, size: 18),
              label: const Text('Login'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildQuickCaptureCard(),
          if (!isConnected || !_notificationEnabled) ...[
            const SizedBox(height: 12),
            _buildQuickTriggersBanner(firebaseReady),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Recent Logs (${visibleLogs.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: visibleLogs.isEmpty ? null : _copyCsv,
                    tooltip: 'Copy CSV for Python',
                    icon: const Icon(Icons.download, size: 20),
                  ),
                  IconButton(
                    onPressed: _refreshLogs,
                    tooltip: 'Refresh & Sync',
                    icon: const Icon(Icons.refresh, size: 20),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final filter in LogDateFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(filter.label),
                      selected: _dateFilter == filter,
                      onSelected: (_) {
                        setState(() => _dateFilter = filter);
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _buildCompactSummary(
            goodCount: goodCount,
            neutralCount: neutralCount,
            badCount: badCount,
            pendingCount: pendingCount,
          ),
          const SizedBox(height: 8),
          if (visibleLogs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'No logs for this period. Capture an event above or switch filter.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            for (final entry in visibleLogs) _buildLogTile(entry),
        ],
      ),
    );
  }

  Widget _buildCompactSummary({
    required int goodCount,
    required int neutralCount,
    required int badCount,
    required int pendingCount,
  }) {
    return Row(
      children: [
        _summaryPill('+$goodCount', Colors.greenAccent.shade400),
        const SizedBox(width: 8),
        _summaryPill('0:$neutralCount', Colors.blueGrey.shade300),
        const SizedBox(width: 8),
        _summaryPill('-$badCount', Colors.redAccent.shade200),
        const Spacer(),
        if (pendingCount > 0)
          ActionChip(
            avatar: const Icon(Icons.schedule, size: 15, color: Colors.amber),
            label: Text(
              '$pendingCount pending sync',
              style: const TextStyle(fontSize: 12, color: Colors.amber),
            ),
            onPressed: _refreshLogs,
            visualDensity: VisualDensity.compact,
          )
        else if (_logs.isNotEmpty)
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_done, size: 14, color: Colors.greenAccent),
              SizedBox(width: 4),
              Text(
                'Synced',
                style: TextStyle(fontSize: 12, color: Colors.greenAccent),
              ),
            ],
          ),
      ],
    );
  }

  Widget _summaryPill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildQuickCaptureCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '10-Second Capture',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            SegmentedButton<LogOutcome>(
              segments: const [
                ButtonSegment(
                  value: LogOutcome.good,
                  label: Text('+1 Good'),
                  icon: Icon(Icons.thumb_up_alt_outlined),
                ),
                ButtonSegment(
                  value: LogOutcome.neutral,
                  label: Text('0 Neutral'),
                  icon: Icon(Icons.remove),
                ),
                ButtonSegment(
                  value: LogOutcome.bad,
                  label: Text('-1 Bad'),
                  icon: Icon(Icons.thumb_down_alt_outlined),
                ),
              ],
              selected: {_selectedOutcome},
              onSelectionChanged: (selection) {
                setState(() => _selectedOutcome = selection.first);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              focusNode: _noteFocus,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _saveLog(),
              decoration: InputDecoration(
                hintText: 'What just happened? (type or tap mic)',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  onPressed: _startVoiceInput,
                  tooltip: 'Speak note',
                  icon: const Icon(Icons.mic),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _saving ? null : _saveLog,
              icon: const Icon(Icons.check),
              label: Text(_saving ? 'Saving...' : 'Save Log Now'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickTriggersBanner(bool firebaseReady) {
    final user = widget.logService.authService.currentUser;
    final isConnected = firebaseReady && user != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  isConnected ? Icons.verified_user : Icons.cloud_queue,
                  size: 20,
                  color: isConnected ? Colors.greenAccent : Colors.amber,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isConnected
                            ? 'Connected'
                            : (firebaseReady
                                ? 'Firebase Ready'
                                : 'Offline Mode'),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              color: isConnected ? Colors.greenAccent : null,
                            ),
                      ),
                      Text(
                        isConnected
                            ? 'Signed in as ${user.email ?? user.displayName ?? 'Google User'}'
                            : (firebaseReady
                                ? 'Tap Sign In to sync logs to your Google account'
                                : 'Add Firebase keys to enable cloud sync'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (firebaseReady && user == null)
                  FilledButton.tonal(
                    onPressed: _handleGoogleAuth,
                    child: const Text('Sign In'),
                  )
                else if (_notificationEnabled)
                  TextButton(
                    onPressed: _openNotificationSettings,
                    child: const Text('Lock Screen'),
                  ),
              ],
            ),
          ),
        ),
        if (!_notificationEnabled) ...[
          const SizedBox(height: 8),
          Card(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.notifications_active_outlined, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Enable Lock Screen & Notification Bar',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  FilledButton.tonal(
                    onPressed: _enableQuickNotification,
                    child: const Text('Enable'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildLogTile(LogEntry entry) {
    final timeStr =
        DateFormat('dd MMM, hh:mm a').format(entry.timestamp.toLocal());
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: _outcomeColor(entry.outcome).withValues(alpha: 0.2),
          child: Text(
            entry.outcome.shortLabel,
            style: TextStyle(
              color: _outcomeColor(entry.outcome),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(entry.event),
        subtitle: Text(
          timeStr,
          style: const TextStyle(fontSize: 12, color: Colors.white60),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              entry.synced ? Icons.cloud_done : Icons.schedule,
              size: 16,
              color: entry.synced ? Colors.greenAccent : Colors.amber,
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline, size: 18),
              onPressed: () async {
                final updated = await widget.logService.deleteLog(entry.id);
                if (mounted) setState(() => _logs = updated);
              },
            ),
          ],
        ),
      ),
    );
  }
}
