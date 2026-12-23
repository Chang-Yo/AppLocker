import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import '../data/platform/locker_api.dart';

/// 敏感权限状态：无障碍服务（硬性前提）与悬浮窗权限（可选）。
class PermissionController extends ChangeNotifier {
  PermissionController(this._api);

  final LockerApi _api;

  bool _accessibilityEnabled = false;
  bool _overlayGranted = false;
  bool _loaded = false;

  bool get accessibilityEnabled => _accessibilityEnabled;
  bool get overlayGranted => _overlayGranted;

  /// 是否至少查询过一次状态（首次查询前界面显示加载中）。
  bool get loaded => _loaded;

  Future<void> refresh() async {
    try {
      final snapshot = await _api.getPermissionStatus();
      _accessibilityEnabled = snapshot.accessibility;
      _overlayGranted = snapshot.overlay;
    } on PlatformException {
      // 通道异常时保留上一次状态，不清空以免界面闪回引导页。
    } finally {
      _loaded = true;
      notifyListeners();
    }
  }

  Future<void> openAccessibilitySettings() => _api.openAccessibilitySettings();

  Future<void> openOverlaySettings() => _api.openOverlaySettings();
}
