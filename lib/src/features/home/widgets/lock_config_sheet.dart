import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show FilteringTextInputFormatter, HapticFeedback, PlatformException;
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../data/device_app.dart';
import '../../../data/lock_rule.dart';
import '../../../state/lock_controller.dart';
import 'app_icon.dart';
import 'confirm_lock_sheet.dart';

/// 打开某个应用的锁定面板：还没锁定时是配置面板；已经锁定时只显示状态。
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

/// 锁定面板：
/// - 已经锁定时只显示当前状态——规则一经确认就不能解除、不能修改，原生侧也没有删除和覆盖规则的接口；
/// - 没有规则时选择锁定方式（倒计时 / 时间段 / 每日重复），提交前经过二次确认面板。
class LockConfigSheet extends StatefulWidget {
  const LockConfigSheet({super.key, required this.app, this.existingRule});

  final DeviceApp app;
  final LockRule? existingRule;

  @override
  State<LockConfigSheet> createState() => _LockConfigSheetState();
}

class _LockConfigSheetState extends State<LockConfigSheet> {
  static const List<int> _countdownPresets = [15, 30, 60, 120, 240];

  LockMode _mode = LockMode.countdown;

  /// 原生拒绝提交的原因（比如这个应用其实已经锁着）。显示在面板里：
  /// 面板是浮层，屏幕底部的提示条会被它挡住。
  String? _submitError;

  /// 提交流程进行中：整个“二次确认→写入原生”期间禁用按钮，防止连点叠出两个确认面板。
  bool _submitting = false;

  /// 正在写原生锁定：按钮上显示小转圈。只在真正调用原生时亮，
  /// 二次确认面板打开期间不显示——无限动画会让 pumpAndSettle 永远等不完，也不好看。
  bool _locking = false;

  int? _presetMinutes = 60;
  final TextEditingController _hoursController =
      TextEditingController(text: '1');
  final TextEditingController _minutesController =
      TextEditingController(text: '0');

  late DateTime _onceStart;
  late DateTime _onceEnd;

  TimeOfDay _dailyStart = const TimeOfDay(hour: 22, minute: 0);
  TimeOfDay _dailyEnd = const TimeOfDay(hour: 7, minute: 0);
  final Set<int> _selectedDays = {1, 2, 3, 4, 5, 6, 7};

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _onceStart = now;
    _onceEnd = now.add(const Duration(hours: 2));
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
    // 每秒跟一次锁定快照：状态卡里的“剩余时间”才会持续跳动，到期立刻变“未生效”。
    final locks = context.watch<LockController>();
    final existing =
        locks.ruleFor(widget.app.packageName) ?? widget.existingRule;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(theme),
            if (existing != null) ...[
              const SizedBox(height: 16),
              _existingRuleCard(theme, existing),
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('知道了'),
              ),
            ] else ...[
              const SizedBox(height: 16),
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
                onSelectionChanged: (selection) {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _mode = selection.first;
                    _submitError = null;
                  });
                },
              ),
              const SizedBox(height: 16),
              // 模式切换时平滑展开/收起，不生硬跳变。
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 150),
                  transitionBuilder: (child, animation) =>
                      FadeTransition(opacity: animation, child: child),
                  child: KeyedSubtree(
                    key: ValueKey(_mode),
                    child: _modeSection(theme),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _preview(theme),
              if (_submitError != null) ...[
                const SizedBox(height: 10),
                _note(theme, _submitError!, isError: true),
              ],
              const SizedBox(height: 16),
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
                      onPressed: _submitting ? null : _submit,
                      child: _locking
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('确认锁定'),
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
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      );

  /// 已锁定应用的状态卡。这里只有状态和一句“不能解除”，没有任何会改动规则的东西。
  Widget _existingRuleCard(ThemeData theme, LockRule existing) {
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    final locked = existing.isLockedAt(now);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                locked ? Icons.lock : Icons.schedule,
                size: 20,
                color: locked ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Text(
                locked ? '锁定中' : '已设置 · 未生效',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: locked ? scheme.primary : scheme.onSurfaceVariant,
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
          const SizedBox(height: 12),
          _note(theme, lockCommitmentNotice(existing)),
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
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _presetMinutes = preset;
                      _submitError = null;
                    });
                  },
                ),
              ChoiceChip(
                label: const Text('自定义'),
                selected: _presetMinutes == null,
                onSelected: (_) {
                  HapticFeedback.selectionClick();
                  setState(() {
                    _presetMinutes = null;
                    _submitError = null;
                  });
                },
              ),
            ],
          ),
          // “自定义”的两个输入框平滑展开，面板高度不猛跳。
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: _presetMinutes == null
                ? Padding(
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
                  )
                : const SizedBox(width: double.infinity),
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
          const SizedBox(height: 16),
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
                  onSelected: (selected) {
                    HapticFeedback.selectionClick();
                    setState(() {
                      if (selected) {
                        _selectedDays.add(day);
                      } else {
                        _selectedDays.remove(day);
                      }
                      _submitError = null;
                    });
                  },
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
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: onTap,
    );
  }

  /// 预览行：校验失败时同一段文字就地变成 error 色。
  /// 不能用 SnackBar——提示条会被这个面板挡住，用户只会觉得按钮“没反应”。
  Widget _preview(ThemeData theme) =>
      _note(theme, _previewText(), isError: _submitError != null);

  /// 一行说明文字：前面一个小图标，颜色比正文淡。配置时的预览、“锁定后不能解除”的提示都是它。
  Widget _note(ThemeData theme, String text, {bool isError = false}) {
    final color = isError ? theme.colorScheme.error : theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, size: 20, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
      ],
    );
  }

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
            '${clockText(start)} 至 $prefix${clockText(end)} 无法打开。';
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
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      final rule = _buildRule();
      if (rule == null) {
        // 校验失败就地提示：预览行变红。提示条会被这个面板挡住，不能用。
        if (mounted) setState(() => _submitError = _previewText());
        return;
      }

      // 先取好要用的东西再 await：二次确认面板关掉后这个 context 不能再用。
      final messenger = ScaffoldMessenger.of(context);
      final navigator = Navigator.of(context);
      final confirmed = await showConfirmLockSheet(
        context,
        appLabel: widget.app.label,
        summary: lockRuleSummary(rule),
        notice: lockCommitmentNotice(rule),
      );
      if (!confirmed || !mounted) return;

      if (mounted) setState(() => _locking = true);
      try {
        await context.read<LockController>().lock(rule);
        navigator.pop();
        messenger.showSnackBar(
          SnackBar(content: Text('已为「${widget.app.label}」设置锁定')),
        );
      } on PlatformException catch (error) {
        // 原生拒绝：面板还开着，原因写在面板里（提示条在它后面，看不见）。
        if (mounted) {
          setState(() => _submitError = error.message ?? '锁定失败');
        }
      } finally {
        if (mounted) setState(() => _locking = false);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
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
