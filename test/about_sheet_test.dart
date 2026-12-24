import 'dart:io';

import 'package:app_locker/src/data/platform/locker_api.dart';
import 'package:app_locker/src/features/about/about_sheet.dart';
import 'package:app_locker/src/features/about/update_sheet.dart';
import 'package:app_locker/src/state/feedback_controller.dart';
import 'package:app_locker/src/state/permission_controller.dart';
import 'package:app_locker/src/state/update_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 关于页里的“检查更新”：点一下真的去问服务器，并把结果直接显示在这一行或更新面板上。
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;

  late HttpServer server;
  late UpdateController update;
  late bool canInstall;
  // 本机服务器对任何路径都返回这段内容，当作 latest.json。
  late String manifestBody;

  setUp(() async {
    HttpOverrides.global = null;
    canInstall = false;
    manifestBody = '{}';
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/updates'),
      (call) async {
        switch (call.method) {
          case 'version':
            return '1.0.0';
          case 'canInstall':
            return canInstall;
          default:
            return null;
        }
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/permissions'),
      (call) async {
        if (call.method == 'setActivityStats') return call.arguments == true;
        return {
          'accessibility': true,
          'guardRunning': true,
          'batteryExempt': true,
          'notificationsEnabled': true,
          'deviceAdmin': false,
          'deviceOwner': false,
          'activityStatsEnabled': true,
        };
      },
    );
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.write(manifestBody);
      await request.response.close();
    });
    update = UpdateController(
      LockerApi(),
      manifestUrl: 'http://127.0.0.1:${server.port}/download/latest.json',
    );
    await update.load();
  });

  tearDown(() async => server.close(force: true));

  /// 点一下 [finder]，然后在真实的时间流里等到 [done] 成立，再回到假时钟重绘界面。
  /// 网络请求必须在 runAsync 里面发起：测试默认的“假时钟”不会自己往前走，
  /// 在外面发起的请求永远等不到服务器的回应。
  Future<void> tapAndSettle(
    WidgetTester tester,
    Finder finder,
    bool Function() done,
  ) async {
    await tester.runAsync(() async {
      await tester.tap(finder);
      for (var i = 0; i < 100 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await tester.pumpAndSettle();
  }

  Future<void> openAbout(WidgetTester tester) async {
    // 用手机竖屏的尺寸：测试默认的 800×600 是横着的，底部浮层装不下关于页的内容。
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: update),
          ChangeNotifierProvider(
            create: (_) => PermissionController(LockerApi())..refresh(),
          ),
          ChangeNotifierProvider(
            create: (_) => FeedbackController(LockerApi()),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showAboutSheet(context),
                  child: const Text('打开关于'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开关于'));
    await tester.pumpAndSettle();
  }

  /// 让本机服务器接下来返回指定的版本信息。
  void serveManifest(String body) {
    manifestBody = body;
  }

  testWidgets('反馈入口在“检查更新”上方', (tester) async {
    await openAbout(tester);
    expect(find.text('提交反馈'), findsOneWidget);
    final feedbackY = tester.getTopLeft(find.text('提交反馈')).dy;
    final updateY = tester.getTopLeft(find.text('检查更新')).dy;
    expect(feedbackY, lessThan(updateY));
  });

  testWidgets('关于页底部的小字入口可以打开匿名统计开关', (tester) async {
    await openAbout(tester);
    final link = find.text('匿名使用统计');
    expect(link, findsOneWidget);
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();

    expect(find.text('开启匿名使用统计'), findsOneWidget);
    final toggle = find.byType(SwitchListTile);
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
  });

  testWidgets('点“检查更新”后这一行直接显示“已最新”', (tester) async {
    serveManifest('{"version":"1.0.0"}');
    await openAbout(tester);
    expect(find.text('版本 1.0.0 · Android 15+'), findsOneWidget);

    await tapAndSettle(
      tester,
      find.text('检查更新'),
      () => update.stage != UpdateStage.checking,
    );

    expect(update.stage, UpdateStage.upToDate);
    expect(find.text('已最新'), findsOneWidget);
    expect(find.byType(UpdateSheet), findsNothing);
  });

  testWidgets('有新版本时弹出更新面板；没有安装权限时停在“需要你的允许”', (tester) async {
    serveManifest('{"version":"1.0.1","notes":"修复了一些问题"}');
    await openAbout(tester);

    await tapAndSettle(
      tester,
      find.text('检查更新'),
      () => update.stage != UpdateStage.checking,
    );

    expect(update.stage, UpdateStage.available);
    expect(find.text('发现新版本 v1.0.1'), findsOneWidget);
    expect(find.text('当前 v1.0.0'), findsOneWidget);
    expect(find.text('修复了一些问题'), findsOneWidget);

    await tapAndSettle(
      tester,
      find.text('更新'),
      () => update.stage != UpdateStage.available,
    );

    expect(update.stage, UpdateStage.needPermission);
    expect(find.text('需要你的允许'), findsOneWidget);
    expect(find.text('去允许'), findsOneWidget);
  });

  testWidgets('检查失败时，原因显示在“检查更新”这一行下面', (tester) async {
    serveManifest('hello');
    await openAbout(tester);

    await tapAndSettle(
      tester,
      find.text('检查更新'),
      () => update.stage != UpdateStage.checking,
    );

    expect(update.stage, UpdateStage.failed);
    // 提示条会被关于页浮层挡住，所以原因必须写在浮层里面。
    expect(find.text('暂时无法检查更新（版本信息不是合法的 JSON）'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
  });
}
