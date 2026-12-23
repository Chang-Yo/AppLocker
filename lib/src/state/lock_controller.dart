import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import '../data/lock_rule.dart';
import '../data/platform/locker_api.dart';

/// 锁定规则的界面侧缓存。
///
/// 权威数据在原生 LockStore 里；这里保存一份快照供界面展示：
/// - 每秒走一次时钟，让“剩余时间”持续跳动；
/// - 快照里的“有效期结束时刻 / 下次开始时刻”到达时，从原生重新拉取一次，
///   让每日锁定时段的开始、倒计时的结束及时反映到界面上。
class LockController extends ChangeNotifier {
  LockController(this._api);

  final LockerApi _api;
  final Map<String, LockRule> _rules = {};

  Timer? _ticker;
  bool _refreshing = false;

  List<LockRule> get rules => _rules.values.toList(growable: false);

  LockRule? ruleFor(String packageName) => _rules[packageName];

  int activeLockCountAt(DateTime now) =>
      _rules.values.where((rule) => rule.isLockedAt(now)).length;

  Future<void> reload() async {
    try {
      final list = await _api.getLocks();
      _rules
        ..clear()
        ..addEntries(list.map((rule) => MapEntry(rule.packageName, rule)));
    } on PlatformException {
      // 拉取失败时保留现有快照。
    } finally {
      notifyListeners();
      _syncTicker();
    }
  }

  Future<void> lock(LockRule rule) async {
    final saved = await _api.setLock(rule);
    _rules[saved.packageName] = saved;
    notifyListeners();
    _syncTicker();
  }

  Future<void> unlock(String packageName) async {
    await _api.removeLock(packageName);
    _rules.remove(packageName);
    notifyListeners();
    _syncTicker();
  }

  void _syncTicker() {
    if (_rules.isEmpty) {
      _ticker?.cancel();
      _ticker = null;
      return;
    }
    _ticker ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => _onTick(),
    );
  }

  void _onTick() {
    final nowMillis = DateTime.now().millisecondsSinceEpoch;
    final needsRefresh = _rules.values.any((rule) {
      final windowEnded = rule.currentWindowEndMillis > 0 &&
          rule.currentWindowEndMillis <= nowMillis;
      final scheduledStartReached =
          rule.nextStartMillis > 0 && rule.nextStartMillis <= nowMillis;
      return windowEnded || scheduledStartReached;
    });
    notifyListeners();
    if (needsRefresh && !_refreshing) {
      _refreshing = true;
      unawaited(_refreshAfterBoundary());
    }
  }

  Future<void> _refreshAfterBoundary() async {
    try {
      await reload();
    } finally {
      _refreshing = false;
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
