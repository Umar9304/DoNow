import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../modes/focus_session.dart';
import 'session_persistence.dart';

const List<String> distractingApps = [
  'com.instagram.android',
  'com.snapchat.android',
  'com.zhiliaoapp.musically',
  'com.twitter.android',
  'com.facebook.katana',
  'com.reddit.frontpage',
  'com.google.android.youtube',
  'com.whatsapp',
  'com.discord',
  'com.netflix.mediaclient',
  'com.spotify.music',
  'com.pinterest',
  'com.tumblr',
  'com.linkedin.android',
];

class DistractionService {
  static const _methodChannel = MethodChannel('donow/distraction');
  static const _eventChannel = EventChannel('donow/foreground_app');

  static final DistractionService _instance = DistractionService._internal();
  factory DistractionService() => _instance;
  DistractionService._internal();

  StreamSubscription? _foregroundSub;
  FocusSession? _activeSession;
  String? _sessionDocId;
  String? _uid;
  int _totalSeconds = 0; // kept so we can persist it

  final StreamController<String> _controller =
      StreamController<String>.broadcast();
  Stream<String> get onDistractionDetected => _controller.stream;

  bool _isDistracted = false;
  DateTime? _enteredDistractingAppAt;
  String? _currentDistractingApp;

  bool get isDistracted => _isDistracted;

  Future<bool> isAccessibilityEnabled() async {
    try {
      return await _methodChannel.invokeMethod<bool>(
            'isAccessibilityEnabled',
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }

  Future<void> requestAccessibilityPermission() async {
    await _methodChannel.invokeMethod('requestAccessibilityPermission');
  }

  Future<void> startSession(
    FocusSession session,
    String uid, {
    int totalSeconds = 3600,
  }) async {
    // guard: if a session is already running, end it before starting a new one
    // to prevent leaked subscriptions and orphaned Firestore docs
    if (_activeSession != null) {
      await endSession(completed: false);
    }

    _uid = uid;
    _activeSession = session;
    _totalSeconds = totalSeconds;

    final ref = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('focus_sessions')
        .add(session.toJson());

    _sessionDocId = ref.id;

    // persist enough info to restore the session if the app gets killed
    await SessionPersistence.save(
      taskId: session.taskId,
      taskTitle: session.taskTitle,
      totalSeconds: totalSeconds,
      remainingSeconds: totalSeconds,
      sessionDocId: ref.id,
      uid: uid,
    );

    _startListening();
  }

  void _startListening() {
    _foregroundSub?.cancel();
    _foregroundSub = _eventChannel.receiveBroadcastStream().listen(
      (pkg) => _onForegroundChanged(pkg as String),
    );
  }

  Future<void> updatePersistence(
    int remainingSeconds, {
    bool isPaused = false,
  }) async {
    if (_activeSession == null || _sessionDocId == null || _uid == null) return;
    await SessionPersistence.save(
      taskId: _activeSession!.taskId,
      taskTitle: _activeSession!.taskTitle,
      totalSeconds: _totalSeconds,
      remainingSeconds: remainingSeconds,
      sessionDocId: _sessionDocId!,
      uid: _uid!,
      isPaused: isPaused,
    );
  }

  Future<FocusSession?> resumeSession(
    String sessionDocId,
    String uid,
    int totalSeconds,
  ) async {
    if (_activeSession != null) {
      await endSession(completed: false);
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('focus_sessions')
          .doc(sessionDocId)
          .get();

      if (!doc.exists || doc.data() == null) return null;

      _activeSession = FocusSession.fromJson(doc.data()!, doc.id);
      _sessionDocId = sessionDocId;
      _uid = uid;
      _totalSeconds = totalSeconds;

      _startListening();
      return _activeSession;
    } catch (e) {
      debugPrint('Failed to resume session: $e');
      return null;
    }
  }

  void _onForegroundChanged(String pkg) {
    if (pkg == 'com.example.donow_ui') return;

    final bad = distractingApps.contains(pkg);

    if (bad && !_isDistracted) {
      _isDistracted = true;
      _enteredDistractingAppAt = DateTime.now();
      _currentDistractingApp = pkg;
      _controller.add(pkg);
    } else if (!bad && _isDistracted) {
      _logEvent().then((_) => _clearDistraction());
    }
  }

  // called when user taps "Get Back to Work"
  Future<void> userDismissedOverlay() async {
    if (!_isDistracted) return;
    await _logEvent();
    try {
      await _methodChannel.invokeMethod('bringAppToFront');
    } catch (e) {
      debugPrint('bringAppToFront failed: $e');
    }
    _clearDistraction();
  }

  Future<void> _logEvent() async {
    if (_enteredDistractingAppAt == null ||
        _currentDistractingApp == null ||
        _uid == null ||
        _sessionDocId == null) {
      return;
    }

    final secs = DateTime.now().difference(_enteredDistractingAppAt!).inSeconds;
    final event = DistractionEvent(
      appName: _currentDistractingApp!,
      timestamp: _enteredDistractingAppAt!,
      durationSeconds: secs,
    );

    await FirebaseFirestore.instance
        .collection('users')
        .doc(_uid)
        .collection('focus_sessions')
        .doc(_sessionDocId)
        .update({
          'distractions': FieldValue.arrayUnion([event.toJson()]),
          'totalDistractedSeconds': FieldValue.increment(secs),
        });

    _activeSession = _activeSession?.copyWith(
      distractions: [...?_activeSession?.distractions, event],
    );
  }

  // returns the completed session so the caller can show stats on the completion screen
  Future<FocusSession?> endSession({bool completed = false}) async {
    _foregroundSub?.cancel();
    _foregroundSub = null;

    if (_isDistracted) await _logEvent();

    // clear persisted state — session is done regardless of outcome
    await SessionPersistence.clear();

    if (_uid == null || _sessionDocId == null || _activeSession == null) {
      _clearDistraction();
      return null;
    }

    // set sessionEnd first so actualDurationSeconds computes from real elapsed time,
    // not from plannedDurationMinutes
    final endedAt = DateTime.now();
    final withEnd = _activeSession!.copyWith(sessionEnd: endedAt);
    final score = withEnd.computeFocusScore();
    final finishedSession = withEnd.copyWith(
      focusScore: score,
      isCompleted: completed,
    );

    await FirebaseFirestore.instance
        .collection('users')
        .doc(_uid)
        .collection('focus_sessions')
        .doc(_sessionDocId)
        .update({
          'sessionEnd': Timestamp.fromDate(endedAt),
          'focusScore': score,
          'isCompleted': completed,
          'actualDurationSeconds': finishedSession.actualDurationSeconds,
          'actualFocusedMinutes': finishedSession.actualFocusedMinutes,
        });

    _activeSession = null;
    _sessionDocId = null;
    _uid = null;
    _clearDistraction();

    return finishedSession;
  }

  void resumeAfterPermissionGrant() {
    if (_activeSession != null) _startListening();
  }

  void _clearDistraction() {
    _isDistracted = false;
    _enteredDistractingAppAt = null;
    _currentDistractingApp = null;
  }

  void dispose() {
    _foregroundSub?.cancel();
    _controller.close();
  }
}
