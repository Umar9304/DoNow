import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../custom_drawer.dart';
import '../modes/focus_session.dart';
import '../app_theme.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  bool _loading = true;
  List<FocusSession> _sessions = [];
  int _completedTasks = 0;
  int _totalTasks = 0;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final sessionSnap = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('focus_sessions')
        .orderBy('actualStart', descending: false)
        .get();

    final taskSnap = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('tasks')
        .get();

    final sessions = sessionSnap.docs
        .map((d) => FocusSession.fromJson(d.data(), d.id))
        .toList();

    int completed = 0;
    int total = 0;
    for (final doc in taskSnap.docs) {
      final data = doc.data();
      total++;
      if (data['isCompleted'] == true) completed++;
      final subs = data['subTasks'] as List<dynamic>? ?? [];
      for (final sub in subs) {
        total++;
        if ((sub as Map<String, dynamic>)['isCompleted'] == true) completed++;
      }
    }

    setState(() {
      _sessions = sessions;
      _completedTasks = completed;
      _totalTasks = total;
      _loading = false;
    });
  }

  // --- computed stats ---

  // this week = Mon to today
  List<FocusSession> get _thisWeekSessions {
    final now = DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    final weekStart = DateTime(monday.year, monday.month, monday.day);
    return _sessions.where((s) => s.actualStart.isAfter(weekStart)).toList();
  }

  List<FocusSession> get _lastWeekSessions {
    final now = DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    final thisWeekStart = DateTime(monday.year, monday.month, monday.day);
    final lastWeekStart = thisWeekStart.subtract(const Duration(days: 7));
    return _sessions
        .where(
          (s) =>
              s.actualStart.isAfter(lastWeekStart) &&
              s.actualStart.isBefore(thisWeekStart),
        )
        .toList();
  }

  double _avgScore(List<FocusSession> sessions) {
    final done = sessions.where((s) => s.isCompleted).toList();
    if (done.isEmpty) return 0;
    return done.map((s) => s.focusScore).reduce((a, b) => a + b) / done.length;
  }

  // actual minutes spent across sessions (wall clock, not planned duration)
  int _totalMins(List<FocusSession> sessions) =>
      sessions.fold(0, (sum, s) => sum + (s.actualDurationSeconds ~/ 60));

  int get _totalFocusedMinutes =>
      _sessions.fold(0, (sum, s) => sum + s.actualFocusedMinutes);

  int get _totalDistractedMinutes =>
      _sessions.fold(0, (sum, s) => sum + (s.totalDistractedSeconds ~/ 60));

  // current streak
  int get _currentStreak {
    if (_sessions.isEmpty) return 0;
    final days =
        _sessions
            .where((s) => s.isCompleted)
            .map((s) => _dayKey(s.actualStart))
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));
    if (days.isEmpty) return 0;
    final today = _dayKey(DateTime.now());
    final yesterday = _dayKey(DateTime.now().subtract(const Duration(days: 1)));
    if (days.first != today && days.first != yesterday) return 0;
    int streak = 1;
    for (int i = 1; i < days.length; i++) {
      final prev = DateTime.parse(days[i - 1]);
      final curr = DateTime.parse(days[i]);
      if (prev.difference(curr).inDays == 1) {
        streak++;
      } else {
        break;
      }
    }
    return streak;
  }

  // personal best streak ever
  int get _bestStreak {
    if (_sessions.isEmpty) return 0;
    final days =
        _sessions
            .where((s) => s.isCompleted)
            .map((s) => _dayKey(s.actualStart))
            .toSet()
            .toList()
          ..sort();
    if (days.isEmpty) return 0;
    int best = 1;
    int current = 1;
    for (int i = 1; i < days.length; i++) {
      final prev = DateTime.parse(days[i - 1]);
      final curr = DateTime.parse(days[i]);
      if (curr.difference(prev).inDays == 1) {
        current++;
        if (current > best) best = current;
      } else {
        current = 1;
      }
    }
    return best;
  }

  // hour of day (0-23) → average focus score for completed sessions in that hour
  Map<int, double> get _scoreByHour {
    final hourScores = <int, List<double>>{};
    for (final s in _sessions.where((s) => s.isCompleted)) {
      final h = s.actualStart.hour;
      hourScores.putIfAbsent(h, () => []).add(s.focusScore);
    }
    return hourScores.map(
      (h, scores) =>
          MapEntry(h, scores.reduce((a, b) => a + b) / scores.length),
    );
  }

  // best 2-hour window based on average score
  String get _bestFocusTime {
    final byHour = _scoreByHour;
    if (byHour.isEmpty) return 'Not enough data';
    final best = byHour.entries.reduce((a, b) => a.value > b.value ? a : b);
    final h = best.key;
    final label = h == 0
        ? '12am'
        : h < 12
        ? '${h}am'
        : h == 12
        ? '12pm'
        : '${h - 12}pm';
    final end = h + 2;
    final endLabel = end >= 24
        ? '12am'
        : end < 12
        ? '${end}am'
        : end == 12
        ? '12pm'
        : '${end - 12}pm';
    return '$label – $endLabel';
  }

  // day of week (1=Mon .. 7=Sun) → avg procrastination delay in seconds
  Map<int, double> get _procrastinationByDay {
    final dayDelays = <int, List<int>>{};
    for (final s in _sessions) {
      final day = s.actualStart.weekday;
      dayDelays.putIfAbsent(day, () => []).add(s.procrastinationDelaySeconds);
    }
    return dayDelays.map(
      (d, delays) =>
          MapEntry(d, delays.reduce((a, b) => a + b) / delays.length),
    );
  }

  String get _worstProcrastinationDay {
    final byDay = _procrastinationByDay;
    if (byDay.isEmpty) return 'Not enough data';
    final worst = byDay.entries.reduce((a, b) => a.value > b.value ? a : b);
    const names = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return names[worst.key];
  }

  // last 14 days for the line chart, one score per day (avg of that day's sessions)
  List<_DayScore> get _last14DayScores {
    final result = <_DayScore>[];
    for (int i = 13; i >= 0; i--) {
      final day = DateTime.now().subtract(Duration(days: i));
      final key = _dayKey(day);
      final daySessions = _sessions
          .where((s) => _dayKey(s.actualStart) == key && s.isCompleted)
          .toList();
      final score = daySessions.isEmpty
          ? null
          : daySessions.map((s) => s.focusScore).reduce((a, b) => a + b) /
                daySessions.length;
      result.add(_DayScore(day: day, score: score));
    }
    return result;
  }

  // top 5 distracting apps with count + seconds
  List<_AppDistraction> get _topDistractingApps {
    final counts = <String, int>{};
    final secs = <String, int>{};
    for (final s in _sessions) {
      for (final d in s.distractions) {
        counts[d.appName] = (counts[d.appName] ?? 0) + 1;
        secs[d.appName] = (secs[d.appName] ?? 0) + d.durationSeconds;
      }
    }
    final apps =
        counts.keys
            .map(
              (pkg) => _AppDistraction(
                pkg: pkg,
                openCount: counts[pkg]!,
                totalSeconds: secs[pkg]!,
              ),
            )
            .toList()
          ..sort((a, b) => b.totalSeconds.compareTo(a.totalSeconds));
    return apps.take(5).toList();
  }

  // --- helpers ---

  String _dayKey(DateTime dt) =>
      '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

  String _fmtMinutes(int mins) {
    if (mins < 60) return '${mins}m';
    final h = mins ~/ 60;
    final m = mins % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }

  String _friendlyAppName(String pkg) {
    const names = {
      'com.instagram.android': 'Instagram',
      'com.snapchat.android': 'Snapchat',
      'com.zhiliaoapp.musically': 'TikTok',
      'com.twitter.android': 'Twitter / X',
      'com.facebook.katana': 'Facebook',
      'com.reddit.frontpage': 'Reddit',
      'com.google.android.youtube': 'YouTube',
      'com.whatsapp': 'WhatsApp',
      'com.discord': 'Discord',
      'com.netflix.mediaclient': 'Netflix',
      'com.spotify.music': 'Spotify',
      'com.pinterest': 'Pinterest',
      'com.tumblr': 'Tumblr',
      'com.linkedin.android': 'LinkedIn',
    };
    return names[pkg] ?? pkg;
  }

  Color _scoreColor(double score) {
    if (score >= 75) return Colors.greenAccent;
    if (score >= 50) return Colors.orangeAccent;
    return Colors.redAccent;
  }

  // --- build ---

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg,
      appBar: AppBar(
        backgroundColor: AppTheme.bg,
        elevation: 0,
        title: const Text(
          'Dashboard',
          style: TextStyle(color: AppTheme.textPrimary),
        ),
        leading: Builder(
          builder: (ctx) => IconButton(
            icon: const Icon(Icons.menu, color: AppTheme.textPrimary),
            onPressed: () => Scaffold.of(ctx).openDrawer(),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh, color: AppTheme.textMuted),
            onPressed: _loadData,
          ),
        ],
      ),
      drawer: const CustomDrawer(),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppTheme.textMuted),
            )
          : _sessions.isEmpty
          ? _buildEmptyState()
          : RefreshIndicator(
              onRefresh: _loadData,
              color: AppTheme.textPrimary,
              backgroundColor: AppTheme.cardHigh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                children: [
                  _buildWeeklyHeader(),
                  const SizedBox(height: 20),
                  _buildWeeklySummary(),
                  const SizedBox(height: 24),
                  _sectionTitle('Focus Score — Last 14 Days'),
                  const SizedBox(height: 12),
                  _buildLineChart(),
                  const SizedBox(height: 24),
                  _buildTimeSummary(),
                  const SizedBox(height: 24),
                  _buildStreakCard(),
                  const SizedBox(height: 24),
                  _sectionTitle('Best Focus Time'),
                  const SizedBox(height: 12),
                  _buildHourHeatmap(),
                  const SizedBox(height: 24),
                  _sectionTitle('Procrastination by Day'),
                  const SizedBox(height: 12),
                  _buildProcrastinationChart(),
                  const SizedBox(height: 24),
                  if (_topDistractingApps.isNotEmpty) ...[
                    _sectionTitle('Biggest Distractions'),
                    const SizedBox(height: 12),
                    _buildDistractingApps(),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildEmptyState() {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.bar_chart, color: AppTheme.textMuted, size: 64),
          SizedBox(height: 16),
          Text(
            'No data yet',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 18),
          ),
          SizedBox(height: 8),
          Text(
            'Complete a focus session to see your stats.',
            style: TextStyle(color: AppTheme.textMuted, fontSize: 14),
          ),
        ],
      ),
    );
  }

  // big weekly score at the top
  Widget _buildWeeklyHeader() {
    final score = _avgScore(_thisWeekSessions);
    final lastScore = _avgScore(_lastWeekSessions);
    final diff = score - lastScore;
    final hasData = _thisWeekSessions.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          const Text(
            'This Week',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Text(
            hasData ? '${score.toStringAsFixed(0)}%' : '--',
            style: TextStyle(
              color: hasData ? _scoreColor(score) : Colors.white24,
              fontSize: 56,
              fontWeight: FontWeight.bold,
              height: 1,
            ),
          ),
          const SizedBox(height: 8),
          if (hasData && _lastWeekSessions.isNotEmpty)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  diff >= 0 ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 14,
                  color: diff >= 0 ? Colors.greenAccent : Colors.redAccent,
                ),
                const SizedBox(width: 4),
                Text(
                  '${diff.abs().toStringAsFixed(0)}% vs last week',
                  style: TextStyle(
                    color: diff >= 0 ? Colors.greenAccent : Colors.redAccent,
                    fontSize: 13,
                  ),
                ),
              ],
            )
          else
            Text(
              hasData
                  ? 'No data from last week to compare'
                  : 'Start a session to see your score',
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 12),
            ),
        ],
      ),
    );
  }

  // this week vs last week quick stats
  Widget _buildWeeklySummary() {
    final thisWeek = _thisWeekSessions;
    final lastWeek = _lastWeekSessions;

    return Row(
      children: [
        _summaryCard(
          'Sessions',
          '${thisWeek.length}',
          'vs ${lastWeek.length} last week',
          Icons.play_circle_outline,
        ),
        const SizedBox(width: 10),
        _summaryCard(
          'Focus Time',
          _fmtMinutes(_totalMins(thisWeek)),
          'vs ${_fmtMinutes(_totalMins(lastWeek))} last week',
          Icons.timer_outlined,
        ),
        const SizedBox(width: 10),
        _summaryCard(
          'Tasks Done',
          '$_completedTasks',
          'of $_totalTasks total',
          Icons.check_circle_outline,
        ),
      ],
    );
  }

  Widget _summaryCard(String label, String value, String sub, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: AppTheme.card,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppTheme.textSecondary, size: 16),
            const SizedBox(height: 8),
            Text(
              value,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              style: const TextStyle(color: AppTheme.textMuted, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  // line chart for last 14 days
  Widget _buildLineChart() {
    final data = _last14DayScores;
    // only consider days that have data for scaling
    final withData = data.where((d) => d.score != null).toList();

    return Container(
      height: 160,
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: withData.isEmpty
          ? const Center(
              child: Text(
                'No completed sessions yet',
                style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
              ),
            )
          : CustomPaint(
              painter: _LineChartPainter(data),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${data.first.day.day}/${data.first.day.month}',
                        style: const TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 9,
                        ),
                      ),
                      Text(
                        '${data.last.day.day}/${data.last.day.month}',
                        style: const TextStyle(
                          color: Colors.white24,
                          fontSize: 9,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  // time summary — focused vs distracted
  Widget _buildTimeSummary() {
    final focused = _totalFocusedMinutes;
    final distracted = _totalDistractedMinutes;
    final total = focused + distracted;
    final ratio = total > 0 ? focused / total : 1.0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Time Summary',
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _timeLabel(
                'Focused',
                _fmtMinutes(focused),
                Colors.lightBlueAccent,
              ),
              _timeLabel(
                'Distracted',
                _fmtMinutes(distracted),
                Colors.redAccent,
              ),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 10,
              backgroundColor: Colors.redAccent.withOpacity(0.25),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Colors.lightBlueAccent,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            total > 0
                ? '${(ratio * 100).toStringAsFixed(0)}% of your recorded time was focused'
                : 'No sessions yet',
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _timeLabel(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 24,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  // current + best streak side by side
  Widget _buildStreakCard() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              children: [
                const Icon(
                  Icons.local_fire_department,
                  color: Colors.orange,
                  size: 28,
                ),
                const SizedBox(height: 8),
                Text(
                  '$_currentStreak',
                  style: const TextStyle(
                    color: Colors.orange,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Current Streak',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
                const Text(
                  'days',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          Container(width: 1, height: 70, color: AppTheme.textMuted),
          Expanded(
            child: Column(
              children: [
                const Icon(Icons.emoji_events, color: Colors.amber, size: 28),
                const SizedBox(height: 8),
                Text(
                  '$_bestStreak',
                  style: const TextStyle(
                    color: Colors.amber,
                    fontSize: 32,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Personal Best',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
                const Text(
                  'days',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // heatmap — hours 6am to 12am, colored by avg score
  Widget _buildHourHeatmap() {
    final byHour = _scoreByHour;
    final hours = List.generate(18, (i) => i + 6); // 6am to 11pm

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: hours.map((h) {
              final score = byHour[h];
              final color = score == null
                  ? Colors.white.withOpacity(0.05)
                  : _scoreColor(score).withOpacity(0.15 + (score / 100) * 0.7);
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: Tooltip(
                    message: score != null
                        ? '${_hourLabel(h)}: ${score.toStringAsFixed(0)}%'
                        : _hourLabel(h),
                    child: Container(
                      height: 36,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '6am',
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 10),
              ),
              Text(
                _bestFocusTime,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 11,
                ),
              ),
              Text(
                '11pm',
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 10),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            byHour.isEmpty
                ? 'Complete sessions to find your peak hours'
                : 'You focus best around $_bestFocusTime',
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
        ],
      ),
    );
  }

  String _hourLabel(int h) {
    if (h == 0) return '12am';
    if (h < 12) return '${h}am';
    if (h == 12) return '12pm';
    return '${h - 12}pm';
  }

  // bar chart — avg procrastination delay per day of week
  Widget _buildProcrastinationChart() {
    final byDay = _procrastinationByDay;
    const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final maxDelay = byDay.values.isEmpty
        ? 1.0
        : byDay.values.reduce((a, b) => a > b ? a : b);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: byDay.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No data yet',
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 100,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: List.generate(7, (i) {
                      final day = i + 1;
                      final delay = byDay[day] ?? 0;
                      final ratio = maxDelay > 0 ? delay / maxDelay : 0.0;
                      final isWorst =
                          byDay.isNotEmpty &&
                          byDay.entries
                                  .reduce((a, b) => a.value > b.value ? a : b)
                                  .key ==
                              day;

                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Container(
                                height: (ratio * 70).clamp(4.0, 70.0),
                                decoration: BoxDecoration(
                                  color: isWorst
                                      ? Colors.redAccent.withOpacity(0.8)
                                      : Colors.white.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                dayNames[i],
                                style: TextStyle(
                                  color: isWorst
                                      ? Colors.redAccent
                                      : AppTheme.textMuted,
                                  fontSize: 10,
                                  fontWeight: isWorst
                                      ? FontWeight.w600
                                      : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  byDay.isNotEmpty
                      ? 'You delay the most on ${_worstProcrastinationDay}s — try scheduling easier tasks that day'
                      : '',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildDistractingApps() {
    final apps = _topDistractingApps;
    if (apps.isEmpty) return const SizedBox.shrink();
    final maxSecs = apps.first.totalSeconds;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: apps.map((app) {
          final ratio = app.totalSeconds / maxSecs;
          final mins = app.totalSeconds ~/ 60;
          final secs = app.totalSeconds % 60;
          final timeStr = mins > 0 ? '${mins}m ${secs}s' : '${secs}s';

          return Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _friendlyAppName(app.pkg),
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    Row(
                      children: [
                        Text(
                          '${app.openCount}x',
                          style: const TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          timeStr,
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 6,
                    backgroundColor: Colors.white12,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Colors.redAccent.withOpacity(0.65),
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        color: AppTheme.textPrimary,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

// data classes used internally

class _DayScore {
  final DateTime day;
  final double? score;
  const _DayScore({required this.day, required this.score});
}

class _AppDistraction {
  final String pkg;
  final int openCount;
  final int totalSeconds;
  const _AppDistraction({
    required this.pkg,
    required this.openCount,
    required this.totalSeconds,
  });
}

// custom painter for the 14-day line chart
class _LineChartPainter extends CustomPainter {
  final List<_DayScore> data;

  _LineChartPainter(this.data);

  @override
  void paint(Canvas canvas, Size size) {
    final points = <Offset>[];
    final withData = data.where((d) => d.score != null).toList();
    if (withData.isEmpty) return;

    final chartHeight = size.height - 20; // leave room for labels at bottom
    final stepX = size.width / (data.length - 1);

    for (int i = 0; i < data.length; i++) {
      if (data[i].score == null) continue;
      final x = i * stepX;
      final y = chartHeight - (data[i].score! / 100) * chartHeight;
      points.add(Offset(x, y));
    }

    if (points.length < 2) return;

    // gradient fill under the line
    final fillPath = Path()..moveTo(points.first.dx, chartHeight);
    for (final p in points) {
      fillPath.lineTo(p.dx, p.dy);
    }
    fillPath.lineTo(points.last.dx, chartHeight);
    fillPath.close();

    final gradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.lightBlueAccent.withOpacity(0.3),
        Colors.lightBlueAccent.withOpacity(0.0),
      ],
    );

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = gradient.createShader(
          Rect.fromLTWH(0, 0, size.width, chartHeight),
        ),
    );

    // the line itself
    final linePaint = Paint()
      ..color = Colors.lightBlueAccent
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (int i = 1; i < points.length; i++) {
      linePath.lineTo(points[i].dx, points[i].dy);
    }
    canvas.drawPath(linePath, linePaint);

    // dots at each data point
    final dotPaint = Paint()..color = Colors.lightBlueAccent;
    for (final p in points) {
      canvas.drawCircle(p, 3, dotPaint);
    }
  }

  @override
  bool shouldRepaint(_LineChartPainter oldDelegate) => true;
}
