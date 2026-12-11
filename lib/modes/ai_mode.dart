import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../gemini_service.dart';
import '../modes/ai_task.dart';
import '../modes/task.dart';
import '../services/firestore_service.dart';
import '../services/notification_service.dart';
import '../app_theme.dart';
import 'package:intl/intl.dart';

class AiMode extends StatefulWidget {
  const AiMode({super.key});

  @override
  State<AiMode> createState() => _AiModeState();
}

class _AiModeState extends State<AiMode> with TickerProviderStateMixin {
  final TextEditingController taskController = TextEditingController();
  final TextEditingController deadlineController = TextEditingController();
  final TextEditingController hoursController = TextEditingController();

  List<AiTask> aiTasks = [];
  bool isLoading = false;
  String? errorMessage;
  TimeOfDay? preferredStartTime;

  DateTime? _parseTime(DateTime baseDate, String? timeStr) {
    if (timeStr == null || timeStr.isEmpty) return null;
    try {
      final parsed = DateFormat("h:mm a").parseStrict(timeStr);
      return DateTime(
        baseDate.year,
        baseDate.month,
        baseDate.day,
        parsed.hour,
        parsed.minute,
      );
    } catch (_) {
      try {
        final parsed = DateFormat("HH:mm").parseStrict(timeStr);
        return DateTime(
          baseDate.year,
          baseDate.month,
          baseDate.day,
          parsed.hour,
          parsed.minute,
        );
      } catch (_) {
        return null;
      }
    }
  }

  Future<void> _selectDeadline(BuildContext context) async {
    final DateTime now = DateTime.now();
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: DateTime(now.year + 5),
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

    if (picked != null) {
      setState(() {
        deadlineController.text =
            "${picked.day.toString().padLeft(2, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.year}";
      });
    }
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: preferredStartTime ?? const TimeOfDay(hour: 9, minute: 0),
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
    if (picked != null) setState(() => preferredStartTime = picked);
  }

  Future<void> _generatePlan() async {
    FocusScope.of(context).unfocus();

    if (taskController.text.trim().isEmpty ||
        deadlineController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter task and deadline")),
      );
      return;
    }

    setState(() {
      isLoading = true;
      errorMessage = null;
    });

    try {
      final gemini = GeminiService();

      final startHint = preferredStartTime != null
          ? '${preferredStartTime!.hour.toString().padLeft(2, '0')}:${preferredStartTime!.minute.toString().padLeft(2, '0')}'
          : null;

      final generated = await gemini.generatePlan(
        [taskController.text.trim()],
        hoursPerDay: hoursController.text.trim(),
        deadlineDMY: deadlineController.text.trim(),
        preferredStartTime: startHint,
      );

      setState(() {
        aiTasks = generated;
        if (generated.isEmpty) {
          errorMessage = "Task cannot be completed in the given deadline.";
        }
      });
    } catch (e) {
      setState(() {
        errorMessage = e.toString();
        aiTasks = [];
      });
    } finally {
      setState(() => isLoading = false);
    }
  }

  void _addToTasks() async {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    final firestore = FirestoreService();
    if (aiTasks.isEmpty) return;

    final parentId = DateTime.now().millisecondsSinceEpoch.toString();

    final List<Task> subTaskList = aiTasks.map((aiTask) {
      final start = _parseTime(aiTask.date, aiTask.startTime);
      final end = _parseTime(aiTask.date, aiTask.endTime);
      final subId = DateTime.now().microsecondsSinceEpoch.toString();
      return Task(
        id: subId,
        title: aiTask.activity,
        deadline: aiTask.date,
        startTime: start,
        expectedEndTime: end,
        endTime: end,
        aiSuggested: true,
      );
    }).toList();

    final parentTask = Task(
      id: parentId,
      title: taskController.text.trim(),
      deadline: DateFormat("dd-MM-yyyy").parse(deadlineController.text.trim()),
      aiSuggested: true,
      expectedEndTime: subTaskList.isNotEmpty
          ? subTaskList.last.expectedEndTime
          : null,
      subTasks: subTaskList,
    );

    await firestore.addTask(uid, parentTask);

    int scheduled = 0;
    for (final sub in subTaskList) {
      if (sub.startTime != null && sub.id != null) {
        try {
          await NotificationService.scheduleFromTask(
            uid: uid,
            taskId: sub.id!,
            title: sub.title,
            startTime: sub.startTime!,
          );
          scheduled++;
        } catch (e) {
          debugPrint('Failed to schedule notification for ${sub.id}: $e');
        }
      }
    }

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          scheduled > 0
              ? "Plan added — $scheduled reminder${scheduled > 1 ? 's' : ''} scheduled"
              : "Plan added to tasks",
        ),
      ),
    );

    setState(() {
      aiTasks.clear();
      errorMessage = null;
    });
  }

  void _regenerate() => _generatePlan();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // task name
            TextField(
              controller: taskController,
              style: const TextStyle(color: AppTheme.textPrimary),
              decoration: InputDecoration(
                labelText: 'Task (e.g. Learn Python)',
                labelStyle: const TextStyle(color: AppTheme.textSecondary),
                filled: true,
                fillColor: AppTheme.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AppTheme.accent,
                    width: 1.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // deadline
            TextField(
              controller: deadlineController,
              readOnly: true,
              onTap: () => _selectDeadline(context),
              style: const TextStyle(color: AppTheme.textPrimary),
              decoration: InputDecoration(
                labelText: 'Select Deadline',
                labelStyle: const TextStyle(color: AppTheme.textSecondary),
                filled: true,
                fillColor: AppTheme.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AppTheme.accent,
                    width: 1.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // daily hours
            TextField(
              controller: hoursController,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: AppTheme.textPrimary),
              decoration: InputDecoration(
                labelText: 'Daily Hours (optional)',
                labelStyle: const TextStyle(color: AppTheme.textSecondary),
                filled: true,
                fillColor: AppTheme.card,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AppTheme.accent,
                    width: 1.5,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // start time — fits naturally alongside the other fields
            ElevatedButton(
              onPressed: () {
                FocusScope.of(context).unfocus();
                _pickStartTime();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: preferredStartTime != null
                    ? AppTheme.accent
                    : AppTheme.cardHigh,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: Colors.white.withOpacity(0.08)),
                ),
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(
                preferredStartTime != null
                    ? "Start at ${preferredStartTime!.format(context)}"
                    : "Pick Start Time (optional)",
                style: TextStyle(
                  color: preferredStartTime != null
                      ? Colors.white
                      : AppTheme.textMuted,
                ),
              ),
            ),
            const SizedBox(height: 24),

            // generate button
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.accent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  FocusScope.of(context).unfocus();
                  _generatePlan();
                },
                child: const Text(
                  'Generate Plan with AI',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // results
            if (isLoading)
              const Center(
                child: CircularProgressIndicator(color: AppTheme.accent),
              )
            else if (errorMessage != null) ...[
              const Divider(color: Colors.white12, thickness: 1),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.card,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  errorMessage!,
                  style: const TextStyle(color: Colors.redAccent, fontSize: 15),
                ),
              ),
            ] else if (aiTasks.isNotEmpty) ...[
              const Divider(color: Colors.white12, thickness: 1),
              const SizedBox(height: 10),
              const Text(
                "AI Suggested Schedule:",
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),

              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: aiTasks.length,
                itemBuilder: (context, index) {
                  final task = aiTasks[index];
                  return Container(
                    margin: const EdgeInsets.symmetric(vertical: 6),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.card,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withOpacity(0.06)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          task.activity,
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          "${task.date.day}-${task.date.month}-${task.date.year}",
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          "${task.startTime} – ${task.endTime}  (${task.totalDuration})",
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),

              const SizedBox(height: 20),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        side: BorderSide(color: Colors.white.withOpacity(0.15)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        FocusScope.of(context).unfocus();
                        _regenerate();
                      },
                      child: const Text("Regenerate"),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.accent,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        FocusScope.of(context).unfocus();
                        _addToTasks();
                      },
                      child: const Text("Add to Tasks"),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
