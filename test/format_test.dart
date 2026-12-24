import 'package:app_locker/src/core/format.dart';
import 'package:app_locker/src/data/lock_rule.dart';
import 'package:flutter/material.dart' show TimeOfDay;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('clockText / weekdayShort', () {
    test('分钟数转时刻', () {
      expect(clockText(0), '00:00');
      expect(clockText(22 * 60), '22:00');
      expect(clockText(7 * 60 + 5), '07:05');
    });

    test('星期名称', () {
      expect(weekdayShort(1), '周一');
      expect(weekdayShort(6), '周六');
      expect(weekdayShort(9), '未知');
    });
  });

  group('formatDays', () {
    test('null 或整周显示「每天」', () {
      expect(formatDays(null), '每天');
      expect(formatDays([1, 2, 3, 4, 5, 6, 7]), '每天');
    });

    test('工作日与周末的缩写', () {
      expect(formatDays([1, 2, 3, 4, 5]), '工作日');
      expect(formatDays([6, 7]), '周末');
    });

    test('其他组合按序列出', () {
      expect(formatDays([5, 1, 3]), '周一、周三、周五');
    });
  });

  group('formatRemaining', () {
    test('小时/分钟/秒三种粒度', () {
      expect(formatRemaining(const Duration(hours: 1, minutes: 23, seconds: 9)),
          '剩余 1 小时 23 分钟');
      expect(formatRemaining(const Duration(minutes: 12, seconds: 34)),
          '剩余 12 分钟 34 秒');
      expect(formatRemaining(const Duration(seconds: 45)), '剩余 45 秒');
    });

    test('负数按 0 处理', () {
      expect(formatRemaining(const Duration(seconds: -5)), '剩余 0 秒');
    });
  });

  group('formatDateTimeLabel', () {
    final now = DateTime(2026, 12, 23, 15, 0);

    test('今天 / 明天 / 昨天 / 其他日期', () {
      expect(formatDateTimeLabel(DateTime(2026, 12, 23, 22, 0), now: now),
          '今天 22:00');
      expect(formatDateTimeLabel(DateTime(2026, 12, 24, 7, 0), now: now),
          '明天 07:00');
      expect(formatDateTimeLabel(DateTime(2026, 12, 22, 9, 5), now: now),
          '昨天 09:05');
      expect(formatDateTimeLabel(DateTime(2026, 12, 30, 9, 5), now: now),
          '12月30日 09:05');
    });
  });

  group('lockRuleSummary', () {
    test('每日重复规则跨午夜时标注「次日」', () {
      const rule = LockRule(
        packageName: 'com.example.app',
        mode: LockMode.daily,
        dailyStartMinutes: 22 * 60,
        dailyEndMinutes: 7 * 60,
        daysOfWeek: [1, 2, 3, 4, 5],
      );
      expect(lockRuleSummary(rule), '工作日 22:00 至 次日 07:00');
    });

    test('每日重复规则不跨午夜时不标注', () {
      const rule = LockRule(
        packageName: 'com.example.app',
        mode: LockMode.daily,
        dailyStartMinutes: 9 * 60,
        dailyEndMinutes: 12 * 60,
      );
      expect(lockRuleSummary(rule), '每天 09:00 至 12:00');
    });
  });

  group('lockRuleStateText', () {
    final now = DateTime(2026, 12, 23, 15, 0);

    test('生效中显示剩余时间', () {
      final rule = LockRule(
        packageName: 'com.example.app',
        mode: LockMode.countdown,
        untilMillis: now.add(const Duration(minutes: 30)).millisecondsSinceEpoch,
        currentWindowEndMillis:
            now.add(const Duration(minutes: 30)).millisecondsSinceEpoch,
      );
      expect(lockRuleStateText(rule, now: now), startsWith('锁定中 · 剩余 30 分'));
    });

    test('已设置但未生效时显示开始时刻', () {
      final rule = LockRule(
        packageName: 'com.example.app',
        mode: LockMode.daily,
        dailyStartMinutes: 22 * 60,
        dailyEndMinutes: 7 * 60,
        nextStartMillis:
            now.add(const Duration(hours: 7)).millisecondsSinceEpoch,
      );
      expect(lockRuleStateText(rule, now: now), '已设置 · 今天 22:00 开始锁定');
    });
  });

  group('minutesFromTimeOfDay', () {
    test('TimeOfDay 转分钟数', () {
      expect(
        minutesFromTimeOfDay(const TimeOfDay(hour: 7, minute: 5)),
        7 * 60 + 5,
      );
    });
  });

  group('lockCommitmentNotice', () {
    const countdown = LockRule(
      packageName: 'com.example.app',
      mode: LockMode.countdown,
    );
    const once = LockRule(packageName: 'com.example.app', mode: LockMode.once);
    const daily = LockRule(packageName: 'com.example.app', mode: LockMode.daily);

    test('每种锁定都写明“不能解除、不能修改”和“卸载 AppLocker”', () {
      for (final rule in [countdown, once, daily]) {
        final notice = lockCommitmentNotice(rule);
        expect(notice, contains('不能解除、不能修改'));
        expect(notice, contains('卸载 AppLocker'));
      }
    });

    test('倒计时和时间段会到期，所以说“等到期”；每日重复不会，所以说“不会到期”', () {
      expect(lockCommitmentNotice(countdown), '锁定后不能解除、不能修改，只能等到期，或卸载 AppLocker。');
      expect(lockCommitmentNotice(once), lockCommitmentNotice(countdown));
      expect(
        lockCommitmentNotice(daily),
        '每日重复的锁定不会到期：设好后不能解除、不能修改，只能卸载 AppLocker。',
      );
      expect(lockCommitmentNotice(daily), isNot(contains('等到期')));
    });
  });
}
