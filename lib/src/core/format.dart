/// 界面展示用的格式化函数。
///
/// 注意：锁定“是否生效”的判断逻辑只有一份，在原生侧（LockRule.kt）；
/// 这里只负责把原生返回的时刻格式化成给用户看的文字。
library;

import 'package:flutter/material.dart';

import '../data/lock_rule.dart';

/// 分钟数（0..1439）转 "22:00"。
String clockText(int minutesSinceMidnight) {
  final hour = (minutesSinceMidnight ~/ 60).toString().padLeft(2, '0');
  final minute = (minutesSinceMidnight % 60).toString().padLeft(2, '0');
  return '$hour:$minute';
}

/// 1=周一 … 7=周日 的短名称。
String weekdayShort(int day) => switch (day) {
      1 => '周一',
      2 => '周二',
      3 => '周三',
      4 => '周四',
      5 => '周五',
      6 => '周六',
      7 => '周日',
      _ => '未知',
    };

/// 星期集合的文字：每天 / 工作日 / 周末 / 周一、周三。
String formatDays(List<int>? days) {
  if (days == null || days.length == 7) return '每天';
  final set = days.toSet();
  if (set.length == 5 && set.containsAll(const {1, 2, 3, 4, 5})) return '工作日';
  if (set.length == 2 && set.containsAll(const {6, 7})) return '周末';
  final sorted = days.toList()..sort();
  return sorted.map(weekdayShort).join('、');
}

/// 剩余时长的文字，如 "剩余 1 小时 23 分钟" / "剩余 12 分钟 34 秒"。
String formatRemaining(Duration remaining) {
  final totalSeconds = remaining.inSeconds < 0 ? 0 : remaining.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  if (hours > 0) {
    return '剩余 $hours 小时 ${minutes.toString().padLeft(2, '0')} 分钟';
  }
  if (minutes > 0) {
    return '剩余 $minutes 分钟 ${seconds.toString().padLeft(2, '0')} 秒';
  }
  return '剩余 $seconds 秒';
}

/// 时刻的文字，如 "今天 14:30" / "明天 07:00" / "12月25日 09:00"。
String formatDateTimeLabel(DateTime dateTime, {DateTime? now}) {
  final current = now ?? DateTime.now();
  final today = DateTime(current.year, current.month, current.day);
  final target = DateTime(dateTime.year, dateTime.month, dateTime.day);
  final dayDiff = target.difference(today).inDays;
  final clock = '${dateTime.hour.toString().padLeft(2, '0')}:'
      '${dateTime.minute.toString().padLeft(2, '0')}';
  return switch (dayDiff) {
    0 => '今天 $clock',
    1 => '明天 $clock',
    -1 => '昨天 $clock',
    _ => '${dateTime.month}月${dateTime.day}日 $clock',
  };
}

String formatMillisLabel(int millis, {DateTime? now}) =>
    formatDateTimeLabel(DateTime.fromMillisecondsSinceEpoch(millis), now: now);

/// 规则的完整说明，如 "每天 22:00 至 次日 07:00"。
String lockRuleSummary(LockRule rule) => switch (rule.mode) {
      LockMode.countdown =>
        '倒计时锁定 · 解锁时间 ${formatMillisLabel(rule.untilMillis)}',
      LockMode.once =>
        '时间段 ${formatMillisLabel(rule.startAtMillis)} 至 ${formatMillisLabel(rule.untilMillis)}',
      LockMode.daily =>
        '${formatDays(rule.daysOfWeek)} ${clockText(rule.dailyStartMinutes)} 至 '
            '${rule.dailyEndMinutes <= rule.dailyStartMinutes ? '次日 ' : ''}'
            '${clockText(rule.dailyEndMinutes)}',
    };

/// “锁定之后不能解除”的一句话。确认面板和已锁定应用的状态卡都显示它，措辞只写在这一处。
/// 倒计时、时间段会到期；每日重复的不会，所以两种说法不一样。
String lockCommitmentNotice(LockRule rule) => rule.mode == LockMode.daily
    ? '每日重复的锁定不会到期：设好后不能解除、不能修改，只能卸载 AppLocker。'
    : '锁定后不能解除、不能修改，只能等到期，或卸载 AppLocker。';

/// 列表里的一行状态文字。
String lockRuleStateText(LockRule rule, {DateTime? now}) {
  final current = now ?? DateTime.now();
  if (rule.isLockedAt(current)) {
    return '锁定中 · ${formatRemaining(rule.remainingFrom(current))}';
  }
  if (rule.nextStartMillis > 0) {
    return '已设置 · ${formatMillisLabel(rule.nextStartMillis, now: current)} 开始锁定';
  }
  return '已设置 · 未生效';
}

int minutesFromTimeOfDay(TimeOfDay time) => time.hour * 60 + time.minute;
