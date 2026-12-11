import 'package:flutter/material.dart';
import 'custom_drawer.dart';
import 'task_page.dart';
import 'app_theme.dart';

class CompletionPage extends StatefulWidget {
  final String? taskTitle;
  final double? focusScore;
  final int? distractionCount;
  final int? focusedMinutes;
  // raw seconds so we can display short sessions properly
  final int? focusedSeconds;

  const CompletionPage({
    super.key,
    this.taskTitle,
    this.focusScore,
    this.distractionCount,
    this.focusedMinutes,
    this.focusedSeconds,
  });

  @override
  State<CompletionPage> createState() => _CompletionPageState();
}

class _CompletionPageState extends State<CompletionPage>
    with TickerProviderStateMixin {
  late AnimationController _heroCtrl;
  late AnimationController _statsCtrl;
  late AnimationController _btnCtrl;
  late Animation<double> _heroFade;
  late Animation<double> _heroScale;
  late Animation<double> _statsFade;
  late Animation<Offset> _statsSlide;
  late Animation<double> _btnFade;

  @override
  void initState() {
    super.initState();

    _heroCtrl = AnimationController(
      duration: const Duration(milliseconds: 700),
      vsync: this,
    );
    _statsCtrl = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _btnCtrl = AnimationController(
      duration: const Duration(milliseconds: 400),
      vsync: this,
    );

    _heroFade = CurvedAnimation(parent: _heroCtrl, curve: Curves.easeOut);
    _heroScale = Tween<double>(
      begin: 0.75,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _heroCtrl, curve: Curves.easeOutBack));
    _statsFade = CurvedAnimation(parent: _statsCtrl, curve: Curves.easeOut);
    _statsSlide = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _statsCtrl, curve: Curves.easeOut));
    _btnFade = CurvedAnimation(parent: _btnCtrl, curve: Curves.easeOut);

    _heroCtrl.forward();
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) _statsCtrl.forward();
    });
    Future.delayed(const Duration(milliseconds: 600), () {
      if (mounted) _btnCtrl.forward();
    });
  }

  @override
  void dispose() {
    _heroCtrl.dispose();
    _statsCtrl.dispose();
    _btnCtrl.dispose();
    super.dispose();
  }

  Color get _scoreColor {
    final s = widget.focusScore ?? 0;
    if (s >= 75) return const Color(0xFF4ADE80);
    if (s >= 50) return const Color(0xFFFBBF24);
    return const Color(0xFFF87171);
  }

  String get _scoreMessage {
    final s = widget.focusScore ?? 0;
    if (s >= 90) return 'Outstanding.';
    if (s >= 75) return 'Solid work.';
    if (s >= 50) return 'Not bad, keep going.';
    if (s > 0) return 'Rough one. Tomorrow is fresh.';
    return 'Session ended.';
  }

  // shows seconds for short sessions, minutes for longer ones
  String _fmtTime(int totalSecs) {
    if (totalSecs < 60) return '${totalSecs}s';
    final h = totalSecs ~/ 3600;
    final m = (totalSecs % 3600) ~/ 60;
    final s = totalSecs % 60;
    if (h > 0) return m > 0 ? '${h}h ${m}m' : '${h}h';
    if (s > 0) return '${m}m ${s}s';
    return '${m}m';
  }

  @override
  Widget build(BuildContext context) {
    final hasSession = widget.focusScore != null;

    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        backgroundColor: AppTheme.surface,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Session Complete',
          style: TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w600,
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
      body: hasSession ? _buildSummary() : _buildEmpty(),
    );
  }

  Widget _buildSummary() {
    // use raw seconds if available, otherwise convert minutes
    final totalSecs =
        widget.focusedSeconds ?? ((widget.focusedMinutes ?? 0) * 60);

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 48, 24, 48),
      children: [
        // score circle
        FadeTransition(
          opacity: _heroFade,
          child: ScaleTransition(
            scale: _heroScale,
            child: Column(
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    // outer glow ring
                    Container(
                      width: 148,
                      height: 148,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: _scoreColor.withOpacity(0.25),
                            blurRadius: 48,
                            spreadRadius: 8,
                          ),
                        ],
                      ),
                    ),
                    // circle
                    Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _scoreColor.withOpacity(0.08),
                        border: Border.all(
                          color: _scoreColor.withOpacity(0.4),
                          width: 2,
                        ),
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${widget.focusScore!.toInt()}',
                              style: TextStyle(
                                color: _scoreColor,
                                fontSize: 48,
                                fontWeight: FontWeight.w800,
                                height: 1,
                              ),
                            ),
                            Text(
                              'score',
                              style: TextStyle(
                                color: _scoreColor.withOpacity(0.6),
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  _scoreMessage,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (widget.taskTitle != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    widget.taskTitle!,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 13,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),

        const SizedBox(height: 40),

        // stat cards
        FadeTransition(
          opacity: _statsFade,
          child: SlideTransition(
            position: _statsSlide,
            child: Row(
              children: [
                _statCard(
                  icon: Icons.timer_outlined,
                  label: 'Focused',
                  value: _fmtTime(totalSecs),
                  color: AppTheme.accentLight,
                ),
                const SizedBox(width: 10),
                _statCard(
                  icon: Icons.phone_android_rounded,
                  label: 'Distractions',
                  value: '${widget.distractionCount ?? 0}x',
                  color: const Color(0xFFFBBF24),
                ),
                const SizedBox(width: 10),
                _statCard(
                  icon: Icons.track_changes_rounded,
                  label: 'Score',
                  value: '${widget.focusScore!.toInt()}%',
                  color: _scoreColor,
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 40),

        // back button
        FadeTransition(
          opacity: _btnFade,
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton(
              onPressed: () => Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => TasksPage()),
                (route) => false,
              ),
              style: AppTheme.primaryButton(),
              child: const Text(
                'Back to Tasks',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.check_circle_outline_rounded,
              color: AppTheme.textMuted,
              size: 64,
            ),
            const SizedBox(height: 20),
            const Text(
              'No session yet',
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Complete a focus session to see your results here.',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 14),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: () => Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => TasksPage()),
                  (route) => false,
                ),
                style: AppTheme.primaryButton(),
                child: const Text('Go to Tasks'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _statCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
        decoration: AppTheme.glassCard(),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 10),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
