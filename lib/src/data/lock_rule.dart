/// 锁定方式的 Dart 侧表示，wire 值与原生 LockMode 的 wire 值一一对应。
enum LockMode {
  countdown('countdown'),
  once('once'),
  daily('daily');

  const LockMode(this.wire);

  final String wire;

  static LockMode? fromWire(String? wire) => switch (wire) {
        'countdown' => LockMode.countdown,
        'once' => LockMode.once,
        'daily' => LockMode.daily,
        _ => null,
      };
}

/// 一条锁定规则。字段与原生 LockRule 的 JSON 一一对应；
/// activeNow / currentWindowEndMillis / nextStartMillis 由原生按“查询那一刻”算好返回。
class LockRule {
  const LockRule({
    required this.packageName,
    required this.mode,
    this.startAtMillis = 0,
    this.untilMillis = 0,
    this.dailyStartMinutes = 0,
    this.dailyEndMinutes = 0,
    this.daysOfWeek,
    this.label,
    this.createdAtMillis = 0,
    this.activeNow = false,
    this.currentWindowEndMillis = 0,
    this.nextStartMillis = 0,
  });

  final String packageName;
  final LockMode mode;

  /// 单次时间段锁定的开始时刻；其他模式为 0。
  final int startAtMillis;

  /// 倒计时 / 单次时间段锁定的结束时刻；daily 模式不用。
  final int untilMillis;

  /// daily 模式：开始时刻，当天 0 点起的分钟数（0..1439）。
  final int dailyStartMinutes;

  /// daily 模式：结束时刻；小于开始时刻表示跨过午夜。
  final int dailyEndMinutes;

  /// daily 模式选中的星期（1=周一 … 7=周日）；null 表示每天。
  final List<int>? daysOfWeek;

  /// 锁定时记录的应用名称，用于拦截页显示。
  final String? label;
  final int createdAtMillis;

  /// 原生按查询时刻计算的状态字段。
  final bool activeNow;
  final int currentWindowEndMillis;
  final int nextStartMillis;

  /// 以 [now] 为基准的即时判断：只依赖“当前生效区间何时结束”这一个时刻。
  bool isLockedAt(DateTime now) =>
      currentWindowEndMillis > now.millisecondsSinceEpoch;

  Duration remainingFrom(DateTime now) =>
      Duration(milliseconds: currentWindowEndMillis - now.millisecondsSinceEpoch);

  static LockRule fromMap(Map<Object?, Object?> map) {
    final mode = LockMode.fromWire(map['mode'] as String?);
    if (mode == null) {
      throw FormatException('未知的锁定方式: ${map['mode']}');
    }
    final rawDays = map['daysOfWeek'] as List<Object?>?;
    return LockRule(
      packageName: map['packageName']! as String,
      mode: mode,
      startAtMillis: _asInt(map['startAtMillis']),
      untilMillis: _asInt(map['untilMillis']),
      dailyStartMinutes: _asInt(map['dailyStartMinutes']),
      dailyEndMinutes: _asInt(map['dailyEndMinutes']),
      daysOfWeek: rawDays?.map((day) => (day! as num).toInt()).toList(),
      label: map['label'] as String?,
      createdAtMillis: _asInt(map['createdAtMillis']),
      activeNow: map['activeNow'] == true,
      currentWindowEndMillis: _asInt(map['currentWindowEndMillis']),
      nextStartMillis: _asInt(map['nextStartMillis']),
    );
  }

  /// 写入原生时提交的字段（不含原生计算的展示字段）。
  Map<String, Object?> toRequestMap() => {
        'packageName': packageName,
        'mode': mode.wire,
        'startAtMillis': startAtMillis,
        'untilMillis': untilMillis,
        'dailyStartMinutes': dailyStartMinutes,
        'dailyEndMinutes': dailyEndMinutes,
        'daysOfWeek': daysOfWeek,
        'label': label,
        'createdAtMillis': createdAtMillis,
      };

  static int _asInt(Object? value) => (value as num?)?.toInt() ?? 0;
}
