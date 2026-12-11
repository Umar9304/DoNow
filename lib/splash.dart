import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'home.dart';
import 'login.dart';
import 'focus_timer_page.dart';
import 'modes/task.dart';
import 'services/session_persistence.dart';
import 'services/notification_service.dart';
import 'permission_setup_page.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  late VideoPlayerController _controller;
  bool _isNavigated = false;

  @override
  void initState() {
    super.initState();

    _controller = VideoPlayerController.asset("assets/intro.mp4")
      ..initialize().then((_) {
        if (mounted) setState(() {});
        _controller.play();
      });

    _controller.addListener(() {
      if (mounted &&
          !_isNavigated &&
          _controller.value.isInitialized &&
          _controller.value.position >= _controller.value.duration) {
        _isNavigated = true;
        _navigateAfterSplash();
      }
    });
  }

  Future<void> _navigateAfterSplash() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      _go(LoginPage());
      return;
    }

    // first launch — show the permission setup page before anything else
    final prefs = await SharedPreferences.getInstance();
    final setupDone = prefs.getBool('permissions_setup_done') ?? false;
    if (!setupDone) {
      _go(const PermissionSetupPage());
      return;
    }

    // priority 1: notification tap that launched the app from closed state
    final launchPayload = await NotificationService.consumeLaunchPayload();
    if (launchPayload != null && launchPayload.isNotEmpty) {
      try {
        final Map<String, dynamic> payload = jsonDecode(launchPayload);
        final String? taskId = payload['taskId'] as String?;
        if (taskId != null) {
          final task = await _fetchTask(user.uid, taskId, 'Task');
          if (mounted) {
            _go(FocusTimerPage(task: task));
            return;
          }
        }
      } catch (e) {
        debugPrint('Failed to parse launch payload: $e');
      }
    }

    // priority 2: session that was running when the app was killed
    final saved = await SessionPersistence.load();
    if (saved != null && saved.remainingSeconds > 0) {
      final task = await _fetchTask(user.uid, saved.taskId, saved.taskTitle);
      if (mounted) {
        _go(
          FocusTimerPage(
            task: task,
            restoredSession: saved,
          ),
        );
        return;
      }
    }

    _go(HomePage());
  }

  // fetch the task document — if it's gone for some reason, build a minimal
  // Task object from the saved title so the timer still works
  Future<Task> _fetchTask(
    String uid,
    String taskId,
    String fallbackTitle,
  ) async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('tasks')
          .doc(taskId)
          .get();

      if (doc.exists && doc.data() != null) {
        return Task.fromJson({...doc.data()!, 'id': doc.id});
      }
    } catch (e) {
      debugPrint('Could not fetch task for session restore: $e');
    }

    // fallback — just enough for the timer to run
    return Task(
      id: taskId,
      title: fallbackTitle,
      deadline: DateTime.now().add(const Duration(hours: 24)),
    );
  }

  void _go(Widget page) {
    Navigator.pushReplacement(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 600),
        pageBuilder: (_, animation, __) => page,
        transitionsBuilder: (_, animation, __, child) {
          final tween = Tween(
            begin: const Offset(0.0, 1.0),
            end: Offset.zero,
          ).chain(CurveTween(curve: Curves.easeInOut));
          return SlideTransition(
            position: animation.drive(tween),
            child: FadeTransition(opacity: animation, child: child),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: _controller.value.isInitialized
            ? SizedBox.expand(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: _controller.value.size.width,
                    height: _controller.value.size.height,
                    child: VideoPlayer(_controller),
                  ),
                ),
              )
            : const CircularProgressIndicator(color: Colors.white),
      ),
    );
  }
}
