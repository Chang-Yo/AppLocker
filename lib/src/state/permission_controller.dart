import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import '../data/platform/locker_api.dart';

/// 权限与守护状态：无障碍服务、守护服务、电池优化白名单、通知、设备管理、深度模式。
class PermissionController extends ChangeNotifier {
  PermissionController(this._api);

  final LockerApi _api;

  bool _accessibilityConfigured = false;
  bool _accessibilityConnected = false;
  bool _guardRunning = false;
  String? _guardStartError;
  bool _batteryExempt = false;
  bool _notificationsEnabled = false;
  bool _deviceAdmin = false;
  bool _deviceOwner = false;
  bool _activityStatsEnabled = true;
  bool _loaded = false;

  /// 系统设置里的无障碍开关是否开着（不代表服务真的连上）。
  bool get accessibilityConfigured => _accessibilityConfigured;

  /// 无障碍服务此刻是否真的连接并运行。
  bool get accessibilityConnected => _accessibilityConnected;

  /// 无障碍服务是否真正可用（以服务已连接为准）。
  bool get accessibilityEnabled => _accessibilityConnected;

  bool get guardRunning => _guardRunning;

  /// 上一次守护服务启动失败的原因；正常时为 null。
  String? get guardStartError => _guardStartError;

  bool get batteryExempt => _batteryExempt;
  bool get notificationsEnabled => _notificationsEnabled;
  bool get deviceAdmin => _deviceAdmin;
  bool get deviceOwner => _deviceOwner;
  bool get activityStatsEnabled => _activityStatsEnabled;

  /// 拦截是否有执行者：要么无障碍服务真正连着（盖住被锁应用），要么深度模式开着（系统直接暂停）。
  /// 只是“设置里开关还挂着但服务断开了”不算。
  bool get blockingReady => accessibilityEnabled || _deviceOwner;

  /// 是否至少查询过一次状态（首次查询前界面显示加载中）。
  bool get loaded => _loaded;

  Future<void> refresh() async {
    try {
      final snapshot = await _api.getPermissionStatus();
      _accessibilityConfigured = snapshot.accessibilityConfigured;
      _accessibilityConnected = snapshot.accessibilityConnected;
      _guardRunning = snapshot.guardRunning;
      _guardStartError = snapshot.guardStartError;
      _batteryExempt = snapshot.batteryExempt;
      _notificationsEnabled = snapshot.notificationsEnabled;
      _deviceAdmin = snapshot.deviceAdmin;
      _deviceOwner = snapshot.deviceOwner;
      _activityStatsEnabled = snapshot.activityStatsEnabled;
    } on PlatformException {
      // 通道异常时保留上一次状态，不清空以免界面闪回引导页。
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> openAccessibilitySettings() => _api.openAccessibilitySettings();

  /// 再试一次启动守护服务（平时它在主界面回到前台时自动启动）。
  Future<bool> startGuard() => _api.startGuard();

  Future<void> requestBatteryExemption() => _api.requestBatteryExemption();

  Future<void> openNotificationSettings() => _api.openNotificationSettings();

  Future<void> requestDeviceAdmin() => _api.requestDeviceAdmin();

  Future<bool> leaveDeepMode() => _api.leaveDeepMode();

  /// 打开或关闭匿名的每日使用统计。切换失败时恢复原状态。
  Future<void> setActivityStatsEnabled(bool enabled) async {
    final previous = _activityStatsEnabled;
    _activityStatsEnabled = enabled;
    notifyListeners();
    try {
      _activityStatsEnabled = await _api.setActivityStatsEnabled(enabled);
    } on PlatformException {
      _activityStatsEnabled = previous;
    }
    notifyListeners();
  }
}
