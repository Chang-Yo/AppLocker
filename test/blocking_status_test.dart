import 'package:app_locker/src/app.dart';
import 'package:app_locker/src/data/platform/locker_api.dart';
import 'package:app_locker/src/features/hardening/hardening_screen.dart';
import 'package:app_locker/src/features/home/home_screen.dart';
import 'package:app_locker/src/features/permission/permission_gate_screen.dart';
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

/// 无障碍的“开关状态”和“服务是否真的连上”必须分开判断：
/// 开关还挂着但服务已经断开时，界面要明确提示拦截失效，不能还显示一切正常。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  var accessibilityConfigured = true;
  var accessibilityConnected = true;
  var deviceOwner = false;
  var guardRunning = true;
  String? guardStartError;
  var startGuardCalls = 0;

  setUp(() {
    accessibilityConfigured = true;
    accessibilityConnected = true;
    deviceOwner = false;
    guardRunning = true;
    guardStartError = null;
    startGuardCalls = 0;

    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/terms'),
      (call) async => {'accepted': true, 'version': 4},
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/permissions'),
      (call) async {
        if (call.method == 'startGuard') {
          startGuardCalls++;
          guardRunning = true;
          guardStartError = null;
          return true;
        }
        return {
          'accessibility': accessibilityConfigured && accessibilityConnected,
          'accessibilityConfigured': accessibilityConfigured,
          'accessibilityConnected': accessibilityConnected,
          'guardRunning': guardRunning,
          'guardStartError': ?guardStartError,
          'batteryExempt': true,
          'notificationsEnabled': true,
          'deviceAdmin': deviceOwner,
          'deviceOwner': deviceOwner,
          'activityStatsEnabled': true,
        };
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/locks'),
      (call) async => <Object>[],
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/apps'),
      (call) async => <Object>[],
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/events'),
      (call) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/updates'),
      (call) async {
        if (call.method == 'version') return '1.0.0';
        return null;
      },
    );
  });

  /// 等首次状态查询返回（期间界面是加载圈）。
  Future<void> settleLoaded(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Widget buildRootApp() {
    final api = LockerApi();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => TermsController(api)..refresh()),
        ChangeNotifierProvider(
          create: (_) => PermissionController(api)..refresh(),
        ),
        ChangeNotifierProvider(create: (_) => LockController(api)..reload()),
        ChangeNotifierProvider(create: (_) => AppsController(api)..reload()),
        ChangeNotifierProvider(create: (_) => FeedbackController(api)),
        ChangeNotifierProvider(create: (_) => UpdateController(api)..load()),
      ],
      child: const AppLockerApp(),
    );
  }

  Future<void> pumpHardening(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = LockerApi();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(
            create: (_) => PermissionController(api)..refresh(),
          ),
          ChangeNotifierProvider(create: (_) => LockController(api)..reload()),
        ],
        child: const MaterialApp(home: HardeningScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('开关开着但服务没连上：停在权限引导页，不显示已开启', (tester) async {
    accessibilityConfigured = true;
    accessibilityConnected = false;
    await tester.pumpWidget(buildRootApp());
    await settleLoaded(tester);

    expect(find.byType(PermissionGateScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.text('无障碍服务已开启，但没有连上'), findsOneWidget);
    expect(find.text('已开启但未连接'), findsOneWidget);
    expect(find.text('前往系统设置重新开启'), findsOneWidget);
  });

  testWidgets('深度模式开启时，无障碍断开也不拦在主界面外，并提示深度模式仍生效', (tester) async {
    accessibilityConfigured = true;
    accessibilityConnected = false;
    deviceOwner = true;
    await tester.pumpWidget(buildRootApp());
    await settleLoaded(tester);

    expect(find.byType(PermissionGateScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.text('无障碍服务未连接，深度模式仍在生效'), findsOneWidget);
  });

  testWidgets('守护服务启动失败时，主界面显示失败并可以重试', (tester) async {
    guardRunning = false;
    guardStartError = 'foreground_failed';
    await tester.pumpWidget(buildRootApp());
    await settleLoaded(tester);

    expect(find.text('守护服务启动失败'), findsOneWidget);
    await tester.tap(find.text('重试'));
    await settleLoaded(tester);
    expect(startGuardCalls, 1);
    expect(find.text('守护服务启动失败'), findsNothing);
  });

  testWidgets('加固页显示无障碍未连接，守护启动失败时给出具体原因', (tester) async {
    accessibilityConfigured = true;
    accessibilityConnected = false;
    guardRunning = false;
    guardStartError = 'background_restricted';
    await pumpHardening(tester);

    expect(find.text('无障碍服务'), findsOneWidget);
    expect(find.text('未连接'), findsOneWidget);
    expect(find.text('未运行'), findsOneWidget);

    await tester.tap(find.text('守护服务'));
    await tester.pumpAndSettle();
    expect(find.textContaining('上一次启动被系统拒绝'), findsOneWidget);
    expect(find.text('启动守护服务'), findsOneWidget);
  });
}
