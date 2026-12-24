import 'package:flutter/services.dart';

import '../device_app.dart';
import '../lock_rule.dart';

/// 权限与守护状态快照。
class PermissionSnapshot {
  const PermissionSnapshot({
    required this.accessibilityConfigured,
    required this.accessibilityConnected,
    required this.guardRunning,
    required this.batteryExempt,
    required this.notificationsEnabled,
    this.guardStartError,
    this.deviceAdmin = false,
    this.deviceOwner = false,
    this.activityStatsEnabled = true,
  });

  /// 系统设置里的无障碍开关是否开着（含启用列表里有 AppLocker）。
  /// 只代表“已配置”，不代表服务真的连上了。
  final bool accessibilityConfigured;

  /// 无障碍服务此刻是否真的被系统绑定并运行（只有这时拦截才生效）。
  final bool accessibilityConnected;

  /// 无障碍服务是否真正可用（以服务已连接为准）。
  bool get accessibility => accessibilityConnected;

  /// 守护服务（前台服务）是否正在运行。它不负责拦截，只负责让进程不被系统回收。
  final bool guardRunning;

  /// 上一次守护服务启动失败的原因（原生侧返回的短代码）；正常时为 null。
  final String? guardStartError;

  /// 电池优化是否已对本应用关闭。没关闭的话，部分系统的“一键清理”会把 AppLocker 杀掉。
  final bool batteryExempt;

  /// 系统通知是否对本应用开启（常驻的“守护中”通知靠它显示）。
  final bool notificationsEnabled;

  /// AppLocker 是否是“设备管理应用”：激活后系统设置里的“强行停止”点了没有反应，卸载要先停用它。
  final bool deviceAdmin;

  /// 深度模式：AppLocker 是否是“设备所有者”。是的话锁定由系统直接暂停被锁应用，不依赖无障碍服务。
  final bool deviceOwner;

  /// 匿名使用统计是否开启（默认开启，可在关于页底部关闭）。
  final bool activityStatsEnabled;
}

/// 条款确认状态。
class TermsStatus {
  const TermsStatus({required this.accepted, required this.version});

  /// 用户是否已确认过当前版本的条款。
  final bool accepted;

  /// 原生侧当前条款的版本号；条款内容有实质变化时原生会加一，用户需要重新确认。
  final int version;
}

/// 与 Android 原生层通信的唯一入口。
///
/// 通道名与 Kotlin 侧 channels/LockerChannels.kt 中的常量保持一致：
/// - app_locker/locks       锁定规则读写
/// - app_locker/apps        已安装应用列表与图标
/// - app_locker/permissions 权限与守护状态、跳转到系统设置
/// - app_locker/terms       条款确认
/// - app_locker/events      应用安装/卸载事件
/// - app_locker/updates     应用内更新：版本号、安装权限、把安装包交给系统安装器
class LockerApi {
  static const MethodChannel _locks = MethodChannel('app_locker/locks');
  static const MethodChannel _apps = MethodChannel('app_locker/apps');
  static const MethodChannel _permissions = MethodChannel(
    'app_locker/permissions',
  );
  static const MethodChannel _terms = MethodChannel('app_locker/terms');
  static const EventChannel _events = EventChannel('app_locker/events');
  static const MethodChannel _updates = MethodChannel('app_locker/updates');

  Future<List<LockRule>> getLocks() async {
    final raw = await _locks.invokeListMethod<Object?>('getLocks') ?? const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(LockRule.fromMap)
        .toList();
  }

  /// 新增一条锁定规则，返回原生保存后的规则。这个应用已经有没到期的规则时原生会拒绝
  /// （抛 PlatformException，code 为 already_locked）——已有的规则不能覆盖。
  Future<LockRule> setLock(LockRule rule) async {
    final raw = await _locks.invokeMapMethod<Object?, Object?>(
      'setLock',
      rule.toRequestMap(),
    );
    if (raw == null) {
      throw const FormatException('setLock 未返回锁定结果');
    }
    return LockRule.fromMap(raw);
  }

  // 这里没有“removeLock”：规则一经确认就只能等它到期或卸载 AppLocker，
  // 原生侧也没有对应的接口，界面层想调也调不到。

  Future<List<DeviceApp>> listApps() async {
    final raw = await _apps.invokeListMethod<Object?>('listApps') ?? const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(DeviceApp.fromMap)
        .toList();
  }

  Future<Uint8List?> getIcon(String packageName) =>
      _apps.invokeMethod<Uint8List>('getIcon', {'packageName': packageName});

  Future<PermissionSnapshot> getPermissionStatus() async {
    final raw =
        await _permissions.invokeMapMethod<Object?, Object?>('getStatus') ??
        const {};
    final legacyAccessibility = raw['accessibility'] == true;
    final hasSplitFields =
        raw.containsKey('accessibilityConfigured') ||
        raw.containsKey('accessibilityConnected');
    return PermissionSnapshot(
      accessibilityConfigured: hasSplitFields
          ? raw['accessibilityConfigured'] == true
          : legacyAccessibility,
      accessibilityConnected: hasSplitFields
          ? raw['accessibilityConnected'] == true
          : legacyAccessibility,
      guardRunning: raw['guardRunning'] == true,
      guardStartError: raw['guardStartError']?.toString(),
      batteryExempt: raw['batteryExempt'] == true,
      notificationsEnabled: raw['notificationsEnabled'] == true,
      deviceAdmin: raw['deviceAdmin'] == true,
      deviceOwner: raw['deviceOwner'] == true,
      activityStatsEnabled: raw['activityStatsEnabled'] != false,
    );
  }

  /// 打开或关闭匿名的每日使用统计，返回原生侧保存后的状态。
  Future<bool> setActivityStatsEnabled(bool enabled) async =>
      await _permissions.invokeMethod<bool>('setActivityStats', enabled) ??
      enabled;

  Future<void> openAccessibilitySettings() =>
      _permissions.invokeMethod<void>('openAccessibilitySettings');

  /// 让原生侧再试一次启动守护服务，返回它现在是否在运行。
  Future<bool> startGuard() async =>
      await _permissions.invokeMethod<bool>('startGuard') ?? false;

  /// 弹出系统的“允许始终在后台运行”对话框。
  Future<void> requestBatteryExemption() =>
      _permissions.invokeMethod<void>('requestBatteryExemption');

  Future<void> openNotificationSettings() =>
      _permissions.invokeMethod<void>('openNotificationSettings');

  /// 弹出系统的“激活设备管理应用”对话框。
  Future<void> requestDeviceAdmin() =>
      _permissions.invokeMethod<void>('requestDeviceAdmin');

  /// 退出深度模式：恢复所有被暂停的应用、放弃设备所有者、停用设备管理应用。
  Future<bool> leaveDeepMode() async =>
      await _permissions.invokeMethod<bool>('leaveDeepMode') ?? false;

  Future<TermsStatus> getTermsStatus() async {
    final raw =
        await _terms.invokeMapMethod<Object?, Object?>('getStatus') ?? const {};
    return TermsStatus(
      accepted: raw['accepted'] == true,
      version: (raw['version'] as num?)?.toInt() ?? 0,
    );
  }

  /// 记录“用户已确认当前条款”，原生侧同时会启动守护服务。
  Future<TermsStatus> acceptTerms() async {
    final raw = await _terms.invokeMapMethod<Object?, Object?>('accept');
    if (raw == null) {
      throw PlatformException(code: 'terms', message: 'accept 未返回状态');
    }
    return TermsStatus(
      accepted: raw['accepted'] == true,
      version: (raw['version'] as num?)?.toInt() ?? 0,
    );
  }

  /// 应用被安装/卸载/覆盖安装时发出的 "packagesChanged" 事件。
  Stream<String> packageEvents() => _events
      .receiveBroadcastStream()
      .map((event) => event is Map ? (event['type']?.toString() ?? '') : '')
      .where((type) => type.isNotEmpty);

  // ---- 应用内更新 ----

  /// 系统里实际安装的版本号（Android 的 versionName，来自 pubspec.yaml 的 version）。
  Future<String> currentVersion() async =>
      await _updates.invokeMethod<String>('version') ?? '';

  /// 系统版本（例如 "Android 13"），提交反馈时一并带上。
  Future<String> osVersion() async =>
      await _updates.invokeMethod<String>('osVersion') ?? '';

  /// 用户是否已在系统设置里允许本应用“安装未知应用”。
  Future<bool> canInstallPackages() async =>
      await _updates.invokeMethod<bool>('canInstall') ?? false;

  /// 打开系统的“允许来自此来源的应用”设置页（只针对本应用）。
  Future<void> openInstallPermissionSettings() =>
      _updates.invokeMethod<void>('openInstallPermissionSettings');

  /// 下载安装包用的目录（应用私有的缓存目录）。
  Future<String> updateDirectory() async =>
      await _updates.invokeMethod<String>('updateDirectory') ?? '';

  /// 把下载好的安装包交给系统安装器；之后由系统的界面让用户确认装不装。
  Future<bool> installApk(String path) async =>
      await _updates.invokeMethod<bool>('install', {'path': path}) ?? false;
}
