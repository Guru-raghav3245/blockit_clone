import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_constants.dart';
import '../../models/habit.dart';
import '../../providers/habit_provider.dart';
import '../../core/widgets/motion.dart';
import 'habit_month_calendar.dart';
import 'habit_ui.dart';

class HabitEditScreen extends StatefulWidget {
  final Habit? habit;
  const HabitEditScreen({super.key, this.habit});

  @override
  State<HabitEditScreen> createState() => _HabitEditScreenState();
}

class _HabitEditScreenState extends State<HabitEditScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.habit?.name ?? '');
  late final _duration = TextEditingController(
    text: '${widget.habit?.durationMinutes ?? 20}',
  );
  late final _days = TextEditingController(
    text: '${widget.habit?.targetDays ?? 30}',
  );
  late TimeOfDay _time = TimeOfDay(
    hour: widget.habit?.startHour ?? 9,
    minute: widget.habit?.startMinute ?? 0,
  );
  late bool _autoStart = widget.habit?.autoStart ?? true;
  late bool _lock = widget.habit?.lockEnabled ?? true;
  late bool _reels = widget.habit?.blockReels ?? false;

  @override
  void dispose() {
    _name.dispose();
    _duration.dispose();
    _days.dispose();
    super.dispose();
  }

  String? _intIn(String? v, int min, int max) {
    final n = int.tryParse(v ?? '');
    return n == null || n < min || n > max ? 'Enter $min–$max' : null;
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      // The fields only show a red outline, so say what is wrong.
      final msg = _name.text.trim().isEmpty
          ? 'Enter a habit name'
          : _intIn(_duration.text, 1, 240) != null
          ? 'Focus session must be 1–240 minutes'
          : 'Challenge must be 1–365 days';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.redAccent),
      );
      return;
    }
    final provider = context.read<HabitProvider>();
    final duration = int.parse(_duration.text);
    final start = _time.hour * 60 + _time.minute;

    final clash = provider.conflictFor(
      start,
      duration,
      ignoreId: widget.habit?.id,
    );
    if (clash != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Time conflict! Overlaps with "${clash.name}"'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    final h = widget.habit;
    if (h == null) {
      await provider.add(
        Habit(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          name: _name.text.trim(),
          startHour: _time.hour,
          startMinute: _time.minute,
          durationMinutes: duration,
          startDate: Habit.dateOnly(DateTime.now()),
          targetDays: int.parse(_days.text),
          autoStart: _autoStart,
          lockEnabled: _lock,
          blockReels: _reels,
        ),
      );
    } else {
      await provider.update(
        h.copyWith(
          name: _name.text.trim(),
          startHour: _time.hour,
          startMinute: _time.minute,
          durationMinutes: duration,
          targetDays: int.parse(_days.text),
          autoStart: _autoStart,
          lockEnabled: _lock,
          blockReels: _reels,
        ),
      );
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete habit'),
        content: Text('Delete "${widget.habit!.name}"? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await context.read<HabitProvider>().delete(widget.habit!.id);
      if (mounted) Navigator.pop(context);
    }
  }

  // Borderless field that sits inside a card row; errors show as a red outline.
  InputDecoration _inline({String? hint, String? suffix}) => InputDecoration(
    hintText: hint,
    suffixText: suffix,
    suffixStyle: const TextStyle(color: AppConstants.textMuted, fontSize: 13),
    isDense: true,
    filled: true,
    fillColor: AppConstants.borderColor.withOpacity(0.5),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    errorStyle: const TextStyle(height: 0, fontSize: 0),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide.none,
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Colors.redAccent),
    ),
    focusedErrorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: Colors.redAccent),
    ),
  );

  Widget _numberRow(
    IconData icon,
    String title,
    TextEditingController c,
    String suffix,
    String? Function(String?) validator,
  ) => HabitTileRow(
    icon: icon,
    title: title,
    trailing: SizedBox(
      width: 112,
      child: TextFormField(
        controller: c,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.right,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          color: AppConstants.primaryAccent,
        ),
        decoration: _inline(suffix: suffix),
        validator: validator,
      ),
    ),
  );

  Widget _toggle(
    IconData icon,
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: HabitCardBox(
      onTap: () => onChanged(!value),
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
      child: HabitTileRow(
        icon: icon,
        on: value,
        title: title,
        subtitle: subtitle,
        trailing: Switch(
          value: value,
          onChanged: onChanged,
          activeColor: AppConstants.textDark,
          activeTrackColor: AppConstants.primaryAccent,
        ),
      ),
    ),
  );

  static const _divider = Padding(
    padding: EdgeInsets.symmetric(vertical: 14),
    child: Divider(height: 1, color: AppConstants.borderColor),
  );

  @override
  Widget build(BuildContext context) {
    final h = widget.habit;
    final now = DateTime.now();
    var i = 0; // stagger index
    Widget fade(Widget w) => FadeSlideIn(index: i++, child: w);

    return Scaffold(
      appBar: AppBar(title: Text(h == null ? 'NEW HABIT' : 'EDIT HABIT')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              if (h != null) ...[
                fade(const HabitSectionLabel('PROGRESS')),
                fade(
                  Row(
                    children: [
                      _Stat(
                        'Streak',
                        h.currentStreak(now),
                        Icons.local_fire_department_rounded,
                      ),
                      const SizedBox(width: 12),
                      _Stat(
                        'Best',
                        h.longestStreak,
                        Icons.emoji_events_rounded,
                      ),
                      const SizedBox(width: 12),
                      _Stat(
                        'Days done',
                        h.completedDays.length,
                        Icons.check_circle_rounded,
                        of: h.targetDays,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                fade(
                  HabitCardBox(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
                    child: HabitMonthCalendar(habit: h),
                  ),
                ),
              ],
              fade(const HabitSectionLabel('DETAILS')),
              fade(
                HabitCardBox(
                  child: Column(
                    children: [
                      TextFormField(
                        controller: _name,
                        textCapitalization: TextCapitalization.sentences,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: AppConstants.textPrimary,
                        ),
                        decoration: _inline(hint: 'Habit name, e.g. Yoga'),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Enter a name'
                            : null,
                      ),
                      _divider,
                      Pressable(
                        onTap: () async {
                          final t = await showTimePicker(
                            context: context,
                            initialTime: _time,
                          );
                          if (t != null) setState(() => _time = t);
                        },
                        child: HabitTileRow(
                          icon: Icons.schedule_rounded,
                          title: 'Start time',
                          trailing: HabitPill(
                            _time.format(context),
                            color: AppConstants.primaryAccent,
                          ),
                        ),
                      ),
                      _divider,
                      _numberRow(
                        Icons.hourglass_bottom_rounded,
                        'Focus session',
                        _duration,
                        ' min',
                        (v) => _intIn(v, 1, 240),
                      ),
                      _divider,
                      _numberRow(
                        Icons.flag_rounded,
                        'Challenge',
                        _days,
                        ' days',
                        (v) => _intIn(v, 1, 365),
                      ),
                    ],
                  ),
                ),
              ),
              fade(const HabitSectionLabel('SESSION')),
              fade(
                _toggle(
                  Icons.play_circle_rounded,
                  'Auto-start session',
                  'Open Blockit and start the session at the start time',
                  _autoStart,
                  (v) => setState(() => _autoStart = v),
                ),
              ),
              fade(
                _toggle(
                  Icons.lock_rounded,
                  'Lock phone',
                  'Off = soft timer, other apps stay usable',
                  _lock,
                  (v) => setState(() => _lock = v),
                ),
              ),
              fade(
                _toggle(
                  Icons.video_library_rounded,
                  'Block Reels',
                  'Instagram Reels, only during this session',
                  _reels,
                  (v) => setState(() => _reels = v),
                ),
              ),
              const SizedBox(height: 12),
              fade(
                Pressable(
                  onTap: _save,
                  child: Container(
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppConstants.primaryAccent,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Text(
                      h == null ? 'Create habit' : 'Save changes',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppConstants.textDark,
                      ),
                    ),
                  ),
                ),
              ),
              if (h != null) ...[
                const SizedBox(height: 8),
                fade(
                  TextButton.icon(
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline_rounded),
                    label: const Text('Delete habit'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      foregroundColor: Colors.redAccent,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final int value;
  final IconData icon;
  final int? of;
  const _Stat(this.label, this.value, this.icon, {this.of});

  @override
  Widget build(BuildContext context) => Expanded(
    child: HabitCardBox(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: AppConstants.primaryAccent),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              CountUp(
                value: value,
                builder: (v) => Text(
                  '$v',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: AppConstants.textPrimary,
                    height: 1,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              if (of != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2, left: 2),
                  child: Text(
                    '/$of',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppConstants.textMuted,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppConstants.textMuted,
              letterSpacing: 1.5,
            ),
          ),
        ],
      ),
    ),
  );
}
