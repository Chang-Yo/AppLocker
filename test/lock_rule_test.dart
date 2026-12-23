import 'package:app_locker/src/data/lock_rule.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LockRule.fromMap', () {
    test('解析倒计时规则（含原生计算的状态字段）', () {
      final rule = LockRule.fromMap({
        'packageName': 'com.example.app',
        'mode': 'countdown',
        'startAtMillis': 0,
        'untilMillis': 1000,
        'dailyStartMinutes': 0,
        'dailyEndMinutes': 0,
        'daysOfWeek': null,
        'label': '示例',
        'createdAtMillis': 500,
        'activeNow': true,
        'currentWindowEndMillis': 1000,
        'nextStartMillis': 0,
      });

      expect(rule.mode, LockMode.countdown);
      expect(rule.packageName, 'com.example.app');
      expect(rule.label, '示例');
      expect(rule.activeNow, isTrue);
      expect(rule.currentWindowEndMillis, 1000);
      expect(rule.isLockedAt(DateTime.fromMillisecondsSinceEpoch(999)), isTrue);
      expect(rule.isLockedAt(DateTime.fromMillisecondsSinceEpoch(1000)), isFalse);
    });

    test('解析每日重复规则（星期列表与跨午夜时刻）', () {
      final rule = LockRule.fromMap({
        'packageName': 'com.example.app',
        'mode': 'daily',
        'startAtMillis': 0,
        'untilMillis': 0,
        'dailyStartMinutes': 22 * 60,
        'dailyEndMinutes': 7 * 60,
        'daysOfWeek': [1, 3, 5],
        'label': null,
        'createdAtMillis': 0,
        'activeNow': false,
        'currentWindowEndMillis': 0,
        'nextStartMillis': 123456,
      });

      expect(rule.mode, LockMode.daily);
      expect(rule.dailyStartMinutes, 1320);
      expect(rule.dailyEndMinutes, 420);
      expect(rule.daysOfWeek, [1, 3, 5]);
      expect(rule.label, isNull);
      expect(rule.nextStartMillis, 123456);
    });

    test('未知的 mode 抛出 FormatException', () {
      expect(
        () => LockRule.fromMap({'packageName': 'x', 'mode': 'weekly'}),
        throwsFormatException,
      );
    });
  });

  group('LockRule.toRequestMap', () {
    test('只提交写入所需字段，不含展示字段', () {
      const rule = LockRule(
        packageName: 'com.example.app',
        mode: LockMode.once,
        startAtMillis: 100,
        untilMillis: 200,
        createdAtMillis: 50,
        label: '示例',
        activeNow: true,
        currentWindowEndMillis: 200,
        nextStartMillis: 0,
      );

      final map = rule.toRequestMap();
      expect(map['packageName'], 'com.example.app');
      expect(map['mode'], 'once');
      expect(map['startAtMillis'], 100);
      expect(map['untilMillis'], 200);
      expect(map['createdAtMillis'], 50);
      expect(map.containsKey('activeNow'), isFalse);
      expect(map.containsKey('currentWindowEndMillis'), isFalse);
    });
  });

  group('LockMode.fromWire', () {
    test('已知取值与未知取值', () {
      expect(LockMode.fromWire('countdown'), LockMode.countdown);
      expect(LockMode.fromWire('once'), LockMode.once);
      expect(LockMode.fromWire('daily'), LockMode.daily);
      expect(LockMode.fromWire('bogus'), isNull);
      expect(LockMode.fromWire(null), isNull);
    });
  });
}
