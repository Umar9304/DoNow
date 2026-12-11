import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../modes/task.dart';
import '../services/firestore_service.dart';
import '../services/notification_service.dart';
import '../app_theme.dart';

class CustomMode extends StatefulWidget {
  const CustomMode({super.key});

  @override
  State<CustomMode> createState() => _CustomModeState();
}

class _CustomModeState extends State<CustomMode> {
  final _firestoreService = FirestoreService();

  final TextEditingController taskController = TextEditingController();
  final TextEditingController hoursController = TextEditingController();
  DateTimeRange? selectedRange;
  TimeOfDay? selectedTime;
  bool letAIChoose = false;
  bool isAnalysing =
      false; // true while reading focus_sessions to find best hour

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: now,
      lastDate: DateTime(now.year + 1),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppTheme.accent,
              onPrimary: Colors.white,
              surface: AppTheme.card,
              onSurface: AppTheme.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) setState(() => selectedRange = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppTheme.accent,
              onPrimary: Colors.white,
              surface: AppTheme.card,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        selectedTime = picked;
        letAIChoose = false;
      });
    }
  }

  // Reads the user's focus_sessions, buckets by hour, picks the hour
  // with the highest average focus score and lowest distraction time.
  // Falls back to 9am if there's not enough data yet.
  Future<void> _chooseAI() async {
    setState(() {
      isAnalysing = true;
      letAIChoose = true;
      selectedTime = null;
    });

    try {
      final uid = FirebaseAuth.instance.currentUser!.uid;
      final snap = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('focus_sessions')
          .where('isCompleted', isEqualTo: true)
          .orderBy('actualStart', descending: true)
          .limit(60) // last 60 sessions is plenty
          .get();

      // bucket[hour] = {totalScore, totalDistractedSecs, count}
      final Map<int, Map<String, num>> bucket = {};

      for (final doc in snap.docs) {
        final data = doc.data();
        final startTs = data['actualStart'];
        if (startTs == null) continue;

        final DateTime start = (startTs as Timestamp).toDate();
        final int hour = start.hour;
        final num score = (data['focusScore'] ?? 0) as num;
        final num distracted = (data['totalDistractedSeconds'] ?? 0) as num;

        bucket.putIfAbsent(
          hour,
          () => {'score': 0, 'distracted': 0, 'count': 0},
        );
        bucket[hour]!['score'] = bucket[hour]!['score']! + score;
        bucket[hour]!['distracted'] = bucket[hour]!['distracted']! + distracted;
        bucket[hour]!['count'] = bucket[hour]!['count']! + 1;
      }

      TimeOfDay best;

      if (bucket.isEmpty) {
        // no session data yet — default to 9am
        best = const TimeOfDay(hour: 9, minute: 0);
      } else {
        // score each hour: higher focus score + lower distraction = better
        // normalise both to 0-1 range then combine
        double bestRating = -1;
        int bestHour = 9;

        final maxScore = bucket.values
            .map((v) => v['score']! / v['count']!)
            .reduce((a, b) => a > b ? a : b);
        final maxDistracted = bucket.values
            .map((v) => v['distracted']! / v['count']!)
            .reduce((a, b) => a > b ? a : b);

        bucket.forEach((hour, v) {
          final count = v['count']!.toDouble();
          final avgScore = v['score']! / count;
          final avgDistracted = v['distracted']! / count;

          // normalise: focus score high is good, distracted low is good
          final normScore = maxScore > 0 ? avgScore / maxScore : 0;
          final normDistracted = maxDistracted > 0
              ? 1 - (avgDistracted / maxDistracted)
              : 1;

          // weight: focus score matters more than distraction
          final rating = (normScore * 0.7) + (normDistracted * 0.3);

          if (rating > bestRating) {
            bestRating = rating.toDouble();
            bestHour = hour;
          }
        });

        best = TimeOfDay(hour: bestHour, minute: 0);
      }

      if (!mounted) return;
      setState(() => selectedTime = best);

      // tell the user what we picked and why
      final label = bucket.isEmpty
          ? "No session data yet — defaulting to 9:00 AM"
          : "Best focus hour from your history: ${best.format(context)}";

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(label)));
    } catch (e) {
      debugPrint('AI time selection failed: $e');
      // something went wrong — just default quietly
      if (mounted) {
        setState(() => selectedTime = const TimeOfDay(hour: 9, minute: 0));
      }
    } finally {
      if (mounted) setState(() => isAnalysing = false);
    }
  }

  Future<void> _addTask() async {
    if (taskController.text.trim().isEmpty ||
        hoursController.text.trim().isEmpty ||
        selectedRange == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please fill all required fields"),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final uid = FirebaseAuth.instance.currentUser!.uid;
    final hours = int.tryParse(hoursController.text.trim()) ?? 1;

    DateTime? startDateTime;
    if (selectedTime != null) {
      final now = DateTime.now();
      startDateTime = DateTime(
        now.year,
        now.month,
        now.day,
        selectedTime!.hour,
        selectedTime!.minute,
      );
    }

    final taskId = DateTime.now().millisecondsSinceEpoch.toString();

    final task = Task(
      id: taskId,
      title: taskController.text.trim(),
      deadline: selectedRange!.end,
      startTime: startDateTime,
      expectedEndTime: startDateTime?.add(Duration(hours: hours)),
      endTime: startDateTime?.add(Duration(hours: hours)),
      aiSuggested: letAIChoose,
      isCompleted: false,
      inProgress: false,
      wastedTime: 0,
    );

    await _firestoreService.addTask(uid, task);

    if (startDateTime != null) {
      try {
        await NotificationService.scheduleFromTask(
          uid: uid,
          taskId: taskId,
          title: task.title,
          startTime: startDateTime,
        );
      } catch (e) {
        debugPrint('Notification scheduling failed: $e');
      }
    }

    taskController.clear();
    hoursController.clear();
    setState(() {
      selectedRange = null;
      selectedTime = null;
      letAIChoose = false;
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Task added"),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 12),

        TextField(
          controller: taskController,
          style: const TextStyle(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            filled: true,
            fillColor: AppTheme.card,
            hintText: "Task Title",
            hintStyle: const TextStyle(color: AppTheme.textMuted),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppTheme.accent, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 12),

        TextField(
          controller: hoursController,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            filled: true,
            fillColor: AppTheme.card,
            hintText: "Hours per day",
            hintStyle: const TextStyle(color: AppTheme.textMuted),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppTheme.accent, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 16),

        ElevatedButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            _pickDateRange();
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.cardHigh,
            foregroundColor: AppTheme.textPrimary,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: selectedRange != null
                    ? AppTheme.accent
                    : Colors.white.withOpacity(0.08),
                width: selectedRange != null ? 1.5 : 1,
              ),
            ),
            minimumSize: const Size.fromHeight(48),
          ),
          child: Text(
            selectedRange != null
                ? "${selectedRange!.start.toString().split(' ')[0]}  →  ${selectedRange!.end.toString().split(' ')[0]}"
                : "Pick Date Range",
            style: TextStyle(
              color: selectedRange != null
                  ? AppTheme.textPrimary
                  : AppTheme.textMuted,
            ),
          ),
        ),
        const SizedBox(height: 12),

        Row(
          children: [
            Expanded(
              child: ElevatedButton(
                onPressed: isAnalysing
                    ? null
                    : () {
                        FocusScope.of(context).unfocus();
                        _pickTime();
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: (!letAIChoose && selectedTime != null)
                      ? AppTheme.accent
                      : AppTheme.cardHigh,
                  foregroundColor: AppTheme.textPrimary,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.white.withOpacity(0.08)),
                  ),
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(
                  (!letAIChoose && selectedTime != null)
                      ? selectedTime!.format(context)
                      : "Pick Start Time",
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: ElevatedButton(
                onPressed: isAnalysing
                    ? null
                    : () {
                        FocusScope.of(context).unfocus();
                        _chooseAI();
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: letAIChoose
                      ? AppTheme.accent
                      : AppTheme.cardHigh,
                  foregroundColor: AppTheme.textPrimary,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.white.withOpacity(0.08)),
                  ),
                  minimumSize: const Size.fromHeight(48),
                ),
                child: isAnalysing
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Text(
                        letAIChoose && selectedTime != null
                            ? selectedTime!.format(context)
                            : "Let AI Choose",
                        style: const TextStyle(color: Colors.white),
                      ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: () {
              FocusScope.of(context).unfocus();
              _addTask();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              "Add Task",
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}
