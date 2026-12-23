import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter, PlatformException;
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../data/device_app.dart';
import '../../../data/lock_rule.dart';
import '../../../state/lock_controller.dart';
import 'app_icon.dart';
import 'confirm_lock_dialog.dart';

/// 打开某个应用的锁定配置面板。
Future<void> showLockConfigSheet(
  BuildContext context, {
  required DeviceApp app,
  LockRule? existingRule,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.9,
      ),
      child: LockConfigSheet(app: app, existingRule: existingRule),
    ),
  );
}

/// 锁定配置面板：
/// - 已有规则时先显示当前状态（解除锁定 / 修改锁定）；
/// - 修改或新建时选择锁定方式（倒计时 / 时间段 / 每日重复），
/// - 提交前经过二次确认弹窗。
class LockConfigSheet extends StatefulWidget {
  const LockConfigSheet({super.key, required this.app, this.existingRule});

  final DeviceApp app;
  final LockRule? existingRule;

  @override
  State<LockConfigSheet> createState() => _LockConfigSheetState();
}

class _LockConfigSheetState extends State<LockConfigSheet> {
  static const List<int> _countdownPresets = [15, 30, 60, 120, 240];

  late LockMode _mode;
  late bool _editing;

  int? _presetMinutes = 60;
  final TextEditingController _hoursController =
      TextEditingController(text: '1');
  final TextEditingController _minutesController =
      TextEditingController(text: '0');

  late DateTime _onceStart;
  late DateTime _onceEnd;

  late TimeOfDay _dailyStart;
  late TimeOfDay _dailyEnd;
  late Set<int> _selectedDays;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingRule;
    final now = DateTime.now();

    _editing = existing == null;
    _mode = existing?.mode ?? LockMode.countdown;

    if (existing != null && existing.mode == LockMode.once) {
      _onceStart = DateTime.fromMillisecondsSinceEpoch(existing.startAtMillis);
      _onceEnd = DateTime.fromMillisecondsSinceEpoch(existing.untilMillis);
    } else {
      _onceStart = now;
      _onceEnd = now.add(const Duration(hours: 2));
    }

    if (existing != null && existing.mode == LockMode.daily) {
      _dailyStart = timeOfDayFromMinutes(existing.dailyStartMinutes);
      _dailyEnd = timeOfDayFromMinutes(existing.dailyEndMinutes);
      _selectedDays = existing.daysOfWeek?.toSet() ?? {1, 2, 3, 4, 5, 6, 7};
    } else {
      _dailyStart = const TimeOfDay(hour: 22, minute: 0);
      _dailyEnd = const TimeOfDay(hour: 7, minute: 0);
      _selectedDays = {1, 2, 3, 4, 5, 6, 7};
    }

    if (existing != null && existing.mode == LockMode.countdown) {
      // 修改倒计时时，把剩余时长预填进自定义输入框。
      _presetMinutes = null;
      final remainingMinutes =
          ((existing.currentWindowEndMillis - now.millisecondsSinceEpoch) ~/
                  60000)
              .clamp(1, 24 * 60);
      _hoursController.text = (remainingMinutes ~/ 60).toString();
      _minutesController.text = (remainingMinutes % 60).toString();
    }
  }

  @override
  void dispose() {
    _hoursController.dispose();
    _minutesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final existing = widget.existingRule;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(theme),
            if (existing != null) ...[
              const SizedBox(height: 14),
              _existingRuleCard(theme, existing),
            ],
            if (_editing) ...[
              const SizedBox(height: 18),
              SegmentedButton<LockMode>(
                segments: const [
                  ButtonSegment(
                    value: LockMode.countdown,
                    label: Text('倒计时'),
                    icon: Icon(Icons.timer_outlined),
                  ),
                  ButtonSegment(
                    value: LockMode.once,
                    label: Text('时间段'),
                    icon: Icon(Icons.date_range_outlined),
                  ),
                  ButtonSegment(
                    value: LockMode.daily,
                    label: Text('每日重复'),
                    icon: Icon(Icons.repeat),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (selection) =>
                    setState(() => _mode = selection.first),
              ),
              const SizedBox(height: 18),
              _modeSection(theme),
              const SizedBox(height: 14),
              _preview(theme),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('取消'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _submit,
                      child: Text(existing == null ? '确认锁定' : '保存修改'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header(ThemeData theme) => Row(
        children: [
          AppIcon(
            packageName: widget.app.packageName,
            label: widget.app.label,
            size: 44,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.app.label,
                  style: theme.textTheme.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  widget.app.packageName,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.outline),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      );

  Widget _existingRuleCard(ThemeData theme, LockRule existing) {
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final locked = existing.isLockedAt(now);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                locked ? Icons.lock : Icons.schedule,
                size: 18,
                color: locked ? scheme.primary : scheme.outline,
              ),
              const SizedBox(width: 6),
              Text(
                locked ? '锁定中' : '已设置，当前未生效',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: locked ? scheme.primary : scheme.outline,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(lockRuleSummary(existing), style: theme.textTheme.bodyMedium),
          if (locked) ...[
            const SizedBox(height: 2),
            Text(
              formatRemaining(existing.remainingFrom(now)),
              style:
                  theme.textTheme.bodySmall?.copyWith(color: scheme.primary),
            ),
          ],
          if (!_editing) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _unlock,
                    icon: const Icon(Icons.lock_open, size: 18),
                    label: const Text('解除锁定'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => setState(() => _editing = true),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('修改锁定'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _modeSection(ThemeData theme) => switch (_mode) {
        LockMode.countdown => _countdownSection(theme),
        LockMode.once => _onceSection(theme),
        LockMode.daily => _dailySection(theme),
      };

  Widget _countdownSection(ThemeData theme) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final preset in _countdownPresets)
                ChoiceChip(
                  label: Text(_presetLabel(preset)),
                  selected: _presetMinutes == preset,
                  onSelected: (_) => setState(() => _presetMinutes = preset),
                ),
              ChoiceChip(
                label: const Text('自定义'),
                selected: _presetMinutes == null,
                onSelected: (_) => setState(() => _presetMinutes = null),
              ),
            ],
          ),
          if (_presetMinutes == null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _hoursController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      decoration: const InputDecoration(
                        labelText: '小时',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _minutesController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      decoration: const InputDecoration(
                        labelText: '分钟',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );

  Widget _onceSection(ThemeData theme) => Column(
        children: [
          _valueTile(
            theme,
            icon: Icons.event,
            label: '开始时间',
            value: formatDateTimeLabel(_onceStart),
            onTap: () => _pickOnceDateTime(isStart: true),
          ),
          const SizedBox(height: 8),
          _valueTile(
            theme,
            icon: Icons.event_available,
            label: '结束时间',
            value: formatDateTimeLabel(_onceEnd),
            onTap: () => _pickOnceDateTime(isStart: false),
          ),
        ],
      );

  Widget _dailySection(ThemeData theme) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _valueTile(
            theme,
            icon: Icons.bedtime_outlined,
            label: '开始时刻',
            value: clockText(minutesFromTimeOfDay(_dailyStart)),
            onTap: () => _pickTime(isStart: true),
          ),
          const SizedBox(height: 8),
          _valueTile(
            theme,
            icon: Icons.wb_sunny_outlined,
            label: '结束时刻',
            value: clockText(minutesFromTimeOfDay(_dailyEnd)),
            onTap: () => _pickTime(isStart: false),
          ),
          const SizedBox(height: 14),
          Text('重复日期', style: theme.textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (var day = 1; day <= 7; day++)
                FilterChip(
                  label: Text(weekdayShort(day).substring(1)),
                  selected: _selectedDays.contains(day),
                  onSelected: (selected) => setState(() {
                    if (selected) {
                      _selectedDays.add(day);
                    } else {
                      _selectedDays.remove(day);
                    }
                  }),
                ),
            ],
          ),
        ],
      );

  Widget _valueTile(
    ThemeData theme, {
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return ListTile(
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      tileColor: theme.colorScheme.surfaceContainerHigh,
      dense: true,
      leading: Icon(icon, size: 20),
      title: Text(label, style: theme.textTheme.bodySmall),
      subtitle: Text(
        value,
        style: theme.textTheme.titleSmall,
      ),
      trailing: const Icon(Icons.chevron_right, size: 18),
      onTap: onTap,
    );
  }

  Widget _preview(ThemeData theme) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: theme.colorScheme.outline),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _previewText(),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.outline),
            ),
          ),
        ],
      );

  // ---- 取值与提交 ----

  int? _selectedCountdownMinutes() {
    if (_presetMinutes != null) return _presetMinutes;
    final hours = int.tryParse(_hoursController.text.trim()) ?? 0;
    final minutes = int.tryParse(_minutesController.text.trim()) ?? 0;
    final total = hours * 60 + minutes;
    return total > 0 ? total : null;
  }

  String _presetLabel(int minutes) =>
      minutes < 60 ? '$minutes 分钟' : '${minutes ~/ 60} 小时';

  /// 面板底部的预览/说明文字；生成规则失败时也用它告诉用户哪里不对。
  String _previewText() {
    final label = widget.app.label;
    switch (_mode) {
      case LockMode.countdown:
        final minutes = _selectedCountdownMinutes();
        if (minutes == null) return '请输入有效的倒计时时长（大于 0 分钟）。';
        return '将锁定「$label」：从现在起 $minutes 分钟内无法打开。';
      case LockMode.once:
        if (!_onceEnd.isAfter(DateTime.now())) return '结束时间必须晚于当前时间。';
        return '将锁定「$label」：${formatDateTimeLabel(_onceStart)} 至 '
            '${formatDateTimeLabel(_onceEnd)}。';
      case LockMode.daily:
        if (_selectedDays.isEmpty) return '至少要选择一天。';
        final start = minutesFromTimeOfDay(_dailyStart);
        final end = minutesFromTimeOfDay(_dailyEnd);
        if (start == end) return '开始和结束时刻不能相同。';
        final prefix = end <= start ? '次日 ' : '';
        return '将锁定「$label」：${formatDays(_selectedDays.toList())} '
            '${clockText(start)} – $prefix${clockText(end)} 无法打开。';
    }
  }

  /// 校验并生成规则；输入不合法时返回 null（具体原因见 _previewText）。
  LockRule? _buildRule() {
    final now = DateTime.now();
    switch (_mode) {
      case LockMode.countdown:
        final minutes = _selectedCountdownMinutes();
        if (minutes == null) return null;
        return LockRule(
          packageName: widget.app.packageName,
          mode: LockMode.countdown,
          untilMillis:
              now.add(Duration(minutes: minutes)).millisecondsSinceEpoch,
          createdAtMillis: now.millisecondsSinceEpoch,
          label: widget.app.label,
        );
      case LockMode.once:
        if (!_onceEnd.isAfter(now)) return null;
        return LockRule(
          packageName: widget.app.packageName,
          mode: LockMode.once,
          startAtMillis: _onceStart.millisecondsSinceEpoch,
          untilMillis: _onceEnd.millisecondsSinceEpoch,
          createdAtMillis: now.millisecondsSinceEpoch,
          label: widget.app.label,
        );
      case LockMode.daily:
        if (_selectedDays.isEmpty) return null;
        final start = minutesFromTimeOfDay(_dailyStart);
        final end = minutesFromTimeOfDay(_dailyEnd);
        if (start == end) return null;
        return LockRule(
          packageName: widget.app.packageName,
          mode: LockMode.daily,
          dailyStartMinutes: start,
          dailyEndMinutes: end,
          daysOfWeek: _selectedDays.length == 7
              ? null
              : (_selectedDays.toList()..sort()),
          createdAtMillis: now.millisecondsSinceEpoch,
          label: widget.app.label,
        );
    }
  }

  Future<void> _submit() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final rule = _buildRule();
    if (rule == null) {
      messenger.showSnackBar(SnackBar(content: Text(_previewText())));
      return;
    }

    final confirmed = await showConfirmLockDialog(
      context,
      appLabel: widget.app.label,
      summary: lockRuleSummary(rule),
    );
    if (!confirmed || !mounted) return;

    try {
      await context.read<LockController>().lock(rule);
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(content: Text('已锁定「${widget.app.label}」')),
      );
    } on PlatformException catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(error.message ?? '锁定失败')),
      );
    }
  }

  Future<void> _unlock() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await context.read<LockController>().unlock(widget.app.packageName);
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(content: Text('已解除「${widget.app.label}」的锁定')),
      );
    } on PlatformException catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(error.message ?? '解除锁定失败')),
      );
    }
  }

  // ---- 时间选择 ----

  Future<void> _pickOnceDateTime({required bool isStart}) async {
    final initial = isStart ? _onceStart : _onceEnd;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    final picked =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      if (isStart) {
        _onceStart = picked;
        if (!_onceEnd.isAfter(_onceStart)) {
          _onceEnd = _onceStart.add(const Duration(hours: 1));
        }
      } else {
        _onceEnd = picked;
        if (!_onceEnd.isAfter(_onceStart)) {
          _onceStart = _onceEnd.subtract(const Duration(hours: 1));
        }
      }
    });
  }

  Future<void> _pickTime({required bool isStart}) async {
    final initial = isStart ? _dailyStart : _dailyEnd;
    final time = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (time == null || !mounted) return;
    setState(() {
      if (isStart) {
        _dailyStart = time;
      } else {
        _dailyEnd = time;
      }
    });
  }
}
