import 'package:flutter/services.dart';

import '../device_app.dart';
import '../lock_rule.dart';

/// 权限状态快照。
class PermissionSnapshot {
  const PermissionSnapshot({
    required this.accessibility,
    required this.overlay,
  });

  /// 无障碍服务是否已开启（使用本应用的硬性前提）。
  final bool accessibility;

  /// 悬浮窗权限是否已授予（可选，决定用哪种拦截方式）。
  final bool overlay;
}

/// 与 Android 原生层通信的唯一入口。
///
/// 通道名与 Kotlin 侧 channels/LockerChannels.kt 中的常量保持一致：
/// - app_locker/locks       锁定规则读写
/// - app_locker/apps        已安装应用列表与图标
/// - app_locker/permissions 敏感权限状态与跳转
/// - app_locker/events      应用安装/卸载事件
class LockerApi {
  static const MethodChannel _locks = MethodChannel('app_locker/locks');
  static const MethodChannel _apps = MethodChannel('app_locker/apps');
  static const MethodChannel _permissions =
      MethodChannel('app_locker/permissions');
  static const EventChannel _events = EventChannel('app_locker/events');

  Future<List<LockRule>> getLocks() async {
    final raw = await _locks.invokeListMethod<Object?>('getLocks') ?? const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(LockRule.fromMap)
        .toList();
  }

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

  Future<bool> removeLock(String packageName) async =>
      await _locks.invokeMethod<bool>('removeLock', {
        'packageName': packageName,
      }) ??
      false;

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
    final raw = await _permissions
            .invokeMapMethod<Object?, Object?>('getStatus') ??
        const {};
    return PermissionSnapshot(
      accessibility: raw['accessibility'] == true,
      overlay: raw['overlay'] == true,
    );
  }

  Future<void> openAccessibilitySettings() =>
      _permissions.invokeMethod<void>('openAccessibilitySettings');

  Future<void> openOverlaySettings() =>
      _permissions.invokeMethod<void>('openOverlaySettings');

  /// 应用被安装/卸载/覆盖安装时发出的 "packagesChanged" 事件。
  Stream<String> packageEvents() => _events
      .receiveBroadcastStream()
      .map((event) =>
          event is Map ? (event['type']?.toString() ?? '') : '')
      .where((type) => type.isNotEmpty);
}
