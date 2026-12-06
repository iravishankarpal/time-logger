import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'config/firebase_config.dart';
import 'models/log_entry.dart';
import 'services/log_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final logService = LogService();
  await logService.init();
  runApp(TimeLoggerApp(logService: logService));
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

  final _noteController = TextEditingController();
  final _noteFocus = FocusNode();

  LogOutcome _selectedOutcome = LogOutcome.neutral;
  LogCategory _selectedCategory = LogCategory.personal;
  List<LogEntry> _logs = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshLogs();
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
      category: _selectedCategory,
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
      if (!mounted) return;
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

  Future<void> _copyCsv() async {
    final csv = widget.logService.exportCsv(_logs);
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Copied ${_logs.length} logs as CSV')),
    );
  }

  Future<void> _toggleEnvironment() async {
    final next = widget.logService.environment == AppEnvironment.dev
        ? AppEnvironment.prod
        : AppEnvironment.dev;
    await widget.logService.switchEnvironment(next);
    await _refreshLogs();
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
    final env = widget.logService.environment;
    final firebaseReady = widget.logService.isFirebaseReady;
    final user = widget.logService.authService.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Time Logger'),
        actions: [
          IconButton(
            onPressed: _handleGoogleAuth,
            tooltip: user != null
                ? 'Signed in as ${user.email ?? user.displayName ?? 'User'} (tap to sign out)'
                : 'Sign in with Google',
            icon: Icon(
              user != null ? Icons.account_circle : Icons.login,
            ),
          ),
          TextButton.icon(
            onPressed: _toggleEnvironment,
            icon: Icon(
              firebaseReady ? Icons.cloud_done : Icons.cloud_off,
              size: 18,
            ),
            label: Text(env.name.toUpperCase()),
          ),
          IconButton(
            onPressed: _logs.isEmpty ? null : _copyCsv,
            tooltip: 'Copy CSV for Python',
            icon: const Icon(Icons.download),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildQuickCaptureCard(),
          const SizedBox(height: 12),
          _buildQuickTriggersBanner(firebaseReady, env),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Recent Logs (${_logs.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              IconButton(
                onPressed: _refreshLogs,
                tooltip: 'Refresh & Sync',
                icon: const Icon(Icons.refresh, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_logs.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'No logs yet. Capture an event above before checking the clock.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            for (final entry in _logs) _buildLogTile(entry),
        ],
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
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final category in LogCategory.values)
                  ChoiceChip(
                    label: Text(category.label),
                    selected: _selectedCategory == category,
                    onSelected: (_) {
                      setState(() => _selectedCategory = category);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              focusNode: _noteFocus,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _saveLog(),
              decoration: const InputDecoration(
                hintText: 'What just happened? (1 line)',
                border: OutlineInputBorder(),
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

  Widget _buildQuickTriggersBanner(bool firebaseReady, AppEnvironment env) {
    return Card(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.notifications_active_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Lock Screen & Notification Bar',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                FilledButton.tonal(
                  onPressed: _enableQuickNotification,
                  child: const Text('Enable'),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              firebaseReady
                  ? (widget.logService.isSignedIn
                      ? 'Signed in (${env.name.toUpperCase()}): logs sync to your private Firestore space.'
                      : 'Firebase ready (${env.name.toUpperCase()}). Tap the login icon above to sign in with Google and sync.')
                  : 'Offline mode: add your ${env.name.toUpperCase()} keys in lib/config/firebase_config.dart to enable Google Sign-In & Firestore sync.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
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
        subtitle: Text('$timeStr • ${entry.category.label} • ${entry.source}'),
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
