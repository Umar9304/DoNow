import 'package:shared_preferences/shared_preferences.dart';

// Saves just enough info to restore an active session when the app is killed
// and reopened. Cleared as soon as the session ends normally.
class SessionPersistence {
  static const _keyTaskId       = 'active_task_id';
  static const _keyTaskTitle    = 'active_task_title';
  static const _keyTotalSecs    = 'active_total_secs';
  static const _keyRemainSecs   = 'active_remain_secs';
  static const _keySavedAt      = 'active_saved_at_ms'; // epoch ms when we saved
  static const _keySessionDocId = 'active_session_doc_id';
  static const _keyUid          = 'active_uid';
  static const _keyIsPaused     = 'active_is_paused';

  // Call this when a session starts or when timer state changes
  static Future<void> save({
    required String taskId,
    required String taskTitle,
    required int totalSeconds,
    required int remainingSeconds,
    required String sessionDocId,
    required String uid,
    bool isPaused = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyTaskId, taskId);
    await prefs.setString(_keyTaskTitle, taskTitle);
    await prefs.setInt(_keyTotalSecs, totalSeconds);
    await prefs.setInt(_keyRemainSecs, remainingSeconds);
    await prefs.setInt(_keySavedAt, DateTime.now().millisecondsSinceEpoch);
    await prefs.setString(_keySessionDocId, sessionDocId);
    await prefs.setString(_keyUid, uid);
    await prefs.setBool(_keyIsPaused, isPaused);
  }

  // Call this when a session ends (completed or cancelled)
  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_keyTaskId);
    await prefs.remove(_keyTaskTitle);
    await prefs.remove(_keyTotalSecs);
    await prefs.remove(_keyRemainSecs);
    await prefs.remove(_keySavedAt);
    await prefs.remove(_keySessionDocId);
    await prefs.remove(_keyUid);
    await prefs.remove(_keyIsPaused);
  }

  // Returns a RestoredSession if there's an unfinished session, null otherwise.
  // Also calculates how many seconds have elapsed since the app was killed
  // so the timer can continue from the right point.
  static Future<RestoredSession?> load() async {
    final prefs = await SharedPreferences.getInstance();

    final taskId       = prefs.getString(_keyTaskId);
    final taskTitle    = prefs.getString(_keyTaskTitle);
    final totalSecs    = prefs.getInt(_keyTotalSecs);
    final remainSecs   = prefs.getInt(_keyRemainSecs);
    final savedAt      = prefs.getInt(_keySavedAt);
    final sessionDocId = prefs.getString(_keySessionDocId);
    final uid          = prefs.getString(_keyUid);
    final isPaused     = prefs.getBool(_keyIsPaused) ?? false;

    if (taskId == null || taskTitle == null || totalSecs == null ||
        savedAt == null || sessionDocId == null || uid == null) {
      return null;
    }

    // how long was the app gone?
    final elapsedSinceKill = DateTime.now().millisecondsSinceEpoch - savedAt;
    final elapsedSecs = (elapsedSinceKill / 1000).round();

    // use the saved remaining time (not totalSeconds) so distracted time
    // that already elapsed before the kill isn't double-counted as focused
    final savedRemain = remainSecs ?? totalSecs;
    
    // if it was paused when killed, the timer shouldn't have advanced
    final timeToSubtract = isPaused ? 0 : elapsedSecs;
    final remainingSecs = (savedRemain - timeToSubtract).clamp(0, totalSecs);

    return RestoredSession(
      taskId: taskId,
      taskTitle: taskTitle,
      totalSeconds: totalSecs,
      remainingSeconds: remainingSecs,
      sessionDocId: sessionDocId,
      uid: uid,
      isPaused: isPaused,
    );
  }
}

class RestoredSession {
  final String taskId;
  final String taskTitle;
  final int totalSeconds;
  final int remainingSeconds;
  final String sessionDocId;
  final String uid;
  final bool isPaused;

  const RestoredSession({
    required this.taskId,
    required this.taskTitle,
    required this.totalSeconds,
    required this.remainingSeconds,
    required this.sessionDocId,
    required this.uid,
    required this.isPaused,
  });
}
