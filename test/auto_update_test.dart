import 'dart:io';

import 'package:app_locker/src/app.dart';
import 'package:app_locker/src/data/platform/locker_api.dart';
import 'package:app_locker/src/features/home/home_screen.dart';
import 'package:app_locker/src/state/apps_controller.dart';
import 'package:app_locker/src/state/feedback_controller.dart';
import 'package:app_locker/src/state/lock_controller.dart';
import 'package:app_locker/src/state/permission_controller.dart';
import 'package:app_locker/src/state/terms_controller.dart';
import 'package:app_locker/src/state/update_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 打开应用后的自动检查更新：后台读版本信息，前台弹提示框，
/// 用户点“下载更新”后自动下载，下载完直接交给系统安装器。
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;

  late HttpServer server;
  late Directory cache;
  late UpdateController update;
  late String manifestBody;
  late List<int> apkBytes;
  late List<MethodCall> calls;
  var latestRequests = 0;
  var termsAccepted = false;
  var now = DateTime(2026, 12, 24, 10);

  setUp(() async {
    // flutter_test 默认把 HTTP 请求拦下来返回 400；这里要真的连本机服务器。
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({});
    manifestBody = '{"version":"1.0.1","notes":"测试更新"}';
    apkBytes = List<int>.generate(20000, (i) => i % 251);
    calls = [];
    latestRequests = 0;
    termsAccepted = false;
    now = DateTime(2026, 12, 24, 10);
    cache = await Directory.systemTemp.createTemp('applocker_auto_update_test_');

    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/terms'),
      (call) async {
        if (call.method == 'accept') termsAccepted = true;
        return {'accepted': termsAccepted, 'version': 4};
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/permissions'),
      (call) async {
        switch (call.method) {
          case 'getStatus':
            return {
              'accessibility': true,
              'guardRunning': true,
              'batteryExempt': true,
              'notificationsEnabled': true,
              'deviceAdmin': false,
              'deviceOwner': false,
              'activityStatsEnabled': true,
            };
          case 'setActivityStats':
            return call.arguments == true;
          default:
            return null;
        }
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/locks'),
      (call) async => call.method == 'getLocks' ? <Object>[] : null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/apps'),
      (call) async => call.method == 'listApps' ? <Object>[] : null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/events'),
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/updates'),
      (call) async {
        calls.add(call);
        switch (call.method) {
          case 'version':
            return '1.0.0';
          case 'canInstall':
            return true;
          case 'updateDirectory':
            return cache.path;
          case 'install':
            return true;
          default:
            return null;
        }
      },
    );

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final response = request.response;
      if (request.uri.path == '/download/latest.json') {
        latestRequests++;
        response.write(manifestBody);
      } else if (request.uri.path == '/download/applocker-v1.0.1.apk') {
        response.contentLength = apkBytes.length;
        response.add(apkBytes);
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

  Widget buildApp() {
    final api = LockerApi();
    update = UpdateController(
      api,
      manifestUrl: 'http://127.0.0.1:${server.port}/download/latest.json',
      now: () => now,
    );
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => TermsController(api)..refresh(),
        ),
        ChangeNotifierProvider(
          create: (_) => PermissionController(api)..refresh(),
        ),
        ChangeNotifierProvider(
          create: (_) => LockController(api)..reload(),
        ),
        ChangeNotifierProvider(
          create: (_) => AppsController(api)..reload(),
        ),
        ChangeNotifierProvider(
          create: (_) => FeedbackController(api),
        ),
        ChangeNotifierProvider.value(value: update..load()),
      ],
      child: const AppLockerApp(),
    );
  }

  /// 等首次状态查询返回（期间界面是加载圈）。
  Future<void> settleLoaded(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// 让真实网络请求跑起来，直到 [condition] 成立，再回到测试时钟重绘界面。
  /// 每次先给真实事件循环一点时间，再 pump 一下推进测试时钟里的回调。
  Future<void> waitFor(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 100 && !condition(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    // 条件成立可能只是服务器收到请求；再给一点时间让响应回到界面。
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
  }

  /// 模拟按 Home 切到后台，再回到 App。生命周期状态必须按系统顺序逐级变化。
  Future<void> backgroundAndResume(WidgetTester tester) async {
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }
    for (final state in const [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }
  }

  testWidgets('打开应用后自动检查，发现新版本弹提示框；确认后自动下载并拉起系统安装器',
      (tester) async {
    termsAccepted = true;
    await tester.pumpWidget(buildApp());
    await settleLoaded(tester);
    expect(find.byType(HomeScreen), findsOneWidget);

    await waitFor(tester, () => update.stage == UpdateStage.available);

    expect(latestRequests, 1);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('发现新版本 v1.0.1'), findsOneWidget);
    expect(find.text('测试更新'), findsOneWidget);
    expect(find.text('下载更新'), findsOneWidget);
    expect(update.autoPromptPending, isFalse, reason: '弹框已经接过这次提示');
    expect(calls.where((call) => call.method == 'install'), isEmpty,
        reason: '用户还没点，不能自己下载或安装');

    await tester.tap(find.text('下载更新'));
    await tester.pumpAndSettle();
    await waitFor(tester, () => update.stage == UpdateStage.installing);

    final install = calls.singleWhere((call) => call.method == 'install');
    expect(install.arguments, {'path': '${cache.path}/applocker-update.apk'});
    expect(File('${cache.path}/applocker-update.apk').readAsBytesSync(), apkBytes,
        reason: '下载完成后直接交给系统安装器，不需要用户再点一次');
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('提示框点“以后再说”：不下载，6 小时内回前台不再弹，过期后再弹',
      (tester) async {
    termsAccepted = true;
    await tester.pumpWidget(buildApp());
    await settleLoaded(tester);
    await waitFor(tester, () => update.stage == UpdateStage.available);
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tap(find.text('以后再说'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(update.stage, UpdateStage.available);
    expect(update.autoPromptPending, isFalse);
    expect(calls.where((call) => call.method == 'install'), isEmpty);
    expect(latestRequests, 1);

    // 5 小时后回到前台：会静默检查，但还在 6 小时静默期内，不弹框也不下载。
    now = now.add(const Duration(hours: 5));
    await backgroundAndResume(tester);
    await waitFor(tester, () => latestRequests == 2);
    expect(find.byType(AlertDialog), findsNothing);
    expect(calls.where((call) => call.method == 'install'), isEmpty);

    // 再过 2 小时（超过 6 小时）：回到前台检查后重新弹出提示框。
    now = now.add(const Duration(hours: 2));
    await backgroundAndResume(tester);
    await waitFor(tester, () => latestRequests == 3);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('发现新版本 v1.0.1'), findsOneWidget);
  });

  testWidgets('未确认条款时不自动检查更新', (tester) async {
    await tester.pumpWidget(buildApp());
    await settleLoaded(tester);

    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 150));
    });
    await tester.pumpAndSettle();

    expect(latestRequests, 0);
    expect(update.stage, UpdateStage.idle);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('界面空闲时自动检查发现新版本也会主动安排一帧并弹出提示框', (tester) async {
    termsAccepted = true;
    await tester.pumpWidget(buildApp());
    await settleLoaded(tester);

    // 用真实时间等网络响应，并在每轮只 flush 微任务；界面空闲时 pump 不会自己画帧。
    for (var i = 0; i < 100 && update.stage != UpdateStage.available; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(update.stage, UpdateStage.available);
    // 界面空闲时没有别的重建会触发新帧：发现更新后，要么已经弹出提示框，
    // 要么已经主动安排了一帧；否则提示框要等用户下一次触摸才会出现。
    expect(
      find.byType(AlertDialog).evaluate().isNotEmpty ||
          tester.binding.hasScheduledFrame,
      isTrue,
      reason: '界面空闲时发现更新必须自己触发一帧，不能等用户操作',
    );

    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('发现新版本 v1.0.1'), findsOneWidget);
  });
}
