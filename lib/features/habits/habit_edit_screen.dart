import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_constants.dart';
import '../../models/habit.dart';
import '../../providers/habit_provider.dart';
import 'habit_month_calendar.dart';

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
  late bool _reminder = widget.habit?.reminderEnabled ?? true;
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
    if (!_form.currentState!.validate()) return;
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
          reminderEnabled: _reminder,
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
          reminderEnabled: _reminder,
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

  InputDecoration _dec(String label) => InputDecoration(
    labelText: label,
    filled: true,
    fillColor: AppConstants.cardColor,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide.none,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final h = widget.habit;
    final now = DateTime.now();
    return Scaffold(
      appBar: AppBar(title: Text(h == null ? 'NEW HABIT' : 'EDIT HABIT')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (h != null) ...[
                Row(
                  children: [
                    _Stat(
                      'Current streak',
                      '${h.currentStreak(now)}',
                      Icons.local_fire_department_rounded,
                    ),
                    const SizedBox(width: 12),
                    _Stat(
                      'Best streak',
                      '${h.longestStreak}',
                      Icons.emoji_events_rounded,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                HabitMonthCalendar(habit: h),
                const SizedBox(height: 24),
              ],
              TextFormField(
                controller: _name,
                decoration: _dec('Habit name'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              ListTile(
                tileColor: AppConstants.cardColor,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                title: const Text('Start time'),
                trailing: Text(
                  _time.format(context),
                  style: const TextStyle(
                    color: AppConstants.primaryAccent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                onTap: () async {
                  final t = await showTimePicker(
                    context: context,
                    initialTime: _time,
                  );
                  if (t != null) setState(() => _time = t);
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _duration,
                keyboardType: TextInputType.number,
                decoration: _dec('Focus session (minutes)'),
                validator: (v) => _intIn(v, 1, 240),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _days,
                keyboardType: TextInputType.number,
                decoration: _dec('Challenge length (days)'),
                validator: (v) => _intIn(v, 1, 365),
              ),
              SwitchListTile(
                value: _reminder,
                onChanged: (v) => setState(() => _reminder = v),
                title: const Text('Remind me & auto-start'),
                subtitle: const Text(
                  'Alarm opens Blockit when the window starts',
                ),
                activeColor: AppConstants.primaryAccent,
              ),
              const SizedBox(height: 16),
              SwitchListTile(
                value: _lock,
                onChanged: (v) => setState(() => _lock = v),
                title: const Text('Lock phone during session'),
                subtitle: const Text(
                  'Off = soft timer, other apps stay usable',
                ),
                activeColor: AppConstants.primaryAccent,
              ),
              SwitchListTile(
                value: _reels,
                onChanged: (v) => setState(() => _reels = v),
                title: const Text('Block Instagram Reels'),
                subtitle: const Text('Only while this habit session runs'),
                activeColor: AppConstants.primaryAccent,
              ),
              FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(56),
                  foregroundColor: AppConstants.textDark,
                ),
                child: Text(h == null ? 'Create habit' : 'Save changes'),
              ),
              if (h != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _delete,
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: const Text('Delete habit'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(56),
                    foregroundColor: Colors.redAccent,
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
  final String value;
  final IconData icon;
  const _Stat(this.label, this.value, this.icon);

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppConstants.cardColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Icon(icon, color: AppConstants.primaryAccent),
          Text(
            value,
            style: const TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: AppConstants.textPrimary,
            ),
          ),
          Text(
            label,
            style: const TextStyle(color: AppConstants.textMuted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}
