import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'app_theme.dart';
import 'home.dart';
import 'dart:io';

class PermissionSetupPage extends StatefulWidget {
  const PermissionSetupPage({super.key});

  @override
  State<PermissionSetupPage> createState() => _PermissionSetupPageState();
}

class _PermissionSetupPageState extends State<PermissionSetupPage> {
  static const _methodChannel = MethodChannel('donow/permissions');

  // track which ones are granted so the UI updates live
  bool _notifGranted = false;
  bool _exactAlarmGranted = false;
  bool _overlayGranted = false;
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    _checkAll();
  }

  Future<void> _checkAll() async {
    setState(() => _checking = true);

    final notif = await Permission.notification.isGranted;
    final overlay = await Permission.systemAlertWindow.isGranted;
    bool exactAlarm = true; // below Android 12 it's always allowed
    if (Platform.isAndroid) {
      try {
        final result = await _methodChannel.invokeMethod<bool>('checkExactAlarms');
        exactAlarm = result ?? true;
      } catch (_) {}
    }

    setState(() {
      _notifGranted = notif;
      _exactAlarmGranted = exactAlarm;
      _overlayGranted = overlay;
      _checking = false;
    });
  }

  bool get _allGranted => _notifGranted && _exactAlarmGranted && _overlayGranted;

  Future<void> _requestNotifications() async {
    final result = await Permission.notification.request();
    setState(() => _notifGranted = result.isGranted);
  }

  Future<void> _requestExactAlarms() async {
    try {
      await _methodChannel.invokeMethod('requestExactAlarms');
    } catch (_) {}
    // user comes back from settings — re-check
    await Future.delayed(const Duration(milliseconds: 500));
    await _checkAll();
  }

  Future<void> _requestOverlay() async {
    await Permission.systemAlertWindow.request();
    await Future.delayed(const Duration(milliseconds: 500));
    await _checkAll();
  }

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('permissions_setup_done', true);
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => HomePage()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: _checking
              ? const Center(child: CircularProgressIndicator(color: AppTheme.accent))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 48),

                    const Text(
                      'Before we start',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'DoNow needs a few permissions to keep you focused and remind you when it\'s time to work.',
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 15,
                        height: 1.5,
                      ),
                    ),

                    const SizedBox(height: 40),

                    _permissionTile(
                      icon: Icons.notifications_outlined,
                      title: 'Notifications',
                      description: 'Reminds you when a task is about to start.',
                      granted: _notifGranted,
                      onTap: _notifGranted ? null : _requestNotifications,
                    ),
                    const SizedBox(height: 12),

                    _permissionTile(
                      icon: Icons.alarm_outlined,
                      title: 'Exact Alarms',
                      description: 'Makes sure reminders fire at the exact right time, not just roughly.',
                      granted: _exactAlarmGranted,
                      onTap: _exactAlarmGranted ? null : _requestExactAlarms,
                      goesToSettings: true,
                    ),
                    const SizedBox(height: 12),

                    _permissionTile(
                      icon: Icons.picture_in_picture_outlined,
                      title: 'Display Over Other Apps',
                      description: 'Lets DoNow show a full-screen alert when your session starts.',
                      granted: _overlayGranted,
                      onTap: _overlayGranted ? null : _requestOverlay,
                      goesToSettings: true,
                    ),

                    const Spacer(),

                    // refresh button — useful after coming back from settings
                    TextButton(
                      onPressed: _checkAll,
                      child: const Text(
                        'Re-check permissions',
                        style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
                      ),
                    ),
                    const SizedBox(height: 8),

                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton(
                        onPressed: _finish,
                        style: AppTheme.primaryButton(),
                        child: Text(
                          _allGranted ? 'Get Started' : 'Continue Anyway',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _permissionTile({
    required IconData icon,
    required String title,
    required String description,
    required bool granted,
    required VoidCallback? onTap,
    bool goesToSettings = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: granted
              ? Colors.greenAccent.withOpacity(0.3)
              : Colors.white.withOpacity(0.07),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: granted
                  ? Colors.greenAccent.withOpacity(0.1)
                  : AppTheme.cardHigh,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              granted ? Icons.check_rounded : icon,
              color: granted ? Colors.greenAccent : AppTheme.textSecondary,
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: granted ? AppTheme.textPrimary : AppTheme.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  style: const TextStyle(
                    color: AppTheme.textMuted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (!granted)
            GestureDetector(
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: AppTheme.accent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  goesToSettings ? 'Open' : 'Allow',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            )
          else
            const Icon(Icons.check_circle_rounded, color: Colors.greenAccent, size: 22),
        ],
      ),
    );
  }
}
