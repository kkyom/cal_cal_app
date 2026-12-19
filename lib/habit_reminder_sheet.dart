import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'models.dart';
import 'theme/theme.dart';
import 'widgets/widgets.dart';

/// 알림 시각 글: '오전 9:00', '오후 12:05'.
String formatReminderTime(int hour, int minute) {
  final period = hour < 12 ? '오전' : '오후';
  final hourOfPeriod = hour % 12 == 0 ? 12 : hour % 12;
  return '$period $hourOfPeriod:${minute.toString().padLeft(2, '0')}';
}

/// 알림 카드의 일정 글. 요일은 일요일부터 늘어놓고(저장 값은 1=월 … 7=일 그대로)
/// 쉼표와 띄어쓰기로 잇는다: '일, 수, 금 오후 7:00'. 7일 다면 '매일 오전 9:00'.
String formatHabitSchedule(HabitReminder reminder) {
  final time = formatReminderTime(reminder.hour, reminder.minute);
  if (reminder.weekdays.toSet().length == 7) return '매일 $time';
  final days = sortWeekdaysSundayFirst(
    reminder.weekdays.toSet(),
  ).map(weekdayShortLabel).join(', ');
  return '$days $time';
}

/// [showHabitReminderSheet]의 결과. 저장(추가/수정) 또는 삭제.
sealed class HabitReminderEditResult {
  const HabitReminderEditResult();
}

class HabitReminderSaved extends HabitReminderEditResult {
  final HabitReminder reminder;
  const HabitReminderSaved(this.reminder);
}

class HabitReminderDeleted extends HabitReminderEditResult {
  const HabitReminderDeleted();
}

/// 알림 설정에서 알림을 추가·수정하는 하단 시트. [initial]이 없으면 추가, 있으면
/// 수정(제목 줄 오른쪽에 '삭제'). 내려서 닫거나 바깥을 누르면 묻지 않고 닫히고
/// 입력은 버린다(null).
Future<HabitReminderEditResult?> showHabitReminderSheet(
  BuildContext context, {
  HabitReminder? initial,
}) {
  return showModalBottomSheet<HabitReminderEditResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _HabitReminderSheet(initial: initial),
  );
}

class _HabitReminderSheet extends StatefulWidget {
  final HabitReminder? initial;

  const _HabitReminderSheet({this.initial});

  @override
  State<_HabitReminderSheet> createState() => _HabitReminderSheetState();
}

class _HabitReminderSheetState extends State<_HabitReminderSheet> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.initial?.name ?? '',
  );
  late TimeOfDay? _time = widget.initial != null
      ? TimeOfDay(hour: widget.initial!.hour, minute: widget.initial!.minute)
      : null;
  late Set<int> _weekdays = (widget.initial?.weekdays ?? const []).toSet();

  bool get _isEditing => widget.initial != null;

  bool get _everyDay => _weekdays.length == 7;

  bool get _isValid =>
      _nameController.text.trim().isNotEmpty &&
      _time != null &&
      _weekdays.isNotEmpty;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final picked = await showDialog<TimeOfDay>(
      context: context,
      builder: (_) => _TimeInputDialog(
        initial: _time ?? const TimeOfDay(hour: 9, minute: 0),
      ),
    );
    if (picked == null) return;
    setState(() => _time = picked);
  }

  /// 7일 다 골랐으면 모두 풀고, 아니면 7일 다 고른다.
  void _toggleEveryDay() {
    setState(() {
      _weekdays = _everyDay ? <int>{} : {1, 2, 3, 4, 5, 6, 7};
    });
  }

  void _submit() {
    if (!_isValid) return;
    final reminder = HabitReminder(
      id: widget.initial?.id ?? DateTime.now().millisecondsSinceEpoch,
      name: _nameController.text.trim(),
      hour: _time!.hour,
      minute: _time!.minute,
      weekdays: _weekdays.toList()..sort(),
      enabled: widget.initial?.enabled ?? true,
    );
    Navigator.of(context).pop(HabitReminderSaved(reminder));
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showConfirmDialog(
      context,
      title: '알림 삭제',
      message: '이 알림을 삭제할까요?',
      confirmLabel: '삭제',
      destructive: true,
    );
    if (confirmed && mounted) {
      Navigator.of(context).pop(const HabitReminderDeleted());
    }
  }

  @override
  Widget build(BuildContext context) {
    final time = _time;
    final everyDay = _everyDay;
    final everyDayColor = everyDay
        ? AppColors.brandPrimary
        : AppColors.textSecondary;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        // 키보드가 올라오면 그만큼 올려 저장 버튼까지 스크롤로 닿게 한다.
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xs,
          AppSpacing.xl,
          AppSpacing.md + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: AppSizes.sheetHandleWidth,
                height: AppSizes.sheetHandleHeight,
                decoration: BoxDecoration(
                  color: AppColors.borderChip,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSizes.minTouch),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        _isEditing ? '알림 수정' : '알림 추가',
                        style: AppTextStyles.headline.copyWith(
                          color: AppColors.textStrong,
                        ),
                      ),
                    ),
                  ),
                  if (_isEditing)
                    TextButton(
                      onPressed: _confirmDelete,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textDanger,
                        minimumSize: const Size(
                          AppSizes.minTouch,
                          AppSizes.minTouch,
                        ),
                      ),
                      child: const Text('삭제'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            AppTextField(
              label: '알림 이름',
              hint: '최대 15자',
              controller: _nameController,
              maxLength: 15,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppSpacing.md),
            AppPickerField(
              label: '시간',
              value: time == null
                  ? null
                  : formatReminderTime(time.hour, time.minute),
              placeholder: '알림 받을 시간',
              icon: LucideIcons.clock,
              onTap: _pickTime,
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '알림 받을 요일',
                    style: AppTextStyles.small.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: AppFontWeight.bold,
                    ),
                  ),
                ),
                Semantics(
                  toggled: everyDay,
                  child: TextButton.icon(
                    onPressed: _toggleEveryDay,
                    style: TextButton.styleFrom(
                      foregroundColor: everyDayColor,
                      minimumSize: const Size(
                        AppSizes.minTouch,
                        AppSizes.minTouch,
                      ),
                      textStyle: AppTextStyles.small.copyWith(
                        fontWeight: AppFontWeight.semibold,
                      ),
                    ),
                    icon: Icon(
                      everyDay ? LucideIcons.circleCheck : LucideIcons.circle,
                      size: AppSizes.iconSm,
                      color: everyDayColor,
                    ),
                    label: const Text('매일 받을래요'),
                  ),
                ),
              ],
            ),
            WeekdayPicker(
              selected: _weekdays,
              onChanged: (next) => setState(() => _weekdays = next),
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              onPressed: _isValid ? _submit : null,
              style: AppButtonStyles.primaryCta,
              child: const Text('저장'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 시계 다이얼 없이 시·분을 바로 타이핑해 입력하는 시간 선택 다이얼로그.
/// 앱 전체 톤(흰 배경, 라운드, primary 색)에 맞춘 커스텀 UI.
class _TimeInputDialog extends StatefulWidget {
  final TimeOfDay initial;

  const _TimeInputDialog({required this.initial});

  @override
  State<_TimeInputDialog> createState() => _TimeInputDialogState();
}

class _TimeInputDialogState extends State<_TimeInputDialog> {
  late bool _isPm = widget.initial.period == DayPeriod.pm;
  late final TextEditingController _hourController = TextEditingController(
    text:
        '${widget.initial.hourOfPeriod == 0 ? 12 : widget.initial.hourOfPeriod}',
  );
  late final TextEditingController _minuteController = TextEditingController(
    text: widget.initial.minute.toString().padLeft(2, '0'),
  );

  @override
  void dispose() {
    _hourController.dispose();
    _minuteController.dispose();
    super.dispose();
  }

  TimeOfDay? get _parsed {
    final hour12 = int.tryParse(_hourController.text);
    final minute = int.tryParse(_minuteController.text);
    if (hour12 == null || minute == null) return null;
    if (hour12 < 1 || hour12 > 12 || minute < 0 || minute > 59) return null;
    final base = hour12 % 12;
    return TimeOfDay(hour: _isPm ? base + 12 : base, minute: minute);
  }

  void _confirm() {
    final value = _parsed;
    if (value == null) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final valid = _parsed != null;
    return Dialog(
      backgroundColor: AppColors.bgSurface,
      // M3 기본값의 그림자·표면 틴트를 끈다(플랫, AppDialog 와 같다).
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.xl,
          AppSpacing.xl,
          AppSpacing.md,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '알림 받을 시간',
              style: AppTextStyles.title.copyWith(
                fontWeight: AppFontWeight.heavy,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _PeriodToggle(
                  isPm: _isPm,
                  onChanged: (v) => setState(() => _isPm = v),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: _TimeField(
                    controller: _hourController,
                    label: '시',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 14),
                  child: Text(
                    ':',
                    style: TextStyle(
                      fontSize: AppFontSize.display,
                      fontWeight: AppFontWeight.bold,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                Expanded(
                  child: _TimeField(
                    controller: _minuteController,
                    label: '분',
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textTertiary,
                  ),
                  child: const Text('취소'),
                ),
                TextButton(
                  onPressed: valid ? _confirm : null,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.brandPrimary,
                  ),
                  child: const Text('확인'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 오전/오후를 세로로 전환하는 작은 토글.
class _PeriodToggle extends StatelessWidget {
  final bool isPm;
  final ValueChanged<bool> onChanged;

  const _PeriodToggle({required this.isPm, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: AppSpacing.xxs),
      decoration: BoxDecoration(
        color: AppColors.bgField,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        children: [
          for (final pm in const [false, true])
            GestureDetector(
              onTap: () => onChanged(pm),
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 52,
                constraints: const BoxConstraints(
                  minHeight: AppSizes.minTouchCompact,
                ),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: isPm == pm
                      ? AppColors.brandPrimary
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                alignment: Alignment.center,
                child: Text(
                  pm ? '오후' : '오전',
                  style: TextStyle(
                    fontSize: AppFontSize.small,
                    fontWeight: AppFontWeight.bold,
                    color: isPm == pm
                        ? AppColors.textOnDark
                        : AppColors.textTertiary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// 시 또는 분을 입력하는 두 자리 숫자 필드 + 아래 라벨.
class _TimeField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final ValueChanged<String> onChanged;

  const _TimeField({
    required this.controller,
    required this.label,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: controller,
          onChanged: onChanged,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          maxLength: 2,
          style: const TextStyle(
            fontSize: AppFontSize.display,
            fontWeight: AppFontWeight.bold,
            color: AppColors.textPrimary,
          ),
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            counterText: '',
            filled: true,
            fillColor: AppColors.bgField,
            contentPadding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              borderSide: const BorderSide(
                color: AppColors.brandPrimary,
                width: 1.6,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xxs),
        Text(
          label,
          style: const TextStyle(
            fontSize: AppFontSize.caption,
            fontWeight: AppFontWeight.semibold,
            color: AppColors.textTertiary,
          ),
        ),
      ],
    );
  }
}
