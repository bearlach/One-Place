import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/calendar_notification_service.dart';
import '../services/oneplace_session.dart';
import '../theme/app_theme.dart';

class CalenderScreen extends StatefulWidget {
  const CalenderScreen({super.key, required this.roomId});

  final dynamic roomId;

  @override
  State<CalenderScreen> createState() => _CalenderScreenState();
}

class _CalenderScreenState extends State<CalenderScreen> {
  static const String _repeatNone = 'tidak';
  static const String _repeatWeekly = 'mingguan';
  static const String _repeatMonthly = 'bulanan';
  static const String _repeatYearly = 'tahunan';

  Color get brown => AppColors.brown;
  Color get teal => AppColors.teal;
  Color get cream => AppColors.cream;
  Color get offWhite => AppColors.offWhite;

  DateTime currentMonth = DateTime.now();
  DateTime selectedDate = DateTime.now();

  List<Map<String, dynamic>> _events = [];
  bool _loading = true;
  bool _isParent = false;
  String? _error;

  String? get _myUserId => Supabase.instance.client.auth.currentUser?.id;

  @override
  void initState() {
    super.initState();
    _loadEvents();
    _loadRole();
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  String _dateKey(DateTime value) =>
      DateFormat('yyyy-MM-dd').format(_dateOnly(value));

  DateTime? _parseEventDate(dynamic value) {
    if (value is DateTime) return _dateOnly(value);
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }

  TimeOfDay? _parseEventTime(dynamic value) {
    if (value == null || value.toString().trim().isEmpty) return null;
    final parts = value.toString().split(':');
    if (parts.length < 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  String? _formatTime(TimeOfDay? time) {
    if (time == null) return null;
    return '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:00';
  }

  String _displayTime(TimeOfDay? time) {
    if (time == null) return '';
    final locale = context.locale.languageCode;
    final dateTime = DateTime(2024, 1, 1, time.hour, time.minute);
    return locale == 'id'
        ? DateFormat.Hm(locale).format(dateTime)
        : DateFormat.jm(locale).format(dateTime);
  }

  String _repeatValue(dynamic value) {
    final repeat = value?.toString() ?? _repeatNone;
    return [
          _repeatNone,
          _repeatWeekly,
          _repeatMonthly,
          _repeatYearly,
        ].contains(repeat)
        ? repeat
        : _repeatNone;
  }

  String _repeatLabel(String value) {
    switch (value) {
      case _repeatWeekly:
        return 'repeat_weekly'.tr();
      case _repeatMonthly:
        return 'repeat_monthly'.tr();
      case _repeatYearly:
        return 'repeat_yearly'.tr();
      default:
        return 'repeat_none'.tr();
    }
  }

  bool _occursOn(Map<String, dynamic> event, DateTime date) {
    final base = _parseEventDate(event['tanggal']);
    if (base == null) return false;

    final target = _dateOnly(date);
    final targetDay = _dateOnly(target);
    final baseDay = _dateOnly(base);
    if (targetDay.isBefore(baseDay)) return false;

    switch (_repeatValue(event['ulang'])) {
      case _repeatWeekly:
        return targetDay.difference(baseDay).inDays % 7 == 0;
      case _repeatMonthly:
        return targetDay.day == baseDay.day;
      case _repeatYearly:
        return targetDay.month == baseDay.month && targetDay.day == baseDay.day;
      default:
        return targetDay == baseDay;
    }
  }

  List<Map<String, dynamic>> _eventsForDate(DateTime date) {
    final events = _events.where((event) => _occursOn(event, date)).toList();
    events.sort((a, b) {
      final timeA = _parseEventTime(a['jam']);
      final timeB = _parseEventTime(b['jam']);
      final minutesA = timeA == null ? 1 << 30 : timeA.hour * 60 + timeA.minute;
      final minutesB = timeB == null ? 1 << 30 : timeB.hour * 60 + timeB.minute;
      final timeCompare = minutesA.compareTo(minutesB);
      if (timeCompare != 0) return timeCompare;
      return (a['judul']?.toString() ?? '').compareTo(
        b['judul']?.toString() ?? '',
      );
    });
    return events;
  }

  String get monthName =>
      DateFormat('MMMM', context.locale.languageCode).format(currentMonth);

  int get daysInMonth =>
      DateTime(currentMonth.year, currentMonth.month + 1, 0).day;

  int get firstWeekday =>
      DateTime(currentMonth.year, currentMonth.month, 1).weekday;

  String formatDate(DateTime date) => DateFormat(
    'd MMMM yyyy',
    context.locale.languageCode,
  ).format(_dateOnly(date));

  void changeMonth(int value) {
    setState(() {
      currentMonth = DateTime(currentMonth.year, currentMonth.month + value, 1);
      selectedDate = DateTime(currentMonth.year, currentMonth.month, 1);
    });
  }

  Future<void> _loadRole() async {
    final parent = await OnePlaceSession.isParent(widget.roomId);
    if (!mounted) return;
    setState(() => _isParent = parent);
  }

  Future<void> _loadEvents() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null || widget.roomId == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final rows = await Supabase.instance.client
          .from('calendar_events')
          .select('id, tanggal, jam, judul, deskripsi, ulang, id_user')
          .eq('id_room', widget.roomId)
          .order('tanggal', ascending: true);
      if (!mounted) return;
      setState(() {
        _events = List<Map<String, dynamic>>.from(rows);
        _loading = false;
      });

      try {
        await CalendarNotificationService.instance.syncEvents(
          _events,
          locale: context.locale,
        );
      } catch (e) {
        debugPrint('Gagal sync notifikasi kalender: $e');
      }
    } catch (e) {
      debugPrint('Gagal memuat acara kalender: $e');
      if (!mounted) return;
      setState(() {
        _error = 'failed_load_events'.tr(args: ['error.generic'.tr()]);
        _loading = false;
      });
    }
  }

  Future<Map<String, dynamic>?> _showEventForm({
    Map<String, dynamic>? event,
  }) async {
    final judulController = TextEditingController(
      text: event?['judul']?.toString() ?? '',
    );
    final catatanController = TextEditingController(
      text: event?['deskripsi']?.toString() ?? '',
    );
    DateTime tanggal =
        _parseEventDate(event?['tanggal']) ?? _dateOnly(selectedDate);
    TimeOfDay? jam = _parseEventTime(event?['jam']);
    String ulang = _repeatValue(event?['ulang']);

    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Text(
                event == null ? 'add_event'.tr() : 'edit_event'.tr(),
                style: GoogleFonts.kanit(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: judulController,
                      style: GoogleFonts.kanit(fontSize: 12),
                      decoration: InputDecoration(
                        labelText: 'event_title'.tr(),
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: tanggal,
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                          locale: context.locale,
                        );
                        if (picked != null) {
                          setState(() => tanggal = _dateOnly(picked));
                        }
                      },
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'event_date'.tr(),
                          labelStyle: GoogleFonts.kanit(fontSize: 11),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        child: Text(
                          formatDate(tanggal),
                          style: GoogleFonts.kanit(fontSize: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    InkWell(
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime:
                              jam ?? const TimeOfDay(hour: 9, minute: 0),
                        );
                        if (picked != null) setState(() => jam = picked);
                      },
                      child: InputDecorator(
                        decoration: InputDecoration(
                          labelText: 'event_time'.tr(),
                          labelStyle: GoogleFonts.kanit(fontSize: 11),
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        child: Text(
                          jam == null ? '-' : _displayTime(jam),
                          style: GoogleFonts.kanit(fontSize: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: ulang,
                      items:
                          [
                            _repeatNone,
                            _repeatWeekly,
                            _repeatMonthly,
                            _repeatYearly,
                          ].map((value) {
                            return DropdownMenuItem<String>(
                              value: value,
                              child: Text(
                                _repeatLabel(value),
                                style: GoogleFonts.kanit(fontSize: 12),
                              ),
                            );
                          }).toList(),
                      onChanged: (value) {
                        if (value != null) setState(() => ulang = value);
                      },
                      decoration: InputDecoration(
                        labelText: 'event_repeat'.tr(),
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: catatanController,
                      maxLines: 3,
                      style: GoogleFonts.kanit(fontSize: 12),
                      decoration: InputDecoration(
                        labelText: 'event_note'.tr(),
                        labelStyle: GoogleFonts.kanit(fontSize: 11),
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    'cancel'.tr(),
                    style: GoogleFonts.kanit(fontSize: 12),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: brown),
                  onPressed: () {
                    final judul = judulController.text.trim();
                    if (judul.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'event_title_required'.tr(),
                            style: GoogleFonts.kanit(fontSize: 11),
                          ),
                        ),
                      );
                      return;
                    }
                    Navigator.pop(context, {
                      'judul': judul,
                      'tanggal': _dateKey(tanggal),
                      'jam': _formatTime(jam),
                      'deskripsi': catatanController.text.trim(),
                      'ulang': ulang,
                    });
                  },
                  child: Text(
                    'save'.tr(),
                    style: GoogleFonts.kanit(fontSize: 12, color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _saveEvent({Map<String, dynamic>? event}) async {
    final locale = context.locale;
    final values = await _showEventForm(event: event);
    if (values == null) return;

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;

    final payload = <String, dynamic>{
      'judul': values['judul'],
      'tanggal': values['tanggal'],
      'jam': values['jam'],
      'deskripsi': values['deskripsi'],
      'ulang': values['ulang'],
    };

    try {
      final Map<String, dynamic> savedEvent;
      if (event == null) {
        savedEvent = Map<String, dynamic>.from(
          await Supabase.instance.client
              .from('calendar_events')
              .insert({
                ...payload,
                'id_room': widget.roomId,
                'id_user': user.id,
              })
              .select()
              .single(),
        );
      } else {
        try {
          await CalendarNotificationService.instance.cancelEvent(event);
        } catch (e) {
          debugPrint('Gagal batalkan notifikasi acara lama: $e');
        }
        savedEvent = Map<String, dynamic>.from(
          await Supabase.instance.client
              .from('calendar_events')
              .update(payload)
              .eq('id', event['id'])
              .eq('id_room', widget.roomId)
              .select()
              .single(),
        );
      }

      try {
        await CalendarNotificationService.instance.scheduleEvent(
          savedEvent,
          locale: locale,
        );
      } catch (e) {
        debugPrint('Gagal jadwalkan notifikasi acara: $e');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              event == null ? 'event_added'.tr() : 'event_updated'.tr(),
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
      }
      await _loadEvents();
    } catch (e) {
      debugPrint('Gagal menyimpan acara kalender: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (event == null ? 'failed_add_event' : 'failed_update_event').tr(
              args: ['error.generic'.tr()],
            ),
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
    }
  }

  Future<void> _deleteEvent(Map<String, dynamic> event) async {
    final isMine = event['id_user']?.toString() == _myUserId;
    if (!isMine && !_isParent) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Text(
          'delete'.tr(),
          style: GoogleFonts.kanit(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        content: Text(
          'confirm_delete_event'.tr(),
          style: GoogleFonts.kanit(fontSize: 12),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr(), style: GoogleFonts.kanit(fontSize: 11)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'delete'.tr(),
              style: GoogleFonts.kanit(
                fontSize: 11,
                color: Colors.red,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await Supabase.instance.client
          .from('calendar_events')
          .delete()
          .eq('id', event['id'])
          .eq('id_room', widget.roomId);

      try {
        await CalendarNotificationService.instance.cancelEvent(event);
      } catch (e) {
        debugPrint('Gagal batalkan notifikasi acara: $e');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'event_deleted'.tr(),
              style: GoogleFonts.kanit(fontSize: 11),
            ),
          ),
        );
      }
      await _loadEvents();
    } catch (e) {
      debugPrint('Gagal menghapus acara kalender: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'failed_delete_event'.tr(args: ['error.generic'.tr()]),
            style: GoogleFonts.kanit(fontSize: 11),
          ),
        ),
      );
    }
  }

  Widget _eventCard(Map<String, dynamic> event, {String? label}) {
    final isMine = event['id_user']?.toString() == _myUserId;
    final canDelete = isMine || _isParent;
    final time = _parseEventTime(event['jam']);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) ...[
            Text(
              label,
              style: GoogleFonts.kanit(
                fontSize: 10,
                color: teal,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event['judul']?.toString() ??
                          'calendar.default_event_title'.tr(),
                      style: GoogleFonts.kanit(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: brown,
                      ),
                    ),
                    if (time != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        _displayTime(time),
                        style: GoogleFonts.kanit(fontSize: 10, color: brown),
                      ),
                    ],
                    if (event['deskripsi'] != null &&
                        event['deskripsi'].toString().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        event['deskripsi'].toString(),
                        style: GoogleFonts.kanit(
                          fontSize: 10,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      _repeatLabel(_repeatValue(event['ulang'])),
                      style: GoogleFonts.kanit(
                        fontSize: 9,
                        color: Colors.black45,
                      ),
                    ),
                  ],
                ),
              ),
              if (isMine)
                IconButton(
                  onPressed: () => _saveEvent(event: event),
                  icon: Icon(Icons.edit_rounded, size: 17, color: brown),
                ),
              if (canDelete)
                IconButton(
                  onPressed: () => _deleteEvent(event),
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 17,
                    color: Colors.red,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUpcoming() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final now = DateTime.now();
    final todayEvents = _eventsForDate(now);
    final tomorrowEvents = _eventsForDate(now.add(const Duration(days: 1)));

    if (todayEvents.isEmpty && tomorrowEvents.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          'no_events_today_tomorrow'.tr(),
          style: GoogleFonts.kanit(fontSize: 11, color: Colors.black45),
        ),
      );
    }

    return Column(
      children: [
        ...todayEvents.map((event) => _eventCard(event, label: 'today'.tr())),
        ...tomorrowEvents.map(
          (event) => _eventCard(event, label: 'tomorrow'.tr()),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedEvents = _eventsForDate(selectedDate);

    return Scaffold(
      backgroundColor: offWhite,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(
                      Icons.arrow_back_ios_new,
                      color: brown,
                      size: 20,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'calendar'.tr(),
                    style: TextStyle(
                      color: brown,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Spacer(),
                  const SizedBox(width: 40),
                ],
              ),

              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'today_and_tomorrow'.tr(),
                    style: TextStyle(
                      color: brown,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _saveEvent(),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(
                      'add_event'.tr(),
                      style: GoogleFonts.kanit(fontSize: 11),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: brown,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 8),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cream,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: _buildUpcoming(),
              ),

              const SizedBox(height: 20),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'calendar'.tr(),
                    style: TextStyle(
                      color: brown,
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: brown,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () => changeMonth(-1),
                          child: const Icon(
                            Icons.chevron_left,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          monthName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 5),
                        GestureDetector(
                          onTap: () => changeMonth(1),
                          child: const Icon(
                            Icons.chevron_right,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              Row(
                children: List.generate(7, (index) {
                  final day = DateFormat(
                    'E',
                    context.locale.languageCode,
                  ).format(DateTime(2024, 1, 1 + index));
                  return Expanded(
                    child: Center(
                      child: Text(
                        day,
                        style: TextStyle(
                          color: brown.withValues(alpha: 0.7),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                }),
              ),

              const SizedBox(height: 12),

              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: 42,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 4,
                ),
                itemBuilder: (context, index) {
                  final day = index - (firstWeekday - 1) + 1;

                  if (day < 1 || day > daysInMonth) {
                    return const SizedBox();
                  }

                  final date = DateTime(
                    currentMonth.year,
                    currentMonth.month,
                    day,
                  );
                  final isSelected = _dateKey(date) == _dateKey(selectedDate);
                  final hasEvents = _eventsForDate(date).isNotEmpty;

                  return GestureDetector(
                    onTap: () {
                      setState(() => selectedDate = date);
                    },
                    child: Center(
                      child: Container(
                        width: 35,
                        height: 35,
                        decoration: BoxDecoration(
                          color: isSelected ? brown : AppColors.subtle,
                          shape: BoxShape.circle,
                          border: isSelected
                              ? Border.all(color: teal, width: 3)
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$day',
                              style: TextStyle(
                                color: isSelected ? Colors.white : brown,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (hasEvents)
                              Container(
                                margin: const EdgeInsets.only(top: 2),
                                width: 4,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: isSelected ? Colors.white : teal,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 20),

              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: cream,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Icon(Icons.calendar_month_outlined, color: brown, size: 24),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        formatDate(selectedDate),
                        style: TextStyle(
                          color: brown,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(
                  _error!,
                  style: GoogleFonts.kanit(fontSize: 11, color: Colors.red),
                ),
              ],

              const SizedBox(height: 12),

              if (selectedEvents.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    'no_events_on_date'.tr(),
                    style: GoogleFonts.kanit(
                      fontSize: 11,
                      color: Colors.black45,
                    ),
                  ),
                )
              else
                Column(
                  children: selectedEvents
                      .map((event) => _eventCard(event))
                      .toList(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
