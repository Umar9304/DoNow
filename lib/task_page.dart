import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'services/firestore_service.dart';
import 'modes/task.dart';
import 'custom_drawer.dart';
import 'app_theme.dart';
import 'package:intl/intl.dart';

class TasksPage extends StatelessWidget {
  final FirestoreService _firestoreService = FirestoreService();

  TasksPage({super.key});

  String _formatDeadline(DateTime deadline) =>
      DateFormat("d MMM, h:mm a").format(deadline);

  String _formatStart(Task task) {
    if (task.startTime != null) {
      return DateFormat("h:mm a").format(task.startTime!);
    }
    if (task.aiSuggested) return "AI Suggested";
    return "Not Set";
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return const Scaffold(
        backgroundColor: AppTheme.bg,
        body: Center(
          child: Text(
            "Please log in",
            style: TextStyle(color: AppTheme.textSecondary),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        backgroundColor: AppTheme.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'My Tasks',
          style: TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.menu_rounded, color: AppTheme.textSecondary),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
      ),
      drawer: const CustomDrawer(),
      body: StreamBuilder<List<Task>>(
        stream: _firestoreService.getTasks(user.uid),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                color: AppTheme.accent,
                strokeWidth: 2,
              ),
            );
          }
          if (snapshot.hasError) {
            return const Center(
              child: Text(
                "Error loading tasks",
                style: TextStyle(color: Colors.redAccent),
              ),
            );
          }
          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.task_alt_rounded,
                    color: AppTheme.textMuted,
                    size: 52,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'No tasks yet',
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Add one from the Home tab',
                    style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
                  ),
                ],
              ),
            );
          }

          final tasks = snapshot.data!;
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            itemCount: tasks.length,
            itemBuilder: (context, index) => _TaskCard(
              task: tasks[index],
              uid: user.uid,
              firestoreService: _firestoreService,
              formatDeadline: _formatDeadline,
              formatStart: _formatStart,
              animationDelay: Duration(milliseconds: index * 60),
            ),
          );
        },
      ),
    );
  }
}

class _TaskCard extends StatefulWidget {
  final Task task;
  final String uid;
  final FirestoreService firestoreService;
  final String Function(DateTime) formatDeadline;
  final String Function(Task) formatStart;
  final Duration animationDelay;

  const _TaskCard({
    required this.task,
    required this.uid,
    required this.firestoreService,
    required this.formatDeadline,
    required this.formatStart,
    required this.animationDelay,
  });

  @override
  State<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<_TaskCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fade;
  late Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeOut));

    Future.delayed(widget.animationDelay, () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _showActions(BuildContext context, Task task, {Task? parent}) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ActionSheet(
        task: task,
        parent: parent,
        uid: widget.uid,
        firestoreService: widget.firestoreService,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;

    return FadeTransition(
      opacity: _fade,
      child: SlideTransition(
        position: _slide,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: AppTheme.glassCard(),
          child: task.subTasks.isNotEmpty
              ? _buildGroupCard(context, task)
              : _buildSingleCard(context, task),
        ),
      ),
    );
  }

  Widget _buildSingleCard(BuildContext context, Task task) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _showActions(context, task),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 3,
              height: 40,
              decoration: BoxDecoration(
                color: task.isCompleted
                    ? Colors.greenAccent.withOpacity(0.5)
                    : AppTheme.accent,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: TextStyle(
                      color: task.isCompleted
                          ? AppTheme.textMuted
                          : AppTheme.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      decoration: task.isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Due ${widget.formatDeadline(task.deadline)}  •  ${widget.formatStart(task)}',
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (task.aiSuggested)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppTheme.accentDim,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'AI',
                  style: TextStyle(
                    color: AppTheme.accentLight,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildGroupCard(BuildContext context, Task task) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
        childrenPadding: EdgeInsets.zero,
        iconColor: AppTheme.textSecondary,
        collapsedIconColor: AppTheme.textMuted,
        title: Row(
          children: [
            Container(
              width: 3,
              height: 40,
              decoration: BoxDecoration(
                color: AppTheme.accent,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${task.subTasks.length} subtasks  •  Due ${widget.formatDeadline(task.deadline)}',
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (task.aiSuggested)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(
                  color: AppTheme.accentDim,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'AI',
                  style: TextStyle(
                    color: AppTheme.accentLight,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            GestureDetector(
              onTap: () => _showActions(context, task),
              child: const Icon(
                Icons.more_vert,
                color: AppTheme.textSecondary,
                size: 20,
              ),
            ),
          ],
        ),
        children: [
          Divider(color: Colors.white.withOpacity(0.05), height: 1),
          ...task.subTasks.map((sub) => _buildSubtaskTile(context, sub, task)),
        ],
      ),
    );
  }

  Widget _buildSubtaskTile(BuildContext context, Task sub, Task parent) {
    return InkWell(
      onTap: () => _showActions(context, sub, parent: parent),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(34, 12, 16, 12),
        child: Row(
          children: [
            Icon(
              sub.isCompleted
                  ? Icons.check_circle_rounded
                  : Icons.circle_outlined,
              color: sub.isCompleted
                  ? Colors.greenAccent.withOpacity(0.7)
                  : AppTheme.textMuted,
              size: 16,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sub.title,
                    style: TextStyle(
                      color: sub.isCompleted
                          ? AppTheme.textMuted
                          : AppTheme.textSecondary,
                      fontSize: 14,
                      decoration: sub.isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    widget.formatDeadline(sub.deadline),
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionSheet extends StatelessWidget {
  final Task task;
  final Task? parent;
  final String uid;
  final FirestoreService firestoreService;

  const _ActionSheet({
    required this.task,
    required this.uid,
    required this.firestoreService,
    this.parent,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.textMuted,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              task.title,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            const Divider(color: AppTheme.cardHigh),
            _actionTile(
              icon: task.isCompleted
                  ? Icons.undo_rounded
                  : Icons.check_circle_outline_rounded,
              label: task.isCompleted ? 'Mark Incomplete' : 'Mark Complete',
              color: Colors.greenAccent,
              onTap: () async {
                Navigator.pop(context);
                if (parent != null) {
                  final updatedSub = task.copyWith(
                    isCompleted: !task.isCompleted,
                  );
                  await firestoreService.updateTask(
                    uid,
                    parent!.copyWith(
                      subTasks: parent!.subTasks
                          .map((t) => t.id == task.id ? updatedSub : t)
                          .toList(),
                    ),
                  );
                } else {
                  await firestoreService.updateTask(
                    uid,
                    task.copyWith(isCompleted: !task.isCompleted),
                  );
                }
              },
            ),
            _actionTile(
              icon: Icons.delete_outline_rounded,
              label: 'Delete',
              color: Colors.redAccent,
              onTap: () async {
                Navigator.pop(context);
                if (parent != null) {
                  await firestoreService.updateTask(
                    uid,
                    parent!.copyWith(
                      subTasks: parent!.subTasks
                          .where((t) => t.id != task.id)
                          .toList(),
                    ),
                  );
                } else if (task.id != null) {
                  await firestoreService.deleteTask(uid, task.id!);
                }
              },
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }

  Widget _actionTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 4),
          child: Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 14),
              Text(label, style: TextStyle(color: color, fontSize: 15)),
            ],
          ),
        ),
      ),
    );
  }
}
