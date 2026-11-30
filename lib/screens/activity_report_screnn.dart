import 'package:easy_localization/easy_localization.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/activity_report_service.dart';
import '../services/premium_gate.dart';
import '../theme/app_theme.dart';

enum _ReportPeriod { last7Days, last30Days, last90Days, custom }

class ActivityReportScreen extends StatefulWidget {
  const ActivityReportScreen({super.key, this.roomId, this.roomName});

  final dynamic roomId;
  final String? roomName;

  @override
  State<ActivityReportScreen> createState() => _ActivityReportScreenState();
}

class _ActivityReportScreenState extends State<ActivityReportScreen> {
  Color get brown => AppColors.brown;
  Color get teal => AppColors.teal;
  Color get cream => AppColors.cream;
  Color get offWhite => AppColors.offWhite;
  Color get accent => AppColors.accent;

  bool _loadingContext = true;
  bool _loadingReport = false;
  String? _error;
  bool _accessDenied = false;

  ActivityRoomContext? _roomContext;
  ActivityChildOption? _selectedChild;
  _ReportPeriod _period = _ReportPeriod.last7Days;
  DateTimeRange? _customRange;
  String _taskCategoryFilter = 'all';
  ActivityReportData? _report;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() {
      _loadingContext = true;
      _error = null;
      _accessDenied = false;
    });

    try {
      final ctx = await ActivityReportService.loadRoomContext(
        roomId: widget.roomId,
        roomName: widget.roomName,
      );
      if (!mounted) return;

      final selected =
          _selectedChild != null &&
              ctx.children.any((c) => c.idUser == _selectedChild!.idUser)
          ? ctx.children.firstWhere((c) => c.idUser == _selectedChild!.idUser)
          : (ctx.children.isNotEmpty ? ctx.children.first : null);

      setState(() {
        _roomContext = ctx;
        _selectedChild = selected;
        _loadingContext = false;
        if (!ctx.isPremium && _period != _ReportPeriod.last7Days) {
          _period = _ReportPeriod.last7Days;
          _customRange = null;
        }
      });

      if (ctx.isParent && selected != null) {
        await _loadReport();
      }
    } catch (e) {
      debugPrint('Gagal memuat konteks laporan aktivitas: $e');
      if (!mounted) return;
      setState(() {
        _loadingContext = false;
        _error = 'activity.load_failed'.tr();
      });
    }
  }

  ({DateTime from, DateTime to}) _resolveDateRange() {
    final now = DateTime.now();
    final endOfToday = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
    switch (_period) {
      case _ReportPeriod.last7Days:
        final start = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 6));
        return (from: start, to: endOfToday);
      case _ReportPeriod.last30Days:
        final start = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 29));
        return (from: start, to: endOfToday);
      case _ReportPeriod.last90Days:
        final start = DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 89));
        return (from: start, to: endOfToday);
      case _ReportPeriod.custom:
        final range = _customRange;
        if (range == null) {
          final start = DateTime(
            now.year,
            now.month,
            now.day,
          ).subtract(const Duration(days: 6));
          return (from: start, to: endOfToday);
        }
        final start = DateTime(
          range.start.year,
          range.start.month,
          range.start.day,
        );
        final end = DateTime(
          range.end.year,
          range.end.month,
          range.end.day,
          23,
          59,
          59,
          999,
        );
        return (from: start, to: end);
    }
  }

  Future<void> _loadReport() async {
    final child = _selectedChild;
    if (child == null) return;

    setState(() {
      _loadingReport = true;
      _error = null;
      _accessDenied = false;
    });

    try {
      final range = _resolveDateRange();
      final data = await ActivityReportService.fetchReport(
        childId: child.idUser,
        from: range.from,
        to: range.to,
      );
      if (!mounted) return;
      setState(() {
        _report = data;
        _loadingReport = false;
      });
    } catch (e) {
      debugPrint('Gagal memuat laporan aktivitas: $e');
      if (!mounted) return;
      if (ActivityReportService.isAccessDenied(e)) {
        setState(() {
          _accessDenied = true;
          _loadingReport = false;
        });
        return;
      }
      setState(() {
        _error = 'activity.load_failed'.tr();
        _loadingReport = false;
      });
    }
  }

  Future<void> _promptUpgrade() async {
    final ctx = _roomContext;
    if (ctx == null || ctx.roomId == null) return;
    final upgraded = await showPremiumRequiredDialog(
      context,
      roomId: ctx.roomId,
      roomName: ctx.roomName,
      isParent: ctx.isParent,
      message: 'activity.premium_required_body'.tr(),
    );
    if (upgraded && mounted) {
      await _init();
    }
  }

  Future<void> _selectPeriod(_ReportPeriod target) async {
    final isPremium = _roomContext?.isPremium ?? false;
    if (target != _ReportPeriod.last7Days && !isPremium) {
      await _promptUpgrade();
      return;
    }

    if (target == _ReportPeriod.custom) {
      final now = DateTime.now();
      final initial =
          _customRange ??
          DateTimeRange(
            start: DateTime(
              now.year,
              now.month,
              now.day,
            ).subtract(const Duration(days: 13)),
            end: DateTime(now.year, now.month, now.day),
          );
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(now.year - 2),
        lastDate: DateTime(now.year, now.month, now.day),
        initialDateRange: initial,
        builder: (context, child) => Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(primary: brown),
          ),
          child: child!,
        ),
      );
      if (picked == null || !mounted) return;
      setState(() {
        _customRange = picked;
        _period = _ReportPeriod.custom;
      });
      await _loadReport();
      return;
    }

    if (_period == target) return;
    setState(() => _period = target);
    await _loadReport();
  }

  String _formatDuration(double? minutes) {
    return ActivityReportService.formatDurationMinutes(
      minutes,
      minuteUnit: 'activity.unit_minute'.tr(),
      hourUnit: 'activity.unit_hour'.tr(),
      dayUnit: 'activity.unit_day'.tr(),
    );
  }

  String _formatRangeLabel() {
    final locale = context.locale.languageCode;
    final range = _resolveDateRange();
    final fmt = DateFormat('d MMM yyyy', locale);
    final shortFmt = DateFormat('d MMM', locale);
    if (range.from.year == range.to.year) {
      return '${shortFmt.format(range.from)} - ${fmt.format(range.to)}';
    }
    return '${fmt.format(range.from)} - ${fmt.format(range.to)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: offWhite,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 16, 12),
      decoration: BoxDecoration(
        color: cream,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(22),
          bottomRight: Radius.circular(22),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Icon(Icons.arrow_back_ios_new, color: brown, size: 18),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'home.feature_activity_report'.tr(),
                  style: GoogleFonts.kanit(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: brown,
                  ),
                ),
                if (_roomContext != null && _roomContext!.roomName.isNotEmpty)
                  Text(
                    _roomContext!.roomName,
                    style: GoogleFonts.kanit(
                      fontSize: 10.5,
                      color: Colors.black54,
                    ),
                  ),
              ],
            ),
          ),
          if (_roomContext?.isParent == true && _selectedChild != null)
            IconButton(
              onPressed: _loadingReport ? null : _loadReport,
              icon: Icon(Icons.refresh_rounded, color: brown, size: 20),
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loadingContext) {
      return Center(child: CircularProgressIndicator(color: brown));
    }

    final ctx = _roomContext;
    if (ctx == null || ctx.roomId == null) {
      return _buildCenteredMessage(
        icon: Icons.home_outlined,
        title: 'activity.no_room_title'.tr(),
        subtitle: 'activity.no_room_body'.tr(),
      );
    }

    if (!ctx.isParent || _accessDenied) {
      return _buildCenteredMessage(
        icon: Icons.lock_outline_rounded,
        title: 'activity.parents_only_title'.tr(),
        subtitle: 'activity.parents_only_body'.tr(),
      );
    }

    if (ctx.children.isEmpty) {
      return _buildCenteredMessage(
        icon: Icons.child_care_rounded,
        title: 'activity.no_children_title'.tr(),
        subtitle: 'activity.no_children_body'.tr(),
      );
    }

    return RefreshIndicator(
      color: brown,
      onRefresh: _loadReport,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          _buildChildSelector(ctx.children),
          const SizedBox(height: 12),
          _buildPeriodSelector(ctx.isPremium),
          if (!ctx.isPremium) ...[
            const SizedBox(height: 10),
            _buildFreeTierBanner(),
          ],
          const SizedBox(height: 14),
          if (_loadingReport)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator(color: brown)),
            )
          else if (_error != null)
            _buildErrorCard()
          else if (_report != null)
            ..._buildReportContent(_report!),
        ],
      ),
    );
  }

  Widget _buildCenteredMessage({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: cream, shape: BoxShape.circle),
              child: Icon(icon, size: 30, color: brown),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: GoogleFonts.kanit(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.kanit(
                fontSize: 12,
                color: Colors.black54,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(Icons.error_outline_rounded, size: 34, color: brown),
          const SizedBox(height: 8),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: GoogleFonts.kanit(fontSize: 12, color: Colors.black54),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _loadReport,
            child: Text(
              'meal.retry'.tr(),
              style: GoogleFonts.kanit(fontSize: 12, color: brown),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChildSelector(List<ActivityChildOption> children) {
    if (children.length == 1) {
      final child = children.first;
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            _childAvatar(child, radius: 16),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'activity.child_report_for'.tr(namedArgs: {'name': child.name}),
                style: GoogleFonts.kanit(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: children.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final child = children[index];
          final selected = _selectedChild?.idUser == child.idUser;
          return GestureDetector(
            onTap: () async {
              if (selected) return;
              setState(() => _selectedChild = child);
              await _loadReport();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: selected ? brown : Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: selected ? brown : Colors.grey.shade300,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _childAvatar(child, radius: 13),
                  const SizedBox(width: 8),
                  Text(
                    child.name,
                    style: GoogleFonts.kanit(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : Colors.black87,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _childAvatar(ActivityChildOption child, {required double radius}) {
    final initial = child.name.isNotEmpty ? child.name[0].toUpperCase() : '?';
    if (child.photoUrl != null && child.photoUrl!.isNotEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: cream,
        backgroundImage: NetworkImage(child.photoUrl!),
      );
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: cream,
      child: Text(
        initial,
        style: GoogleFonts.kanit(
          fontSize: radius * 0.85,
          fontWeight: FontWeight.w700,
          color: brown,
        ),
      ),
    );
  }

  Widget _buildPeriodSelector(bool isPremium) {
    final options = [
      (_ReportPeriod.last7Days, 'activity.period_7d'.tr(), false),
      (_ReportPeriod.last30Days, 'activity.period_30d'.tr(), !isPremium),
      (_ReportPeriod.last90Days, 'activity.period_90d'.tr(), !isPremium),
      (_ReportPeriod.custom, 'activity.period_custom'.tr(), !isPremium),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: options.map((entry) {
              final (period, label, locked) = entry;
              final selected = _period == period;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => _selectPeriod(period),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? brown : Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: selected ? brown : Colors.grey.shade300,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (locked) ...[
                          Icon(
                            Icons.lock_rounded,
                            size: 12,
                            color: selected ? Colors.white : accent,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Text(
                          label,
                          style: GoogleFonts.kanit(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: selected ? Colors.white : brown,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _formatRangeLabel(),
          style: GoogleFonts.kanit(fontSize: 10.5, color: Colors.black54),
        ),
      ],
    );
  }

  Widget _buildFreeTierBanner() {
    return GestureDetector(
      onTap: _promptUpgrade,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: cream,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Icon(Icons.workspace_premium_rounded, color: brown, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'activity.free_limit_banner'.tr(),
                style: GoogleFonts.kanit(fontSize: 10.5, color: brown),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'premium.upgrade'.tr(),
              style: GoogleFonts.kanit(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: brown,
                decoration: TextDecoration.underline,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildReportContent(ActivityReportData report) {
    final summary = report.summary;
    return [
      _buildSummarySection(summary),
      const SizedBox(height: 14),
      _buildInteractionStrip(summary),
      const SizedBox(height: 16),
      _buildCategoryComparisonSection(report.categories, report.isPremium),
      const SizedBox(height: 16),
      _buildDailyCompletedChart(report.dailyCompleted),
      const SizedBox(height: 16),
      _buildTasksSection(report.tasks),
      const SizedBox(height: 16),
      _buildEmergencySection(summary.emergencyCount, report.emergencies),
    ];
  }

  Widget _buildSummarySection(ActivityReportSummary s) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'activity.overview'.tr(),
                style: GoogleFonts.kanit(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: brown,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: teal.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${s.completionRatePct.round()}% ${'activity.completed'.tr()}',
                  style: GoogleFonts.kanit(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: brown,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.25,
            children: [
              _summaryTile(
                label: 'activity.total_tasks'.tr(),
                value: '${s.totalTasks}',
                color: cream,
                icon: Icons.assignment_rounded,
              ),
              _summaryTile(
                label: 'activity.completed'.tr(),
                value: '${s.completedTasks}',
                color: teal.withValues(alpha: 0.22),
                icon: Icons.check_circle_outline_rounded,
              ),
              _summaryTile(
                label: 'activity.not_done'.tr(),
                value: '${s.notDoneTasks}',
                color: Colors.orange.shade50,
                icon: Icons.pending_actions_rounded,
              ),
              _summaryTile(
                label: 'activity.same_day_short'.tr(),
                value: '${s.sameDayCount}',
                color: Colors.green.shade50,
                icon: Icons.bolt_rounded,
              ),
              _summaryTile(
                label: 'activity.over_one_day_short'.tr(),
                value: '${s.overOneDayCount}',
                color: Colors.amber.shade50,
                icon: Icons.schedule_rounded,
              ),
              _summaryTile(
                label: 'activity.avg_duration'.tr(),
                value: _formatDuration(s.avgDurationMinutes),
                color: Colors.blue.shade50,
                icon: Icons.timer_outlined,
                smallValue: true,
              ),
            ],
          ),
          if (s.waitingVerificationTasks > 0) ...[
            const SizedBox(height: 8),
            Text(
              'activity.waiting_verification_note'.tr(
                namedArgs: {'count': '${s.waitingVerificationTasks}'},
              ),
              style: GoogleFonts.kanit(fontSize: 10.5, color: Colors.black54),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summaryTile({
    required String label,
    required String value,
    required Color color,
    required IconData icon,
    bool smallValue = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, size: 15, color: brown),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.kanit(
              fontSize: smallValue ? 12.5 : 17,
              fontWeight: FontWeight.w700,
              color: brown,
            ),
          ),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.kanit(
              fontSize: 9.5,
              height: 1.1,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInteractionStrip(ActivityReportSummary s) {
    return Row(
      children: [
        Expanded(
          child: _miniStatCard(
            icon: Icons.chat_bubble_outline_rounded,
            label: 'activity.chat_sent'.tr(),
            value: '${s.chatCount}',
            tint: teal.withValues(alpha: 0.16),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _miniStatCard(
            icon: Icons.photo_library_outlined,
            label: 'activity.gallery_uploads'.tr(),
            value: '${s.galleryCount}',
            tint: cream,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _miniStatCard(
            icon: Icons.warning_amber_rounded,
            label: 'activity.emergency_count'.tr(),
            value: '${s.emergencyCount}',
            tint: Colors.red.shade50,
            iconColor: Colors.red.shade700,
          ),
        ),
      ],
    );
  }

  Widget _miniStatCard({
    required IconData icon,
    required String label,
    required String value,
    required Color tint,
    Color? iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: tint,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: iconColor ?? brown),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: GoogleFonts.kanit(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Colors.black87,
                  ),
                ),
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.kanit(
                    fontSize: 9.5,
                    height: 1.1,
                    color: Colors.black54,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryComparisonSection(
    List<ActivityCategoryStats> categories,
    bool isPremium,
  ) {
    final school = categories.firstWhere(
      (c) => c.kategori == 'sekolah',
      orElse: () => const ActivityCategoryStats(
        kategori: 'sekolah',
        total: 0,
        completed: 0,
        waitingVerification: 0,
        notDone: 0,
        sameDayCount: 0,
        overOneDayCount: 0,
        avgDurationMinutes: null,
        sameDayRatePct: null,
        completionRatePct: 0,
      ),
    );
    final home = categories.firstWhere(
      (c) => c.kategori == 'rumah',
      orElse: () => const ActivityCategoryStats(
        kategori: 'rumah',
        total: 0,
        completed: 0,
        waitingVerification: 0,
        notDone: 0,
        sameDayCount: 0,
        overOneDayCount: 0,
        avgDurationMinutes: null,
        sameDayRatePct: null,
        completionRatePct: 0,
      ),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'activity.category_comparison'.tr(),
            style: GoogleFonts.kanit(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: brown,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _categoryMetricCard(
                  title: 'todo.category_school'.tr(),
                  stats: school,
                  accentColor: teal,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _categoryMetricCard(
                  title: 'todo.category_home'.tr(),
                  stats: home,
                  accentColor: brown,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (!isPremium)
            _buildLockedChartTeaser()
          else if (school.total == 0 && home.total == 0)
            _buildEmptyChartBox('activity.empty_tasks'.tr())
          else
            _buildCategoryBarChart(school, home),
        ],
      ),
    );
  }

  Widget _categoryMetricCard({
    required String title,
    required ActivityCategoryStats stats,
    required Color accentColor,
  }) {
    final onTimeText = stats.sameDayRatePct == null
        ? '—'
        : '${stats.sameDayRatePct!.round()}%';
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: offWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                title,
                style: GoogleFonts.kanit(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.black87,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'activity.category_done_ratio'.tr(
              namedArgs: {
                'done': '${stats.completed}',
                'total': '${stats.total}',
              },
            ),
            style: GoogleFonts.kanit(fontSize: 10.5, color: Colors.black87),
          ),
          Text(
            'activity.category_avg_duration'.tr(
              namedArgs: {'duration': _formatDuration(stats.avgDurationMinutes)},
            ),
            style: GoogleFonts.kanit(fontSize: 10, color: Colors.black54),
          ),
          Text(
            'activity.category_same_day_pct'.tr(
              namedArgs: {'pct': onTimeText},
            ),
            style: GoogleFonts.kanit(fontSize: 10, color: Colors.black54),
          ),
        ],
      ),
    );
  }

  Widget _buildLockedChartTeaser() {
    return GestureDetector(
      onTap: _promptUpgrade,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: offWhite,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          children: [
            Icon(Icons.bar_chart_rounded, color: accent, size: 24),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'activity.premium_full_charts_hint'.tr(),
                style: GoogleFonts.kanit(fontSize: 11, color: Colors.black87),
              ),
            ),
            Icon(Icons.lock_rounded, color: brown, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryBarChart(
    ActivityCategoryStats school,
    ActivityCategoryStats home,
  ) {
    final maxVal = [
      school.completed,
      school.notDone,
      home.completed,
      home.notDone,
      1,
    ].reduce((a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _legendDot(teal, 'activity.completed'.tr()),
            const SizedBox(width: 12),
            _legendDot(Colors.orange.shade300, 'activity.not_done'.tr()),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 165,
          child: BarChart(
            BarChartData(
              maxY: maxVal.toDouble() + 1,
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: maxVal <= 4 ? 1 : (maxVal / 4).ceilToDouble(),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    interval: maxVal <= 4 ? 1 : (maxVal / 4).ceilToDouble(),
                    getTitlesWidget: (value, meta) => Text(
                      '${value.toInt()}',
                      style: GoogleFonts.kanit(
                        fontSize: 9.5,
                        color: Colors.black45,
                      ),
                    ),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    getTitlesWidget: (value, meta) {
                      final label = value.toInt() == 0
                          ? 'todo.category_school'.tr()
                          : 'todo.category_home'.tr();
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          label,
                          style: GoogleFonts.kanit(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.black87,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              barGroups: [
                BarChartGroupData(
                  x: 0,
                  barsSpace: 6,
                  barRods: [
                    BarChartRodData(
                      toY: school.completed.toDouble(),
                      color: teal,
                      width: 18,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    BarChartRodData(
                      toY: school.notDone.toDouble(),
                      color: Colors.orange.shade300,
                      width: 18,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ],
                ),
                BarChartGroupData(
                  x: 1,
                  barsSpace: 6,
                  barRods: [
                    BarChartRodData(
                      toY: home.completed.toDouble(),
                      color: teal,
                      width: 18,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    BarChartRodData(
                      toY: home.notDone.toDouble(),
                      color: Colors.orange.shade300,
                      width: 18,
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDailyCompletedChart(List<ActivityDailyCompleted> daily) {
    final totalCompleted = daily.fold<int>(0, (sum, d) => sum + d.completed);
    final maxY = daily.fold<int>(
      1,
      (max, d) => d.completed > max ? d.completed : max,
    );
    final labelStep = daily.length <= 7
        ? 1
        : daily.length <= 15
        ? 3
        : daily.length <= 35
        ? 6
        : 15;
    final locale = context.locale.languageCode;
    final dayFormat = DateFormat('d/M', locale);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'activity.daily_completed_chart'.tr(),
                  style: GoogleFonts.kanit(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: brown,
                  ),
                ),
              ),
              _legendDot(teal, 'todo.category_school'.tr()),
              const SizedBox(width: 8),
              _legendDot(brown, 'todo.category_home'.tr()),
            ],
          ),
          const SizedBox(height: 12),
          if (daily.isEmpty || totalCompleted == 0)
            _buildEmptyChartBox('activity.empty_completed_chart'.tr())
          else
            SizedBox(
              height: 185,
              child: BarChart(
                BarChartData(
                  maxY: maxY.toDouble() + 1,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
                    horizontalInterval: maxY <= 4
                        ? 1
                        : (maxY / 4).ceilToDouble(),
                  ),
                  borderData: FlBorderData(show: false),
                  barTouchData: BarTouchData(
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipItem: (group, groupIndex, rod, rodIndex) {
                        final item = daily[group.x];
                        return BarTooltipItem(
                          '${DateFormat('d MMM', locale).format(item.date)}\n${item.completed} ${'activity.completed'.tr()}',
                          GoogleFonts.kanit(fontSize: 10, color: Colors.white),
                        );
                      },
                    ),
                  ),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        interval: maxY <= 4 ? 1 : (maxY / 4).ceilToDouble(),
                        getTitlesWidget: (value, meta) => Text(
                          '${value.toInt()}',
                          style: GoogleFonts.kanit(
                            fontSize: 9.5,
                            color: Colors.black45,
                          ),
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 24,
                        getTitlesWidget: (value, meta) {
                          final idx = value.toInt();
                          if (idx < 0 || idx >= daily.length) {
                            return const SizedBox.shrink();
                          }
                          final show =
                              idx % labelStep == 0 || idx == daily.length - 1;
                          if (!show) return const SizedBox.shrink();
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              dayFormat.format(daily[idx].date),
                              style: GoogleFonts.kanit(
                                fontSize: 9,
                                color: Colors.black54,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: List.generate(daily.length, (i) {
                    final item = daily[i];
                    final rodWidth = daily.length <= 10
                        ? 16.0
                        : daily.length <= 31
                        ? 6.0
                        : 2.5;
                    return BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: item.completed.toDouble(),
                          width: rodWidth,
                          borderRadius: BorderRadius.circular(3),
                          rodStackItems: [
                            BarChartRodStackItem(
                              0,
                              item.sekolah.toDouble(),
                              teal,
                            ),
                            BarChartRodStackItem(
                              item.sekolah.toDouble(),
                              item.completed.toDouble(),
                              brown,
                            ),
                          ],
                        ),
                      ],
                    );
                  }),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: GoogleFonts.kanit(fontSize: 10, color: Colors.black54),
        ),
      ],
    );
  }

  Widget _buildEmptyChartBox(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 14),
      decoration: BoxDecoration(
        color: offWhite,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: GoogleFonts.kanit(fontSize: 11.5, color: Colors.black45),
      ),
    );
  }

  Widget _buildTasksSection(List<ActivityTaskItem> tasks) {
    final filtered = _taskCategoryFilter == 'all'
        ? tasks
        : tasks.where((t) => t.kategori == _taskCategoryFilter).toList();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'activity.task_list_title'.tr(),
                  style: GoogleFonts.kanit(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: brown,
                  ),
                ),
              ),
              _categoryFilterChip('all', 'activity.filter_all'.tr()),
              const SizedBox(width: 6),
              _categoryFilterChip('sekolah', 'todo.category_school'.tr()),
              const SizedBox(width: 6),
              _categoryFilterChip('rumah', 'todo.category_home'.tr()),
            ],
          ),
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            _buildEmptyChartBox('activity.empty_tasks'.tr())
          else
            ...filtered.map(_buildTaskRow),
        ],
      ),
    );
  }

  Widget _categoryFilterChip(String value, String label) {
    final selected = _taskCategoryFilter == value;
    return GestureDetector(
      onTap: () => setState(() => _taskCategoryFilter = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? brown : offWhite,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          label,
          style: GoogleFonts.kanit(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : Colors.black54,
          ),
        ),
      ),
    );
  }

  Widget _buildTaskRow(ActivityTaskItem task) {
    final locale = context.locale.languageCode;
    final dateFmt = DateFormat('d MMM yyyy, HH:mm', locale);

    final (bucketLabel, bucketBg, bucketFg) = switch (task.durationBucket) {
      'same_day' => (
        'activity.duration_same_day'.tr(),
        Colors.green.shade50,
        Colors.green.shade800,
      ),
      'over_one_day' => (
        'activity.duration_over_one_day'.tr(),
        Colors.orange.shade50,
        Colors.orange.shade800,
      ),
      'unknown' => (
        'activity.duration_unknown'.tr(),
        Colors.grey.shade100,
        Colors.black54,
      ),
      _ => (
        'activity.not_done'.tr(),
        cream,
        brown,
      ),
    };

    final statusLabel = switch (task.status) {
      'selesai' => 'todo.status_done'.tr(),
      'menunggu_verifikasi' => 'todo.status_waiting_verification'.tr(),
      _ => 'todo.status_not_done'.tr(),
    };

    final categoryLabel = task.kategori == 'sekolah'
        ? 'todo.category_school'.tr()
        : 'todo.category_home'.tr();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: offWhite,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  task.judul,
                  style: GoogleFonts.kanit(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: bucketBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  bucketLabel,
                  style: GoogleFonts.kanit(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: bucketFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                '$categoryLabel · $statusLabel',
                style: GoogleFonts.kanit(fontSize: 10, color: Colors.black54),
              ),
              if (task.durationMinutes != null)
                Text(
                  '• ${_formatDuration(task.durationMinutes)}',
                  style: GoogleFonts.kanit(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: brown,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'activity.task_created_at'.tr(
              namedArgs: {'date': dateFmt.format(task.createdAt)},
            ),
            style: GoogleFonts.kanit(fontSize: 9.5, color: Colors.black45),
          ),
        ],
      ),
    );
  }

  Widget _buildEmergencySection(
    int count,
    List<ActivityEmergencyItem> emergencies,
  ) {
    final locale = context.locale.languageCode;
    final dateFmt = DateFormat('d MMM yyyy', locale);
    final timeFmt = DateFormat('HH:mm', locale);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: Colors.red.shade700,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'activity.emergency_history'.tr(),
                  style: GoogleFonts.kanit(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: brown,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: GoogleFonts.kanit(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.red.shade700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (emergencies.isEmpty)
            _buildEmptyChartBox('activity.no_emergency_history'.tr())
          else
            ...emergencies.map(
              (item) => Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: offWhite,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.notifications_active_rounded,
                      size: 16,
                      color: Colors.red.shade700,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'activity.emergency_activated'.tr(),
                            style: GoogleFonts.kanit(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.black87,
                            ),
                          ),
                          Text(
                            '${dateFmt.format(item.createdAt)} · ${timeFmt.format(item.createdAt)}',
                            style: GoogleFonts.kanit(
                              fontSize: 10,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
