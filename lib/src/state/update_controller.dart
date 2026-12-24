import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
/// 打开应用并确认条款后，以及每次从后台回到前台时，静默检查版本；发现新版本时由界面弹出提示框。
/// 只有用户主动检查，或点了提示框里的“下载更新”，才会下载安装包。
/// 装不装最终由系统安装器的界面让用户确认，应用自己装不了。
class UpdateController extends ChangeNotifier {
  UpdateController(
    this._api, {
    String manifestUrl = latestVersionUrl,
    this.timeout = const Duration(seconds: 20),
    DateTime Function()? now,
  })  : manifestUrl = Uri.parse(manifestUrl),
        _now = now ?? DateTime.now;

  final LockerApi _api;

  /// 版本信息文件（latest.json）的地址。测试时指向本地服务器。
  final Uri manifestUrl;

  /// 连接、等待服务器回应的最长时间。下载开始之后不设总时长（文件大、网速不确定）。
  final Duration timeout;

  /// 当前时间；测试里可以换成假时钟，检查“6 小时静默”是否到期。
  final DateTime Function() _now;

  static const _snoozeKey = 'applocker-update-snooze';
  static const _snoozeDuration = Duration(hours: 6);

  String _currentVersion = '';
  UpdateStage _stage = UpdateStage.idle;
  UpdateInfo? _update;
  double _progress = 0;
  String _message = '';
  HttpClient? _client;
  bool _cancelled = false;

  /// 本轮下载的代号，每开始一轮下载加一。取消只是掐断连接，旧的下载协程
  /// 还要等异常抛出来才能收尾；收尾时代号对不上，就说明自己是被新一轮
  /// 顶掉的老实例，不许再改任何状态（阶段、消息），也不能动新一轮正在写的文件。
  int _downloadGeneration = 0;
  Future<void>? _loading;
  bool _versionLoaded = false;
  bool _checking = false;
  bool _autoCheckStarted = false;
  bool _autoPromptPending = false;
  bool _updateSheetVisible = false;
  bool _snoozeLoaded = false;
  String? _snoozeVersion;
  DateTime? _snoozeUntil;

  /// 系统里实际安装的版本号，如 "1.0.0"。
  String get currentVersion => _currentVersion;

  UpdateStage get stage => _stage;

  /// 服务器上的新版本信息；[UpdateStage.available] 及之后的阶段才有值。
  UpdateInfo? get update => _update;

  /// 下载进度，0 到 1。
  double get progress => _progress;

  /// 失败原因，[UpdateStage.failed] 和 [UpdateStage.downloadFailed] 时有值。
  String get message => _message;

  /// 自动检查发现了新版本，界面还需要弹出一次提示框；用户“以后再说”或开始更新后清掉。
  bool get autoPromptPending => _autoPromptPending;

  /// 清掉自动提示标记（界面已经弹出提示框，或用户改用手动检查）。
  void clearAutoPrompt() {
    _autoPromptPending = false;
  }

  /// 读系统里实际安装的版本号。
  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      _currentVersion = await _api.currentVersion();
    } on PlatformException {
      // 读不到就留空：关于页不显示版本号，检查更新时会报“版本号格式不对”。
    }
    _versionLoaded = true;
    notifyListeners();
  }

  /// 打开应用后的后台检查：只在确认条款后调用一次，失败不打扰用户。
  ///
  /// 发现新版本时置起 [autoPromptPending] 并进入 [UpdateStage.available]，
  /// 由界面在用户处于前台时弹出提示框。
  Future<void> autoCheck() async {
    if (_autoCheckStarted) return;
    _autoCheckStarted = true;
    await _checkInBackground();
  }

  /// 从后台回到前台时再静默检查一次；正在下载、等授权或更新面板开着时不打扰。
  Future<void> recheckOnResume() async {
    if (_updateSheetVisible) return;
    // 系统安装器被用户取消后回到应用：阶段还停在“安装中”，界面上没有任何
    // 入口能再走更新流程。放回“发现新版本”，下次点“更新”重新下载安装。
    if (_stage == UpdateStage.installing) {
      _setStage(UpdateStage.available);
      return;
    }
    if (_stage == UpdateStage.downloading ||
        _stage == UpdateStage.needPermission) {
      return;
    }
    await _checkInBackground();
  }

  Future<void> _checkInBackground() async {
    if (_checking) return;
    if (!_versionLoaded) await load();
    if (_currentVersion.isEmpty) return;
    await _check(quiet: true);
  }

  /// 用户在自动提示框里点“以后再说”：同一版本 6 小时内不再自动弹框。
  Future<void> snoozeAutoPrompt() async {
    final info = _update;
    _autoPromptPending = false;
    if (info == null) return;
    final until = _now().add(_snoozeDuration);
    _snoozeVersion = info.version;
    _snoozeUntil = until;
    _snoozeLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _snoozeKey,
        jsonEncode({
          'version': info.version,
          'until': until.millisecondsSinceEpoch,
        }),
      );
    } catch (_) {
      // 存不进去就只在本次运行里静默，不影响“以后再说”。
    }
  }

  /// 更新面板显示/关闭时告知控制器，前台重检时避开正在进行的更新流程。
  void setUpdateSheetVisible(bool visible) {
    _updateSheetVisible = visible;
  }

  /// 更新面板被关掉：等授权或下载失败时回到“发现新版本”，之后前台重检还能提示。
  void onUpdateSheetClosed() {
    _updateSheetVisible = false;
    if (_stage == UpdateStage.needPermission ||
        _stage == UpdateStage.downloadFailed) {
      _setStage(UpdateStage.available);
    }
  }

  /// 用户主动点“检查更新”：检查过程和失败原因显示在关于页上。
  Future<void> check() async {
    _autoPromptPending = false;
    if (!_versionLoaded) await load();
    await _check(quiet: false);
  }

  Future<void> _check({required bool quiet}) async {
    if (_checking || _stage == UpdateStage.downloading) return;
    _checking = true;
    if (!quiet) _setStage(UpdateStage.checking);
    try {
      final info = UpdateInfo.parse(
        await _fetchText(manifestUrl),
        manifestUrl: manifestUrl,
      );
      if (isNewerVersion(info.version, _currentVersion)) {
        _update = info;
        if (quiet) {
          await _loadSnooze();
          final snoozed = _snoozeVersion == info.version &&
              _snoozeUntil != null &&
              _snoozeUntil!.isAfter(_now());
          _autoPromptPending = !snoozed && !_updateSheetVisible;
        } else {
          _autoPromptPending = false;
        }
        _setStage(UpdateStage.available);
      } else {
        _update = null;
        _autoPromptPending = false;
        _setStage(UpdateStage.upToDate);
      }
    } on FormatException catch (error) {
      if (!quiet) _fail(error.message);
    } on UpdateException catch (error) {
      if (!quiet) _fail(error.message);
    } on IOException {
      if (!quiet) _fail('网络连接失败');
    } on TimeoutException {
      if (!quiet) _fail('网络连接失败');
    } catch (_) {
      if (!quiet) _fail('未知错误');
    } finally {
      _checking = false;
    }
  }

  /// 用户确认要更新：能安装就直接下载，否则先去系统设置里允许“安装未知应用”。
  ///
  /// 没有安装权限时会直接打开系统设置页；用户允许后回到前台，[onResume] 会自动继续下载。
  Future<void> startUpdate() async {
    if (_stage != UpdateStage.available) return;
    _autoPromptPending = false;
    if (await _api.canInstallPackages()) {
      await _download();
    } else {
      _setStage(UpdateStage.needPermission);
      try {
        await _api.openInstallPermissionSettings();
      } on PlatformException {
        // 打不开设置页就留在“需要你的允许”面板，用户仍可以再点“去允许”。
      }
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

  /// 读一次保存的静默记录（只有自动检查发现新版本时才需要）。
  Future<void> _loadSnooze() async {
    if (_snoozeLoaded) return;
    _snoozeLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_snoozeKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final version = decoded['version']?.toString() ?? '';
      final until = decoded['until'];
      if (version.isEmpty || until is! num) return;
      _snoozeVersion = version;
      _snoozeUntil = DateTime.fromMillisecondsSinceEpoch(until.toInt());
    } catch (_) {
      // 读不到就当没有静默记录。
    }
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

  /// 下载安装包到应用私有的缓存目录，校验无误后立刻交给系统安装器。
  Future<void> _download() async {
    final info = _update;
    if (info == null) return;
    final generation = ++_downloadGeneration;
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
      // 被取消，或者这轮下载已被新一轮顶掉：什么都不做，收尾交给 finally。
      if (_cancelled || generation != _downloadGeneration) return;
      // 清单里带了校验值就先对哈希再交给系统安装器：挡住下载不完整、
      // 或被网络中间环节换掉的安装包。旧版清单没有这个字段，跳过校验。
      final expected = info.sha256;
      if (expected != null && await _fileSha256(target) != expected) {
        _deleteQuietly(target);
        _message = '安装包校验失败，请重新下载';
        _setStage(UpdateStage.downloadFailed);
        return;
      }
      final opened = await _api.installApk(target.path);
      if (opened) {
        _setStage(UpdateStage.installing);
      } else {
        _message = '无法打开系统安装器';
        _setStage(UpdateStage.downloadFailed);
      }
    } on UpdateException catch (error) {
      if (!_cancelled && generation == _downloadGeneration) {
        _message = error.message;
        _setStage(UpdateStage.downloadFailed);
      }
    } on PlatformException catch (error) {
      if (!_cancelled && generation == _downloadGeneration) {
        _message = error.message ?? '无法交给系统安装器';
        _setStage(UpdateStage.downloadFailed);
      }
    } on IOException {
      if (!_cancelled && generation == _downloadGeneration) {
        _message = '下载中断，请检查网络连接';
        _setStage(UpdateStage.downloadFailed);
      }
    } on TimeoutException {
      if (!_cancelled && generation == _downloadGeneration) {
        _message = '连接超时';
        _setStage(UpdateStage.downloadFailed);
      }
    } catch (_) {
      // 没预料到的错误（比如原生侧读不到缓存目录）也要给个交代，
      // 不然阶段会永远停在“下载中”，界面哪哪都点不动。
      if (!_cancelled && generation == _downloadGeneration) {
        _message = '下载出错，请重试';
        _setStage(UpdateStage.downloadFailed);
      }
    } finally {
      // 取消句柄只在还是自己这轮的时才清：新一轮下载已经换了句柄，不能弄丢。
      if (_client == client) _client = null;
      client.close(force: true);
      if (_cancelled && generation == _downloadGeneration) _deleteQuietly(target);
    }
  }

  /// 算安装包的 SHA-256（小写十六进制）。流式读取，几十 MB 的包不会整个读进内存。
  Future<String> _fileSha256(File file) async {
    final digestSink = _DigestSink();
    final converter = crypto.sha256.startChunkedConversion(digestSink);
    await for (final chunk in file.openRead()) {
      converter.add(chunk);
    }
    converter.close();
    return digestSink.digest!.toString();
  }

  void _deleteQuietly(File? file) {
    try {
      if (file != null && file.existsSync()) file.deleteSync();
    } on FileSystemException {
      // 删不掉半截文件也无所谓：下次下载会直接覆盖它。
    }
  }
}

/// 收下流式哈希算完的结果：crypto 的 startChunkedConversion 需要一个 Sink。
class _DigestSink implements Sink<crypto.Digest> {
  crypto.Digest? digest;

  @override
  void add(crypto.Digest data) => digest = data;

  @override
  void close() {}
}
