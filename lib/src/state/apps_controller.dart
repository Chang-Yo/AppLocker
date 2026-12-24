import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';

import '../data/device_app.dart';
import '../data/platform/locker_api.dart';

/// 已安装应用列表 + 图标缓存 + 搜索/过滤条件。
class AppsController extends ChangeNotifier {
  AppsController(this._api);

  final LockerApi _api;

  final Map<String, Uint8List?> _iconCache = {};
  final Map<String, Future<Uint8List?>> _iconRequests = {};

  List<DeviceApp> _apps = const [];
  bool _loading = false;
  String? _error;
  String _query = '';
  bool _onlyLocked = false;
  bool _hideSystemApps = false;
  StreamSubscription<String>? _packageEvents;

  bool get isLoading => _loading;
  String get query => _query;
  bool get onlyLocked => _onlyLocked;
  bool get hideSystemApps => _hideSystemApps;

  List<DeviceApp> get apps => _apps;

  /// 最近一次列表读取失败的原因；成功后清空。
  /// 界面用它区分“加载失败”和“搜索/筛选后没有结果”——失败不能谎报成空结果。
  String? get error => _error;

  Future<void> reload() async {
    _loading = true;
    notifyListeners();
    try {
      _apps = await _api.listApps();
      _error = null;
    } on PlatformException {
      // 拉取失败时保留旧列表，但把失败暴露给界面。
      _error = '无法读取应用列表';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// 订阅应用安装/卸载事件，列表自动刷新（进入主界面后调用一次）。
  void listenToPackageEvents() {
    _packageEvents ??= _api.packageEvents().listen((event) {
      if (event == 'packagesChanged') {
        _iconCache.clear();
        _iconRequests.clear();
        unawaited(reload());
      }
    });
  }

  void setQuery(String query) {
    if (_query == query) return;
    _query = query;
    notifyListeners();
  }

  void setOnlyLocked(bool value) {
    if (_onlyLocked == value) return;
    _onlyLocked = value;
    notifyListeners();
  }

  void setHideSystemApps(bool value) {
    if (_hideSystemApps == value) return;
    _hideSystemApps = value;
    notifyListeners();
  }

  List<DeviceApp> visibleApps({
    required bool Function(String packageName) isLocked,
  }) {
    final normalizedQuery = _query.trim().toLowerCase();
    return _apps.where((app) {
      if (_hideSystemApps && app.isSystem) return false;
      if (_onlyLocked && !isLocked(app.packageName)) return false;
      if (normalizedQuery.isEmpty) return true;
      return app.label.toLowerCase().contains(normalizedQuery) ||
          app.packageName.toLowerCase().contains(normalizedQuery);
    }).toList(growable: false);
  }

  /// 取应用图标（PNG 字节），结果会缓存；同一应用并发请求只发一次通道调用。
  Future<Uint8List?> iconFor(String packageName) {
    final cached = _iconCache[packageName];
    if (cached != null) {
      return _iconRequests.putIfAbsent(
        packageName,
        () => Future.value(cached),
      );
    }
    return _iconRequests.putIfAbsent(packageName, () async {
      try {
        final bytes = await _api.getIcon(packageName);
        _iconCache[packageName] = bytes;
        return bytes;
      } on PlatformException {
        _iconCache[packageName] = null;
        return null;
      }
    });
  }

  @override
  void dispose() {
    _packageEvents?.cancel();
    super.dispose();
  }
}
