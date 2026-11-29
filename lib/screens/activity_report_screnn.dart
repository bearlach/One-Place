import 'dart:math' as math;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class ActivityReportScreen extends StatefulWidget {
  const ActivityReportScreen({super.key});

  @override
  State<ActivityReportScreen> createState() => _ActivityReportScreenState();
}

class _ActivityReportScreenState extends State<ActivityReportScreen> {
  Color get brown => AppColors.brown;
  Color get teal => AppColors.teal;
  Color get cream => AppColors.cream;
  Color get offWhite => AppColors.offWhite;

  String selectedPeriod = 'Weekly';

  // Data contoh
  final Map<String, Map<String, int>> reportData = {
    'Daily': {'done': 3, 'notDone': 1},
    'Weekly': {'done': 12, 'notDone': 3},
  };

  final List<Map<String, String>> emergencyHistory = [
    {
      'date': '20 Nov 2026',
      'time': '08:30 AM',
      'description': 'activity.emergency_activated',
    },
    {
      'date': '18 Nov 2026',
      'time': '07:15 PM',
      'description': 'activity.emergency_activated',
    },
  ];

  int get done => reportData[selectedPeriod]!['done']!;

  int get notDone => reportData[selectedPeriod]!['notDone']!;

  int get total => done + notDone;

  int get percentage => total == 0 ? 0 : ((done / total) * 100).round();

  String _periodLabel(String period) {
    switch (period) {
      case 'Daily':
        return 'activity.daily'.tr();
      case 'Weekly':
        return 'activity.weekly'.tr();
      default:
        return period;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: offWhite,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // HEADER
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 34,
                    ),
                    icon: Icon(
                      Icons.arrow_back_ios_new,
                      color: brown,
                      size: 17,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'home.feature_activity_report'.tr(),
                    style: TextStyle(
                      color: brown,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(width: 34),
                ],
              ),

              const SizedBox(height: 17),

              // ACTIVITY OVERVIEW
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'activity.overview'.tr(),
                    style: TextStyle(
                      color: brown,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: cream,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: ['Daily', 'Weekly'].map((period) {
                        final selected = selectedPeriod == period;

                        return GestureDetector(
                          onTap: () {
                            setState(() {
                              selectedPeriod = period;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: selected ? brown : Colors.transparent,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Text(
                              _periodLabel(period),
                              style: TextStyle(
                                color: selected ? Colors.white : brown,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 15),

              // ACTIVITY SCORE RING
              Center(
                child: SizedBox(
                  width: 195,
                  height: 195,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CustomPaint(
                        size: const Size(195, 195),
                        painter: ActivityRingPainter(
                          percentage: percentage,
                          brown: brown,
                          teal: teal,
                          cream: cream,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$percentage%',
                            style: TextStyle(
                              color: brown,
                              fontSize: 43,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            'activity.task_completion'.tr(),
                            style: TextStyle(
                              color: brown.withOpacity(0.7),
                              fontSize: 10,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Icon(
                            Icons.check_circle_outline,
                            color: teal,
                            size: 18,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 5),

              Center(
                child: Text(
                  'activity.tasks_completed'.tr(
                    namedArgs: {'done': '$done', 'total': '$total'},
                  ),
                  style: TextStyle(color: brown.withOpacity(0.7), fontSize: 10),
                ),
              ),

              const SizedBox(height: 18),

              // TODO REPORT
              Text(
                'activity.todo_report'.tr(),
                style: TextStyle(
                  color: brown,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),

              const SizedBox(height: 9),

              Row(
                children: [
                  Expanded(
                    child: _taskCard(
                      icon: Icons.check_circle_outline,
                      title: 'activity.completed'.tr(),
                      value: '$done',
                      color: teal,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: _taskCard(
                      icon: Icons.pending_actions,
                      title: 'activity.not_done'.tr(),
                      value: '$notDone',
                      color: cream,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 17),

              // EMERGENCY HISTORY
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'activity.emergency_history'.tr(),
                    style: TextStyle(
                      color: brown,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Icon(Icons.history, color: brown, size: 19),
                ],
              ),

              const SizedBox(height: 9),

              if (emergencyHistory.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: cream,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Text(
                    'activity.no_emergency_history'.tr(),
                    style: TextStyle(color: brown, fontSize: 10),
                  ),
                )
              else
                ...emergencyHistory.map((item) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 7),
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: cream,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: offWhite,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(
                            Icons.notifications_active_outlined,
                            color: brown,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item['description']!.tr(),
                                style: TextStyle(
                                  color: brown,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${item['date']} • ${item['time']}',
                                style: TextStyle(
                                  color: brown.withOpacity(0.7),
                                  fontSize: 9,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  // TASK CARD
  Widget _taskCard({
    required IconData icon,
    required String title,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: brown, size: 21),
          const SizedBox(height: 9),
          Text(
            title,
            style: TextStyle(
              color: brown,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              color: brown,
              fontSize: 25,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            'activity.tasks'.tr(),
            style: TextStyle(color: brown.withOpacity(0.7), fontSize: 9),
          ),
        ],
      ),
    );
  }
}

// ACTIVITY RING PAINTER
class ActivityRingPainter extends CustomPainter {
  final int percentage;
  final Color brown;
  final Color teal;
  final Color cream;

  ActivityRingPainter({
    required this.percentage,
    required this.brown,
    required this.teal,
    required this.cream,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    final radius = size.width / 2 - 18;

    final colors = [
      teal,
      AppColors.accent.withOpacity(0.65),
      AppColors.primary.withOpacity(0.45),
      AppColors.header,
    ];

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 19
      ..strokeCap = StrokeCap.round;

    final totalSweep = 2 * math.pi;
    const gap = 0.13;

    // Lingkaran warna dasar
    for (int i = 0; i < 4; i++) {
      final start = -math.pi / 2 + i * (totalSweep / 4);

      paint.color = colors[i];

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        totalSweep / 4 - gap,
        false,
        paint,
      );
    }

    // Progress
    final progressSweep = totalSweep * (percentage / 100);

    paint.color = brown;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      progressSweep,
      false,
      paint,
    );

    // Titik ujung progress
    final angle = -math.pi / 2 + progressSweep;

    final dotPosition = Offset(
      center.dx + radius * math.cos(angle),
      center.dy + radius * math.sin(angle),
    );

    canvas.drawCircle(dotPosition, 5, Paint()..color = brown);
  }

  @override
  bool shouldRepaint(covariant ActivityRingPainter oldDelegate) {
    return oldDelegate.percentage != percentage;
  }
}
