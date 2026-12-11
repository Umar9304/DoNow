import 'package:cloud_firestore/cloud_firestore.dart'; // for Timestamp

class Task {
  final String? id;
  final String title;
  final DateTime deadline;
  final DateTime? startTime;
  final DateTime? expectedEndTime;
  final DateTime? endTime;
  final bool isCompleted;
  final bool inProgress;
  final int wastedTime;
  final bool aiSuggested;
  final List<Task> subTasks;

  Task({
    this.id,
    required this.title,
    required this.deadline,
    this.startTime,
    this.expectedEndTime,
    this.endTime,
    this.isCompleted = false,
    this.inProgress = false,
    this.wastedTime = 0,
    this.aiSuggested = false,
    this.subTasks = const [],
  });

  /// ✅ Convert Task to Firestore-friendly JSON (Timestamps for all dates)
  Map<String, dynamic> toJson() {
    return {
      "id": id,
      "title": title,
      "deadline": Timestamp.fromDate(deadline),
      "startTime": startTime != null ? Timestamp.fromDate(startTime!) : null,
      "expectedEndTime": expectedEndTime != null
          ? Timestamp.fromDate(expectedEndTime!)
          : null,
      "endTime": endTime != null ? Timestamp.fromDate(endTime!) : null,
      "isCompleted": isCompleted,
      "inProgress": inProgress,
      "wastedTime": wastedTime,
      "aiSuggested": aiSuggested,
      "subTasks": subTasks.map((t) => t.toJson()).toList(),
    };
  }

  /// ✅ Parse Firestore JSON (Timestamps → DateTime)
  factory Task.fromJson(Map<String, dynamic> json) {
    DateTime? parseDate(dynamic value) {
      if (value == null) return null;
      if (value is Timestamp) return value.toDate();
      if (value is DateTime) return value;
      if (value is String) return DateTime.tryParse(value);
      return null;
    }

    return Task(
      id: json["id"]?.toString(),
      title: (json["title"] ?? "Untitled").toString(),
      deadline: parseDate(json["deadline"]) ?? DateTime.now(),
      startTime: parseDate(json["startTime"]),
      expectedEndTime: parseDate(json["expectedEndTime"]),
      endTime: parseDate(json["endTime"]),
      isCompleted: json["isCompleted"] == true,
      inProgress: json["inProgress"] == true,
      wastedTime: (json["wastedTime"] ?? 0) is int
          ? json["wastedTime"]
          : int.tryParse(json["wastedTime"].toString()) ?? 0,
      aiSuggested: json["aiSuggested"] == true,
      subTasks: (json["subTasks"] as List<dynamic>? ?? [])
          .map((e) => e is Map<String, dynamic> ? Task.fromJson(e) : null)
          .whereType<Task>()
          .toList(),
    );
  }

  /// ✅ Create Task from Firestore doc
  factory Task.fromFirestore(Map<String, dynamic> data, String docId) {
    return Task.fromJson({...data, "id": docId});
  }

  /// ✅ Copy with optional changes
  Task copyWith({
    String? id,
    String? title,
    DateTime? deadline,
    DateTime? startTime,
    DateTime? expectedEndTime,
    DateTime? endTime,
    bool? isCompleted,
    bool? inProgress,
    int? wastedTime,
    bool? aiSuggested,
    List<Task>? subTasks,
  }) {
    return Task(
      id: id ?? this.id,
      title: title ?? this.title,
      deadline: deadline ?? this.deadline,
      startTime: startTime ?? this.startTime,
      expectedEndTime: expectedEndTime ?? this.expectedEndTime,
      endTime: endTime ?? this.endTime,
      isCompleted: isCompleted ?? this.isCompleted,
      inProgress: inProgress ?? this.inProgress,
      wastedTime: wastedTime ?? this.wastedTime,
      aiSuggested: aiSuggested ?? this.aiSuggested,
      subTasks: subTasks ?? this.subTasks,
    );
  }

  @override
  String toString() =>
      "Task(id: $id, title: $title, subTasks: ${subTasks.length})";

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is Task && id != null && id == other.id);

  @override
  int get hashCode => id?.hashCode ?? Object.hashAll([title, deadline]);
}
