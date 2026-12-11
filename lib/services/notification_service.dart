// lib/services/notification_service.dart
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import '../main.dart';
import '../modes/task.dart';
import '../focus_timer_page.dart';

class _PlatformPermissions {
  static const MethodChannel _channel = MethodChannel('donow/permissions');

  static Future<bool> ensureExactAlarmsAllowed() async {
    if (!Platform.isAndroid) return true;
    try {
      final result = await _channel.invokeMethod<bool>('requestExactAlarms');
      return result == true;
    } on PlatformException catch (e) {
      debugPrint('Platform error requesting exact alarms: $e');
      return false;
    } catch (e) {
      debugPrint('Unknown error requesting exact alarms: $e');
      return false;
    }
  }
}

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String _alarmChannelId = 'donow_alarm_channel';
  static const String _alarmChannelName = 'DoNow Alarms';

  static bool _isInited = false;

  static Future<void> init({required VoidCallback onPermissionsNeeded}) async {
    WidgetsFlutterBinding.ensureInitialized();
    tz.initializeTimeZones();

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    final initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse resp) async {
        await _handleNotificationResponse(resp);
      },
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    final androidChannel = AndroidNotificationChannel(
      _alarmChannelId,
      _alarmChannelName,
      description: 'Channel for DoNow alarm-style reminders',
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );

    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(androidChannel);

    _isInited = true;
    onPermissionsNeeded();
  }

  @pragma('vm:entry-point')
  static void notificationTapBackground(NotificationResponse response) {}

  static Future<void> scheduleFromTask({
    required String uid,
    required String taskId,
    required String title,
    required DateTime startTime,
  }) async {
    debugPrint('🔔 scheduleFromTask called for "$title" at $startTime');

    if (!_isInited) {
      debugPrint('❌ NOT INITIALIZED');
      return;
    }

    final ok = await _PlatformPermissions.ensureExactAlarmsAllowed();
    debugPrint('✅ Exact alarms allowed: $ok');
    if (!ok) return;

    final preDt = startTime.subtract(const Duration(minutes: 5));
    final now = DateTime.now();

    debugPrint('⏰ Now: $now');
    debugPrint('⏰ startTime: $startTime');
    debugPrint('⏰ startTime in future: ${startTime.isAfter(now)}');

    final int preId = _stableId('$taskId-pre');
    final int startId = _stableId('$taskId-start');

    await _plugin.cancel(preId);
    await _plugin.cancel(startId);

    if (preDt.isAfter(now)) {
      await _scheduleFullScreen(
        id: preId,
        title: title,
        body: 'Starts in 5 minutes at ${_formatTime(startTime)}',
        scheduledDate: preDt,
        payload: jsonEncode({
          'uid': uid,
          'taskId': taskId,
          'actionRoot': 'pre_ok',
        }),
        allowActions: false,
      );
      debugPrint('✅ Pre-alarm scheduled at $preDt');
    } else {
      debugPrint('⚠️ Pre-alarm skipped — already passed');
    }

    if (startTime.isAfter(now)) {
      await _scheduleFullScreen(
        id: startId,
        title: title,
        body: "It's time to start! Are you ready?",
        scheduledDate: startTime,
        payload: jsonEncode({
          'uid': uid,
          'taskId': taskId,
          'actionRoot': 'start_options',
        }),
        allowActions: true,
      );
      debugPrint('✅ Start alarm scheduled at $startTime');
    } else {
      debugPrint('⚠️ Start alarm skipped — already passed');
    }
  }

  static Future<void> scheduleTaskNotifications({
    required String uid,
    required String taskId,
  }) async {
    if (!_isInited) return;

    final ok = await _PlatformPermissions.ensureExactAlarmsAllowed();
    if (!ok) return;

    final docRef = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('tasks')
        .doc(taskId);

    final snapshot = await docRef.get();
    if (!snapshot.exists) return;

    final data = snapshot.data()!;
    final String title = (data['title'] as String?) ?? 'Task';

    final dynamic rawStart = data['startTime'];
    if (rawStart == null) {
      debugPrint('No startTime for task $taskId, skipping notification.');
      return;
    }

    DateTime startDt;
    if (rawStart is Timestamp) {
      startDt = rawStart.toDate();
    } else if (rawStart is int) {
      startDt = DateTime.fromMillisecondsSinceEpoch(rawStart);
    } else {
      debugPrint('Unrecognized startTime format for $taskId');
      return;
    }

    await scheduleFromTask(
      uid: uid,
      taskId: taskId,
      title: title,
      startTime: startDt,
    );
  }

  static Future<void> cancelTaskNotifications({required String taskId}) async {
    await _plugin.cancel(_stableId('$taskId-pre'));
    await _plugin.cancel(_stableId('$taskId-start'));
  }

  static Future<void> _scheduleFullScreen({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
    required String payload,
    required bool allowActions,
  }) async {
    final androidDetails = AndroidNotificationDetails(
      _alarmChannelId,
      _alarmChannelName,
      channelDescription: 'DoNow alarm channel',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      fullScreenIntent: true,
      enableVibration: true,
      actions: allowActions
          ? <AndroidNotificationAction>[
              AndroidNotificationAction(
                'ACTION_PLUS5',
                '+5 min',
                showsUserInterface: true,
                cancelNotification: false,
              ),
              AndroidNotificationAction(
                'ACTION_START',
                'Start task',
                showsUserInterface: true,
                cancelNotification: false,
              ),
            ]
          : null,
    );

    final details = NotificationDetails(android: androidDetails);
    final tzDate = tz.TZDateTime.from(scheduledDate, tz.local);

    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tzDate,
      details,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
      payload: payload,
    );
  }

  @pragma('vm:entry-point')
  static Future<void> _handleNotificationResponse(
    NotificationResponse resp,
  ) async {
    try {
      final raw = resp.payload;
      if (raw == null || raw.isEmpty) return;

      final Map<String, dynamic> payload = jsonDecode(raw);
      final String? uid = payload['uid'] as String?;
      final String? taskId = payload['taskId'] as String?;
      if (uid == null || taskId == null) return;

      final String? actionId = resp.actionId;

      if (actionId == 'ACTION_PLUS5') {
        await _applyPlusFive(uid, taskId);
        return;
      }

      // tapping the notification itself OR the "Start task" action both
      // open the timer — this is the main fix
      await _openTimerForTask(uid, taskId);
    } catch (e, st) {
      debugPrint('Error handling notif response: $e\n$st');
    }
  }

  // fetch the task and push FocusTimerPage via the global navigator key
  static Future<void> _openTimerForTask(String uid, String taskId) async {
    final doc = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('tasks')
        .doc(taskId)
        .get();

    if (!doc.exists) return;

    final task = Task.fromJson({...doc.data()!, 'id': doc.id});

    // cancel both notifications for this task now that the user is acting on it
    await _plugin.cancel(_stableId('$taskId-pre'));
    await _plugin.cancel(_stableId('$taskId-start'));

    // use the global navigator key so this works whether the app is in
    // foreground, background, or was just launched from the notification
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => FocusTimerPage(task: task)),
      (route) => false, // clear the stack so back doesn't go somewhere weird
    );
  }

  static Future<void> _applyPlusFive(String uid, String taskId) async {
    final docRef = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('tasks')
        .doc(taskId);

    DateTime newStart = DateTime.now().add(const Duration(minutes: 5));

    await FirebaseFirestore.instance.runTransaction((tx) async {
      final snap = await tx.get(docRef);
      if (!snap.exists) return;
      final data = snap.data()!;

      final dynamic rawStart = data['startTime'];
      DateTime currentStart = rawStart is Timestamp
          ? rawStart.toDate()
          : DateTime.now();
      newStart = currentStart.add(const Duration(minutes: 5));

      final dynamic rawEnd = data['expectedEndTime'];
      DateTime? newEnd = rawEnd is Timestamp
          ? rawEnd.toDate().add(const Duration(minutes: 5))
          : null;

      tx.update(docRef, {
        'startTime': Timestamp.fromDate(newStart),
        if (newEnd != null) 'expectedEndTime': Timestamp.fromDate(newEnd),
        if (newEnd != null) 'endTime': Timestamp.fromDate(newEnd),
      });
    });

    final int startId = _stableId('$taskId-start');
    await _plugin.cancel(startId);

    final doc = await docRef.get();
    final title = (doc.data()?['title'] as String?) ?? 'Task';

    await _scheduleFullScreen(
      id: startId,
      title: title,
      body: "It's time to start! Are you ready?",
      scheduledDate: newStart,
      payload: jsonEncode({
        'uid': uid,
        'taskId': taskId,
        'actionRoot': 'start_options',
      }),
      allowActions: true,
    );

    debugPrint(
      '✅ +5 min applied for $taskId. New start: ${_formatTime(newStart)}',
    );
  }

  // key used to pass launch-notification payload from main() to SplashScreen
  static const _kLaunchPayload = 'notif_launch_payload';

  // called in main() before runApp — stores the notification payload if the
  // app was opened by tapping a notification while it was completely closed
  static Future<void> checkLaunchNotification() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return;

    final payload = details.notificationResponse?.payload;
    if (payload == null || payload.isEmpty) return;

    // stash it so SplashScreen can pick it up after the video
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLaunchPayload, payload);
  }

  // called from SplashScreen — returns and clears any pending launch payload
  static Future<String?> consumeLaunchPayload() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = prefs.getString(_kLaunchPayload);
    await prefs.remove(_kLaunchPayload);
    return payload;
  }

  static int _stableId(String s) {
    int hash = 0;
    for (int i = 0; i < s.length; i++) {
      hash = ((hash << 5) - hash) + s.codeUnitAt(i);
      hash = hash & 0x7FFFFFFF;
    }
    return hash;
  }

  static String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}
