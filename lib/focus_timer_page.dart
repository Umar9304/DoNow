import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'modes/task.dart';
import 'services/distraction_service.dart';
import 'modes/focus_session.dart';
import 'services/firestore_service.dart';
import 'completion.dart';
import 'app_theme.dart';

import 'services/session_persistence.dart';

class FocusTimerPage extends StatefulWidget {
  final Task task;
  // if the session is being restored after the app was killed,
  // pass the RestoredSession so the timer picks up where it left off
  final RestoredSession? restoredSession;

  const FocusTimerPage({
    super.key,
    required this.task,
    this.restoredSession,
  });

  @override
  State<FocusTimerPage> createState() => _FocusTimerPageState();
}

class _FocusTimerPageState extends State<FocusTimerPage>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final _distraction = DistractionService();
  final _firestore = FirestoreService();

  Timer? _timer;
  late int _totalSeconds;
  int _remainingSeconds = 0;
  bool _started = false;
  DateTime? _sessionStartedAt; // set when user taps Start
  int _actualFocusedSeconds =
      0; // increments every second when not paused/distracted
  bool _paused = false;
  bool _showOverlay = false;
  String? _distractingAppName;

  StreamSubscription<String>? _distractionSub;
  late String _uid;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _uid = FirebaseAuth.instance.currentUser!.uid;
    _totalSeconds = _calcDuration();
    // if we're restoring a session, use the time left at the point the app died
    _remainingSeconds = widget.restoredSession?.remainingSeconds ?? _totalSeconds;
    _listenForDistractions();

    // resumed sessions jump straight into the running state —
    // no need for the user to tap Start again
    if (widget.restoredSession != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onStart());
    }
  }

  // when user comes back from accessibility settings, check if they granted it
  // and if so, restart the session monitoring
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.resumed && _started) {
      final enabled = await _distraction.isAccessibilityEnabled();
      if (enabled && !_distraction.isDistracted) {
        // re-start listening now that permission is granted
        _distraction.resumeAfterPermissionGrant();
      }
    }
  }

  int _calcDuration() {
    if (widget.task.startTime != null && widget.task.expectedEndTime != null) {
      final diff = widget.task.expectedEndTime!
          .difference(widget.task.startTime!)
          .inSeconds;
      return diff > 0 ? diff : 3600;
    }
    return 3600; // default 1 hour if no times set
  }

  void _listenForDistractions() {
    _distractionSub = _distraction.onDistractionDetected.listen((pkg) {
      if (!mounted) return;
      setState(() {
        _showOverlay = true;
        _paused = true;
        _distractingAppName = _readableName(pkg);
      });
      _distraction.updatePersistence(_remainingSeconds, isPaused: true);
    });
  }

  Future<void> _onStart() async {
    // check accessibility permission before starting the session
    final hasPermission = await _distraction.isAccessibilityEnabled();
    if (!hasPermission) {
      if (!mounted) return;
      final goToSettings = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppTheme.card,
          title: const Text(
            'Permission needed',
            style: TextStyle(color: Colors.white),
          ),
          content: const Text(
            'DoNow needs Accessibility permission to detect distracting apps and keep you focused.\n\nTap "Open Settings", find DoNow in the list, and turn it on.',
            style: TextStyle(color: Colors.white60, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text(
                'Skip',
                style: TextStyle(color: Colors.white38),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text(
                'Open Settings',
                style: TextStyle(color: Colors.lightBlueAccent),
              ),
            ),
          ],
        ),
      );

      if (goToSettings == true) {
        await _distraction.requestAccessibilityPermission();
        // user will come back via didChangeAppLifecycleState
        return;
      }
      // user skipped — start without monitoring
    }

    final now = DateTime.now();

    if (widget.restoredSession != null) {
      final session = await _distraction.resumeSession(
        widget.restoredSession!.sessionDocId,
        _uid,
        _totalSeconds,
      );
      
      if (session != null) {
        _sessionStartedAt = session.actualStart;
        setState(() => _started = true);
        _runTimer();
        return;
      }
      // If resume fails (e.g. doc not found), fall back to creating a new one below.
    }

    final scheduled = widget.task.startTime ?? now;
    final delay = now.difference(scheduled).inSeconds.clamp(0, 999999);

    final session = FocusSession(
      taskId: widget.task.id ?? '',
      taskTitle: widget.task.title,
      scheduledStart: scheduled,
      actualStart: now,
      plannedDurationMinutes: (_totalSeconds / 60).round(),
      procrastinationDelaySeconds: delay,
    );

    await _distraction.startSession(session, _uid, totalSeconds: _totalSeconds);

    if (widget.task.id != null) {
      await _firestore.updateTask(_uid, widget.task.copyWith(inProgress: true));
    }

    _sessionStartedAt = now;
    setState(() => _started = true);
    _runTimer();
  }

  void _runTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_paused || _showOverlay) return;
      if (_remainingSeconds <= 0) {
        _timer?.cancel();
        _onComplete();
        return;
      }
      setState(() {
        _remainingSeconds--;
        _actualFocusedSeconds++; // only counts time when actually focused
      });

      if (_remainingSeconds % 10 == 0) {
        _distraction.updatePersistence(_remainingSeconds);
      }
    });
  }

  void _addFiveMinutes() {
    setState(() {
      _remainingSeconds += 300;
      _totalSeconds += 300;
    });
  }

  Future<void> _onGetBackToWork() async {
    await _distraction.userDismissedOverlay();
    setState(() {
      _showOverlay = false;
      _paused = false;
      _distractingAppName = null;
    });
    _distraction.updatePersistence(_remainingSeconds, isPaused: false);
  }

  Future<void> _onComplete() async {
    final session = await _distraction.endSession(completed: true);

    if (widget.task.id != null) {
      await _firestore.updateTask(
        _uid,
        widget.task.copyWith(isCompleted: true, inProgress: false),
      );
    }

    if (!mounted) return;

    final score = session?.focusScore ?? 0.0;
    final distractionCount = session?.distractions.length ?? 0;
    // use session data as single source of truth for focused time so the
    // completion screen and dashboard show consistent numbers
    final focusedSecs = session != null
        ? (session.actualDurationSeconds - session.totalDistractedSeconds)
              .clamp(0, session.actualDurationSeconds)
        : _actualFocusedSeconds;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => CompletionPage(
          taskTitle: widget.task.title,
          focusScore: score,
          distractionCount: distractionCount,
          focusedMinutes: focusedSecs ~/ 60,
          focusedSeconds: focusedSecs,
        ),
      ),
    );
  }

  Future<void> _onCancel() async {
    final confirm = await _confirmCancel();
    if (confirm != true) return;
    await _distraction.endSession(completed: false);
    if (widget.task.id != null) {
      await _firestore.updateTask(
        _uid,
        widget.task.copyWith(inProgress: false),
      );
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<bool?> _confirmCancel() => showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppTheme.card,
      title: const Text('End session?', style: TextStyle(color: Colors.white)),
      content: const Text(
        'Progress will be saved but this session won\'t count as completed.',
        style: TextStyle(color: Colors.white60),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text(
            'Keep going',
            style: TextStyle(color: Colors.white54),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text(
            'End it',
            style: TextStyle(color: Colors.redAccent),
          ),
        ),
      ],
    ),
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _distractionSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: Stack(
        children: [_buildTimer(), if (_showOverlay) _buildDistractionOverlay()],
      ),
    );
  }

  Widget _buildTimer() {
    final progress = _totalSeconds > 0
        ? (_remainingSeconds / _totalSeconds).clamp(0.0, 1.0)
        : 0.0;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
        child: Column(
          children: [
            // header row
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: Colors.white54),
                  onPressed: _onCancel,
                ),
                const Spacer(),
                if (_started)
                  TextButton(
                    onPressed: _onComplete,
                    child: const Text(
                      'Mark Done',
                      style: TextStyle(color: Colors.white38, fontSize: 13),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),

            // task title
            Text(
              widget.task.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (widget.task.startTime != null) ...[
              const SizedBox(height: 6),
              Text(
                'Scheduled at ${_fmt12(widget.task.startTime!)}',
                style: const TextStyle(color: Colors.white30, fontSize: 12),
              ),
            ],

            const Spacer(),

            // circular timer
            SizedBox(
              width: 240,
              height: 240,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 240,
                    height: 240,
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 8,
                      backgroundColor: AppTheme.cardHigh,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        _started
                            ? (_paused ? Colors.orange : Colors.lightBlueAccent)
                            : Colors.white12,
                      ),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _fmtTime(_remainingSeconds),
                        style: TextStyle(
                          color: _started ? Colors.white : Colors.white30,
                          fontSize: 48,
                          fontWeight: FontWeight.w200,
                          letterSpacing: 2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _statusLabel(),
                        style: TextStyle(
                          color: _started
                              ? (_paused
                                    ? Colors.orange
                                    : Colors.lightBlueAccent)
                              : Colors.white24,
                          fontSize: 13,
                          letterSpacing: 1.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const Spacer(),

            // action buttons
            if (!_started) ...[
              _primaryButton('Start', _onStart),
              const SizedBox(height: 12),
              _secondaryButton('+5 min', _addFiveMinutes),
            ] else ...[
              Row(
                children: [
                  Expanded(child: _secondaryButton('+5 min', _addFiveMinutes)),
                  const SizedBox(width: 12),
                  Expanded(child: _primaryButton('Done', _onComplete)),
                ],
              ),
            ],
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildDistractionOverlay() {
    return Container(
      color: Colors.black.withOpacity(0.93),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.block,
                  color: Colors.redAccent,
                  size: 40,
                ),
              ),
              const SizedBox(height: 32),
              const Text(
                'Stop Procrastinating',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'You opened ${_distractingAppName ?? 'a distracting app'}.\nYour timer is paused until you come back.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 15,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 44),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: _onGetBackToWork,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Get Back to Work',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: _onCancel,
                child: const Text(
                  'Give up on this session',
                  style: TextStyle(color: Colors.white24, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _primaryButton(String label, VoidCallback onTap) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _secondaryButton(String label, VoidCallback onTap) {
    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white70,
          side: const BorderSide(color: Colors.white24),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        child: Text(label, style: const TextStyle(fontSize: 16)),
      ),
    );
  }

  String _statusLabel() {
    if (!_started) return 'READY';
    if (_paused) return 'PAUSED';
    return 'FOCUSING';
  }

  String _fmtTime(int secs) {
    final h = secs ~/ 3600;
    final m = (secs % 3600) ~/ 60;
    final s = secs % 60;
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String _fmt12(DateTime dt) {
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $period';
  }

  String _readableName(String pkg) {
    const map = {
      'com.instagram.android': 'Instagram',
      'com.snapchat.android': 'Snapchat',
      'com.zhiliaoapp.musically': 'TikTok',
      'com.twitter.android': 'Twitter / X',
      'com.facebook.katana': 'Facebook',
      'com.reddit.frontpage': 'Reddit',
      'com.google.android.youtube': 'YouTube',
      'com.whatsapp': 'WhatsApp',
      'com.discord': 'Discord',
      'com.netflix.mediaclient': 'Netflix',
      'com.spotify.music': 'Spotify',
      'com.pinterest': 'Pinterest',
      'com.tumblr': 'Tumblr',
      'com.linkedin.android': 'LinkedIn',
    };
    return map[pkg] ?? pkg;
  }
}
