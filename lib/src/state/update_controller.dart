import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/constants.dart';
import '../data/platform/locker_api.dart';
import '../data/update_info.dart';

/// 更新走到哪一步了。
enum UpdateStage {
  /// 还没检查，或者上一次的结果已经处理完。
  idle,

  /// 正在读版本信息。
  checking,

  /// 服务器上的版本不比本机的新。
  upToDate,

  /// 有新版本，等用户确认要不要更新。
  available,

  /// 等用户去系统设置里允许“安装未知应用”。
  needPermission,

  /// 正在下载安装包。
  downloading,

  /// 下载没有完成，原因见 [UpdateController.message]。
  downloadFailed,

  /// 系统安装器已经调起，接下来是系统的界面。
  installing,

  /// 检查更新失败（连不上服务器、版本信息格式不对等），原因见 [UpdateController.message]。
  failed,
}

/// 更新没做成的原因；消息是写给用户看的。
class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 检查更新、下载安装包、交给系统安装器。
///
/// 只在用户主动点“检查更新”之后才读 [manifestUrl] 里的版本号：
/// 有新版本才在用户确认后下载。装不装最终由系统安装器的界面让用户确认，应用自己装不了。
class UpdateController extends ChangeNotifier {
  UpdateController(
    this._api, {
    String manifestUrl = latestVersionUrl,
    this.timeout = const Duration(seconds: 20),
  }) : manifestUrl = Uri.parse(manifestUrl);

  final LockerApi _api;

  /// 版本信息文件（latest.json）的地址。测试时指向本地服务器。
  final Uri manifestUrl;

  /// 连接、等待服务器回应的最长时间。下载开始之后不设总时长（文件大、网速不确定）。
  final Duration timeout;

  String _currentVersion = '';
  UpdateStage _stage = UpdateStage.idle;
  UpdateInfo? _update;
  double _progress = 0;
  String _message = '';
  HttpClient? _client;
  bool _cancelled = false;

  /// 系统里实际安装的版本号，如 "1.0.0"。
  String get currentVersion => _currentVersion;

  UpdateStage get stage => _stage;

  /// 服务器上的新版本信息；[UpdateStage.available] 及之后的阶段才有值。
  UpdateInfo? get update => _update;

  /// 下载进度，0 到 1。
  double get progress => _progress;

  /// 失败原因，[UpdateStage.failed] 和 [UpdateStage.downloadFailed] 时有值。
  String get message => _message;

  /// 读系统里实际安装的版本号。
  Future<void> load() async {
    try {
      _currentVersion = await _api.currentVersion();
    } on PlatformException {
      // 读不到就留空：关于页不显示版本号，检查更新时会报“版本号格式不对”。
    }
    notifyListeners();
  }

  /// 向服务器查询有没有新版本。
  Future<void> check() async {
    if (_stage == UpdateStage.checking || _stage == UpdateStage.downloading) {
      return;
    }
    _setStage(UpdateStage.checking);
    try {
      final info = UpdateInfo.parse(
        await _fetchText(manifestUrl),
        manifestUrl: manifestUrl,
      );
      if (isNewerVersion(info.version, _currentVersion)) {
        _update = info;
        _setStage(UpdateStage.available);
      } else {
        _setStage(UpdateStage.upToDate);
      }
    } on FormatException catch (error) {
      _fail(error.message);
    } on UpdateException catch (error) {
      _fail(error.message);
    } on IOException {
      _fail('网络连接失败');
    } on TimeoutException {
      _fail('网络连接失败');
    } catch (_) {
      _fail('未知错误');
    }
  }

  /// 用户确认要更新：能安装就直接下载，否则先去系统设置里允许“安装未知应用”。
  Future<void> startUpdate() async {
    if (_stage != UpdateStage.available) return;
    if (await _api.canInstallPackages()) {
      await _download();
    } else {
      _setStage(UpdateStage.needPermission);
    }
  }

  /// 打开系统的“允许来自此来源的应用”设置页。
  Future<void> openInstallPermissionSettings() =>
      _api.openInstallPermissionSettings();

  /// 界面回到前台时调用：正等着用户授权的话，现在重新检查，允许了就开始下载。
  Future<void> onResume() async {
    if (_stage != UpdateStage.needPermission) return;
    if (await _api.canInstallPackages()) await _download();
  }

  /// 下载中断后再来一次。
  Future<void> retryDownload() async {
    if (_stage != UpdateStage.downloadFailed) return;
    await _download();
  }

  /// 放弃下载，回到“等用户确认”的状态。
  void cancelDownload() {
    if (_stage != UpdateStage.downloading) return;
    _cancelled = true;
    _client?.close(force: true);
    _setStage(UpdateStage.available);
  }

  void _setStage(UpdateStage stage) {
    _stage = stage;
    notifyListeners();
  }

  void _fail(String message) {
    _message = message;
    _setStage(UpdateStage.failed);
  }

  HttpClient _newClient() => HttpClient()..connectionTimeout = timeout;

  /// 读一个小文件（版本信息）的全部文字。服务器不返回 200 时抛出 [UpdateException]。
  Future<String> _fetchText(Uri uri) async {
    final client = _newClient();
    try {
      final request = await client.getUrl(uri).timeout(timeout);
      final response = await request.close().timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw UpdateException('服务器返回 ${response.statusCode}');
      }
      return await utf8.decoder.bind(response).join().timeout(timeout);
    } finally {
      client.close(force: true);
    }
  }

  /// 下载安装包到应用私有的缓存目录，下完立刻交给系统安装器。
  Future<void> _download() async {
    final info = _update;
    if (info == null) return;
    _cancelled = false;
    _progress = 0;
    _setStage(UpdateStage.downloading);

    final client = _newClient();
    _client = client; // 留着给 cancelDownload() 用：把它强制关掉，正在进行的下载就会中断
    File? target;
    try {
      target = File('${await _api.updateDirectory()}/applocker-update.apk');
      final request = await client.getUrl(info.apkUri).timeout(timeout);
      final response = await request.close().timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw UpdateException('服务器返回 ${response.statusCode}');
      }
      final total = response.contentLength;
      final sink = target.openWrite();
      var received = 0;
      var lastPercent = -1;
      try {
        await for (final chunk in response) {
          sink.add(chunk);
          received += chunk.length;
          // 每变一个百分点才通知界面一次，避免每收到一块数据都重绘。
          final percent = total > 0 ? received * 100 ~/ total : -1;
          if (percent != lastPercent) {
            lastPercent = percent;
            _progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
            notifyListeners();
          }
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (_cancelled) return;
      final opened = await _api.installApk(target.path);
      if (opened) {
        _setStage(UpdateStage.installing);
      } else {
        _message = '无法打开系统安装器';
        _setStage(UpdateStage.downloadFailed);
      }
    } on UpdateException catch (error) {
      if (!_cancelled) {
        _message = error.message;
        _setStage(UpdateStage.downloadFailed);
      }
    } on PlatformException catch (error) {
      if (!_cancelled) {
        _message = error.message ?? '无法交给系统安装器';
        _setStage(UpdateStage.downloadFailed);
      }
    } on IOException {
      if (!_cancelled) {
        _message = '下载中断，请检查网络连接';
        _setStage(UpdateStage.downloadFailed);
      }
    } on TimeoutException {
      if (!_cancelled) {
        _message = '连接超时';
        _setStage(UpdateStage.downloadFailed);
      }
    } finally {
      _client = null;
      client.close(force: true);
      if (_cancelled) _deleteQuietly(target);
    }
  }

  void _deleteQuietly(File? file) {
    try {
      if (file != null && file.existsSync()) file.deleteSync();
    } on FileSystemException {
      // 删不掉半截文件也无所谓：下次下载会直接覆盖它。
    }
  }
}
