import 'dart:io';

import 'package:app_locker/src/data/platform/locker_api.dart';
import 'package:app_locker/src/data/update_info.dart';
import 'package:app_locker/src/state/update_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 版本信息的解析与比较，以及“检查 → 授权 → 下载 → 交给安装器”的完整流程。
/// 服务器用本机的 HttpServer 代替，原生通道用假实现代替。
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const channel = MethodChannel('app_locker/updates');

  group('版本号', () {
    test('逐段按数字比较，缺的段当 0', () {
      expect(isNewerVersion('1.0.1', '1.0.0'), isTrue);
      expect(isNewerVersion('1.10.0', '1.9.9'), isTrue);
      expect(isNewerVersion('2.0', '1.9.9'), isTrue);
      expect(isNewerVersion('1.0.1', '1.0.1'), isFalse);
      expect(isNewerVersion('1.0.0', '1.0.1'), isFalse);
      expect(isNewerVersion('1.0', '1.0.0'), isFalse, reason: '缺的段当 0，两者相等');
    });

    test('接受开头的 v，拒绝其它写法', () {
      expect(normalizeVersion(' v1.2.3 '), '1.2.3');
      expect(() => normalizeVersion(''), throwsFormatException);
      expect(() => normalizeVersion('1.0.0-beta'), throwsFormatException);
      expect(() => normalizeVersion('abc'), throwsFormatException);
    });
  });

  group('latest.json', () {
    final manifest = Uri.parse('https://example.com/download/latest.json');

    test('读出版本号，安装包地址按命名规则推出', () {
      final info = UpdateInfo.parse(
        '{"version":"1.0.1","notes":" 修复了问题 "}',
        manifestUrl: manifest,
      );
      expect(info.version, '1.0.1');
      expect(info.notes, '修复了问题');
      expect(
        info.apkUri.toString(),
        'https://example.com/download/applocker-v1.0.1.apk',
      );
    });

    test('notes 可以不写', () {
      final info = UpdateInfo.parse('{"version":"2.0"}', manifestUrl: manifest);
      expect(info.notes, isEmpty);
      expect(info.apkUri.toString(),
          'https://example.com/download/applocker-v2.0.apk');
    });

    test('忽略 Worker 清单里的其他字段，安装包地址仍按约定拼接', () {
      final info = UpdateInfo.parse(
        '{"version":"1.0.1","notes":"修复","file":"applocker-v1.0.1.apk",'
        '"size":123456,"sha256":"abc","updatedAt":"2026-12-24T00:00:00Z"}',
        manifestUrl: manifest,
      );
      expect(info.version, '1.0.1');
      expect(info.notes, '修复');
      expect(
        info.apkUri.toString(),
        'https://example.com/download/applocker-v1.0.1.apk',
      );
    });

    test('内容不对时给出能看懂的原因', () {
      expect(() => UpdateInfo.parse('not json', manifestUrl: manifest),
          throwsFormatException);
      expect(
          () => UpdateInfo.parse('[]', manifestUrl: manifest),
          throwsFormatException,
          reason: '最外层必须是一个对象');
      expect(() => UpdateInfo.parse('{"notes":"x"}', manifestUrl: manifest),
          throwsFormatException,
          reason: '没有 version 就不知道该下载哪个安装包');
    });
  });

  group('UpdateController', () {
    late HttpServer server;
    late Directory cache;
    late List<MethodCall> calls;
    late String manifestBody;
    late bool canInstall;
    late bool slowApk;
    final apkBytes = List<int>.generate(300000, (i) => i % 251);

    setUp(() async {
      // flutter_test 默认把所有 HTTP 请求拦下来返回 400；这里要真的连本机服务器。
      HttpOverrides.global = null;
      SharedPreferences.setMockInitialValues({});
      manifestBody = '{"version":"1.0.1","notes":"测试更新"}';
      canInstall = true;
      slowApk = false;
      calls = [];
      cache = await Directory.systemTemp.createTemp('applocker_update_test_');
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        switch (call.method) {
          case 'version':
            return '1.0.0';
          case 'canInstall':
            return canInstall;
          case 'updateDirectory':
            return cache.path;
          case 'install':
            return true;
          default:
            return null;
        }
      });
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final response = request.response;
        if (request.uri.path == '/download/latest.json') {
          response.write(manifestBody);
        } else if (request.uri.path == '/download/applocker-v1.0.1.apk') {
          response.contentLength = apkBytes.length;
          // 慢速模式：分成小块、每块之间停一下，用来测“下载到一半取消”。
          final chunkSize = slowApk ? 15000 : apkBytes.length;
          for (var offset = 0; offset < apkBytes.length; offset += chunkSize) {
            response.add(apkBytes.sublist(offset, offset + chunkSize));
            await response.flush();
            if (slowApk) {
              await Future<void>.delayed(const Duration(milliseconds: 30));
            }
          }
        } else {
          response.statusCode = HttpStatus.notFound;
        }
        await response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      await cache.delete(recursive: true);
    });

    Future<UpdateController> newController() async {
      final controller = UpdateController(
        LockerApi(),
        manifestUrl: 'http://127.0.0.1:${server.port}/download/latest.json',
      );
      await controller.load();
      return controller;
    }

    /// 轮询等到 [condition] 成立（最多 5 秒）。
    Future<void> waitUntil(bool Function() condition) async {
      for (var i = 0; i < 100 && !condition(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }

    String downloadedPath() => '${cache.path}/applocker-update.apk';

    test('服务器版本更新：进入 available，安装包地址指向同名规则文件', () async {
      final controller = await newController();
      await controller.check();

      expect(controller.stage, UpdateStage.available);
      expect(controller.update?.version, '1.0.1');
      expect(controller.update?.notes, '测试更新');
      expect(
        controller.update?.apkUri.toString(),
        'http://127.0.0.1:${server.port}/download/applocker-v1.0.1.apk',
      );
    });

    test('后台检查发现新版本：置起自动提示标记，自己不下载', () async {
      final controller = UpdateController(
        LockerApi(),
        manifestUrl: 'http://127.0.0.1:${server.port}/download/latest.json',
      );
      await controller.autoCheck();

      expect(controller.currentVersion, '1.0.0');
      expect(controller.stage, UpdateStage.available);
      expect(controller.autoPromptPending, isTrue);
      expect(calls.where((call) => call.method == 'install'), isEmpty);
      expect(controller.progress, 0, reason: '用户还没确认，不能开始下载');
    });

    test('后台检查已是最新：显示 upToDate，不弹提示', () async {
      manifestBody = '{"version":"1.0.0"}';
      final controller = await newController();
      await controller.autoCheck();

      expect(controller.stage, UpdateStage.upToDate);
      expect(controller.autoPromptPending, isFalse);
    });

    test('后台检查失败保持安静，而且一次打开只检查一次', () async {
      manifestBody = 'hello';
      final controller = await newController();
      await controller.autoCheck();

      expect(controller.stage, UpdateStage.idle);
      expect(controller.message, isEmpty);
      expect(controller.autoPromptPending, isFalse);

      // 同一进程里再调用不会重新检查（下次打开应用才会再试）。
      manifestBody = '{"version":"1.0.1"}';
      await controller.autoCheck();
      expect(controller.stage, UpdateStage.idle);
    });

    test('以后再说：同一版本 6 小时内不弹提示，过期后回到前台重新提示', () async {
      var now = DateTime(2026, 12, 24, 10);
      final controller = UpdateController(
        LockerApi(),
        manifestUrl: 'http://127.0.0.1:${server.port}/download/latest.json',
        now: () => now,
      );
      await controller.autoCheck();
      expect(controller.autoPromptPending, isTrue);

      await controller.snoozeAutoPrompt();
      expect(controller.autoPromptPending, isFalse);

      now = now.add(const Duration(hours: 5));
      await controller.recheckOnResume();
      expect(controller.stage, UpdateStage.available);
      expect(controller.autoPromptPending, isFalse);

      now = now.add(const Duration(hours: 1, minutes: 1));
      await controller.recheckOnResume();
      expect(controller.stage, UpdateStage.available);
      expect(controller.autoPromptPending, isTrue);
    });

    test('静默记录保存到本机，重启应用后 6 小时内仍然不弹', () async {
      final now = DateTime(2026, 12, 24, 10);
      final first = UpdateController(
        LockerApi(),
        manifestUrl: 'http://127.0.0.1:${server.port}/download/latest.json',
        now: () => now,
      );
      await first.autoCheck();
      await first.snoozeAutoPrompt();

      final restarted = UpdateController(
        LockerApi(),
        manifestUrl: 'http://127.0.0.1:${server.port}/download/latest.json',
        now: () => now,
      );
      await restarted.autoCheck();
      expect(restarted.stage, UpdateStage.available);
      expect(restarted.autoPromptPending, isFalse);
    });

    test('静默只针对点过“以后再说”的版本，服务器出了更新版本照样提示', () async {
      var now = DateTime(2026, 12, 24, 10);
      final controller = UpdateController(
        LockerApi(),
        manifestUrl: 'http://127.0.0.1:${server.port}/download/latest.json',
        now: () => now,
      );
      await controller.autoCheck();
      await controller.snoozeAutoPrompt();

      manifestBody = '{"version":"1.0.2","notes":"更新的版本"}';
      await controller.recheckOnResume();

      expect(controller.stage, UpdateStage.available);
      expect(controller.update?.version, '1.0.2');
      expect(controller.autoPromptPending, isTrue);
    });

    test('回到前台时会重新检查有没有新版本', () async {
      manifestBody = '{"version":"1.0.0"}';
      final controller = await newController();
      await controller.autoCheck();
      expect(controller.stage, UpdateStage.upToDate);

      manifestBody = '{"version":"1.0.1"}';
      await controller.recheckOnResume();
      expect(controller.stage, UpdateStage.available);
      expect(controller.autoPromptPending, isTrue);
    });

    test('服务器版本不比本机新：upToDate', () async {
      manifestBody = '{"version":"1.0.0"}';
      final controller = await newController();
      await controller.check();

      expect(controller.stage, UpdateStage.upToDate);
      expect(controller.update, isNull);
    });

    test('服务器没有版本信息文件（404）：failed 并带上状态码', () async {
      final controller = UpdateController(
        LockerApi(),
        manifestUrl: 'http://127.0.0.1:${server.port}/missing/latest.json',
      );
      await controller.load();
      await controller.check();

      expect(controller.stage, UpdateStage.failed);
      expect(controller.message, '服务器返回 404');
    });

    test('版本信息文件格式不对：failed', () async {
      manifestBody = 'hello';
      final controller = await newController();
      await controller.check();

      expect(controller.stage, UpdateStage.failed);
      expect(controller.message, '版本信息不是合法的 JSON');
    });

    test('连不上服务器：failed', () async {
      // 先占一个端口再放掉，得到一个确定没人监听的端口（写死端口号的话，
      // 这台机器上可能有别的程序占着，测试会一直等到超时）。
      final probe = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final deadPort = probe.port;
      await probe.close(force: true);
      final controller = UpdateController(
        LockerApi(),
        manifestUrl: 'http://127.0.0.1:$deadPort/download/latest.json',
        timeout: const Duration(milliseconds: 500),
      );
      await controller.load();
      await controller.check();

      expect(controller.stage, UpdateStage.failed);
      expect(controller.message, '网络连接失败');
    });

    test('没有“安装未知应用”权限时先停下；允许后回到前台自动继续，下完交给安装器',
        () async {
      canInstall = false;
      final controller = await newController();
      await controller.check();

      await controller.startUpdate();
      expect(controller.stage, UpdateStage.needPermission);
      expect(calls.where((call) => call.method == 'install'), isEmpty,
          reason: '没权限时不应该下载、更不应该去安装');
      expect(
        calls.where((call) => call.method == 'openInstallPermissionSettings'),
        hasLength(1),
        reason: '没有安装权限时直接打开系统设置页，允许后回来自动继续',
      );

      // 用户去系统设置里打开了开关，然后回到应用。
      canInstall = true;
      await controller.onResume();

      expect(controller.stage, UpdateStage.installing);
      expect(controller.progress, 1);
      expect(File(downloadedPath()).readAsBytesSync(), apkBytes,
          reason: '下载下来的文件要和服务器上的逐字节一致');
      final install = calls.singleWhere((call) => call.method == 'install');
      expect(install.arguments, {'path': downloadedPath()});
    });

    test('点击更新后自动下载，下载完成后立刻交给系统安装器', () async {
      final controller = await newController();
      await controller.check();
      expect(controller.stage, UpdateStage.available);

      await controller.startUpdate();

      expect(controller.stage, UpdateStage.installing);
      expect(controller.progress, 1);
      expect(File(downloadedPath()).readAsBytesSync(), apkBytes);
      final install = calls.singleWhere((call) => call.method == 'install');
      expect(install.arguments, {'path': downloadedPath()});
    });

    test('开始更新会清掉自动提示标记', () async {
      final controller = await newController();
      await controller.autoCheck();
      expect(controller.autoPromptPending, isTrue);

      await controller.startUpdate();
      expect(controller.autoPromptPending, isFalse);
    });

    test('下载到一半取消：回到 available，半截文件被删掉', () async {
      slowApk = true;
      final controller = await newController();
      await controller.check();

      final pending = controller.startUpdate();
      await waitUntil(
        () => controller.stage == UpdateStage.downloading && controller.progress > 0,
      );
      controller.cancelDownload();
      await pending;

      expect(controller.stage, UpdateStage.available);
      expect(File(downloadedPath()).existsSync(), isFalse);
      expect(calls.where((call) => call.method == 'install'), isEmpty);
    });
  });
}
