import 'package:cloud_firestore/cloud_firestore.dart';

class DistractionEvent {
  final String appName;
  final DateTime timestamp;
  final int durationSeconds;

  DistractionEvent({
    required this.appName,
    required this.timestamp,
    required this.durationSeconds,
  });

  Map<String, dynamic> toJson() => {
    'appName': appName,
    'timestamp': Timestamp.fromDate(timestamp),
    'durationSeconds': durationSeconds,
  };

  factory DistractionEvent.fromJson(Map<String, dynamic> json) {
    return DistractionEvent(
      appName: json['appName'] ?? '',
      timestamp: (json['timestamp'] as Timestamp).toDate(),
      durationSeconds: json['durationSeconds'] ?? 0,
    );
  }
}

class FocusSession {
  final String? id;
  final String taskId;
  final String taskTitle;
  final DateTime scheduledStart;
  final DateTime actualStart;
  final DateTime? sessionEnd;
  final int plannedDurationMinutes;
  final List<DistractionEvent> distractions;
  final int procrastinationDelaySeconds;
  final double focusScore;
  final bool isCompleted;

  FocusSession({
    this.id,
    required this.taskId,
    required this.taskTitle,
    required this.scheduledStart,
    required this.actualStart,
    this.sessionEnd,
    required this.plannedDurationMinutes,
    this.distractions = const [],
    this.procrastinationDelaySeconds = 0,
    this.focusScore = 100.0,
    this.isCompleted = false,
  });

  int get totalDistractedSeconds =>
      distractions.fold(0, (sum, d) => sum + d.durationSeconds);

  // actual seconds spent in this session (wall clock, not planned)
  int get actualDurationSeconds {
    if (sessionEnd == null) return plannedDurationMinutes * 60;
    return sessionEnd!.difference(actualStart).inSeconds.clamp(0, 999999);
  }

  // actual focused minutes = actual time minus distracted time
  int get actualFocusedMinutes {
    final focused = actualDurationSeconds - totalDistractedSeconds;
    return (focused.clamp(0, actualDurationSeconds) / 60).round();
  }

  double computeFocusScore() {
    final elapsed = actualDurationSeconds;
    if (elapsed == 0) return 0.0;
    // score = how much of the actual session was focused (not distracted)
    final focused = (elapsed - totalDistractedSeconds).clamp(0, elapsed);
    return ((focused / elapsed) * 100).roundToDouble();
  }

  FocusSession copyWith({
    String? id,
    DateTime? sessionEnd,
    List<DistractionEvent>? distractions,
    double? focusScore,
    bool? isCompleted,
    int? procrastinationDelaySeconds,
  }) {
    return FocusSession(
      id: id ?? this.id,
      taskId: taskId,
      taskTitle: taskTitle,
      scheduledStart: scheduledStart,
      actualStart: actualStart,
      sessionEnd: sessionEnd ?? this.sessionEnd,
      plannedDurationMinutes: plannedDurationMinutes,
      distractions: distractions ?? this.distractions,
      procrastinationDelaySeconds:
          procrastinationDelaySeconds ?? this.procrastinationDelaySeconds,
      focusScore: focusScore ?? this.focusScore,
      isCompleted: isCompleted ?? this.isCompleted,
    );
  }

  Map<String, dynamic> toJson() => {
    'taskId': taskId,
    'taskTitle': taskTitle,
    'scheduledStart': Timestamp.fromDate(scheduledStart),
    'actualStart': Timestamp.fromDate(actualStart),
    'sessionEnd': sessionEnd != null ? Timestamp.fromDate(sessionEnd!) : null,
    'plannedDurationMinutes': plannedDurationMinutes,
    'distractions': distractions.map((d) => d.toJson()).toList(),
    'procrastinationDelaySeconds': procrastinationDelaySeconds,
    'focusScore': focusScore,
    'isCompleted': isCompleted,
    'totalDistractedSeconds': totalDistractedSeconds,
    // actual time spent so dashboard shows real numbers, not planned numbers
    'actualDurationSeconds': actualDurationSeconds,
    'actualFocusedMinutes': actualFocusedMinutes,
  };

  factory FocusSession.fromJson(Map<String, dynamic> json, String docId) {
    DateTime parseTs(dynamic v) => v is Timestamp ? v.toDate() : DateTime.now();

    return FocusSession(
      id: docId,
      taskId: json['taskId'] ?? '',
      taskTitle: json['taskTitle'] ?? '',
      scheduledStart: parseTs(json['scheduledStart']),
      actualStart: parseTs(json['actualStart']),
      sessionEnd: json['sessionEnd'] != null
          ? parseTs(json['sessionEnd'])
          : null,
      plannedDurationMinutes: json['plannedDurationMinutes'] ?? 0,
      distractions: (json['distractions'] as List<dynamic>? ?? [])
          .map((e) => DistractionEvent.fromJson(e as Map<String, dynamic>))
          .toList(),
      procrastinationDelaySeconds: json['procrastinationDelaySeconds'] ?? 0,
      focusScore: (json['focusScore'] as num?)?.toDouble() ?? 100.0,
      isCompleted: json['isCompleted'] == true,
    );
  }
}
