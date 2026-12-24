import 'package:app_locker/src/core/format.dart';
import 'package:app_locker/src/data/device_app.dart';
import 'package:app_locker/src/data/lock_rule.dart';
import 'package:app_locker/src/data/platform/locker_api.dart';
import 'package:app_locker/src/features/hardening/hardening_screen.dart';
import 'package:app_locker/src/features/home/widgets/lock_config_sheet.dart';
import 'package:app_locker/src/state/apps_controller.dart';
import 'package:app_locker/src/state/lock_controller.dart';
import 'package:app_locker/src/state/permission_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 锁定一经确认就不能解除、不能修改：
/// - 已锁定应用的面板里不能有任何一个能做到这件事的按钮；
/// - 确认面板要把“不能解除”写在明面上；
/// - 深度模式开着、还有锁定没到期时，不能从加固页退出。
///
/// 原生通道全部用假实现代替。“已有的规则不覆盖”那一条在原生侧（LockRule.withAdded），有 Kotlin 单元测试。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  const app = DeviceApp(
    packageName: 'com.example.app',
    label: '示例应用',
    isSystem: false,
  );

  final now = DateTime.now();
  final end = now.add(const Duration(hours: 1)).millisecondsSinceEpoch;
  // 倒计时：正在生效，一小时后到期。
  final countdown = LockRule(
    packageName: app.packageName,
    mode: LockMode.countdown,
    untilMillis: end,
    createdAtMillis: now.millisecondsSinceEpoch,
    label: app.label,
    activeNow: true,
    currentWindowEndMillis: end,
  );
  // 每日重复：永远不到期。
  const daily = LockRule(
    packageName: 'com.example.app',
    mode: LockMode.daily,
    dailyStartMinutes: 22 * 60,
    dailyEndMinutes: 7 * 60,
  );

  const expiringNotice = '锁定后不能解除、不能修改，只能等到期，或卸载 AppLocker。';
  const dailyNotice = '每日重复的锁定不会到期：设好后不能解除、不能修改，只能卸载 AppLocker。';

  setUp(() {
    // 应用图标取不到时显示占位方块；这里只需要通道有回应。
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/apps'),
      (call) async => null,
    );
  });

  /// 把 [home] 放进一个手机竖屏的应用。原生已有 [locks] 这些规则，深度模式按 [deviceOwner] 开或关。
  Future<void> pumpApp(
    WidgetTester tester, {
    required Widget home,
    List<LockRule> locks = const [],
    bool deviceOwner = false,
    Future<Object?> Function(MethodCall call)? onLockCall,
  }) async {
    // 用手机竖屏的尺寸：测试默认的 800×600 是横着的，底部浮层装不下内容。
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = LockerApi();
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/locks'),
      (call) async => onLockCall != null
          ? onLockCall(call)
          : locks.map((rule) => rule.toRequestMap()).toList(),
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/permissions'),
      (call) async => {
        'accessibility': true,
        'guardRunning': true,
        'batteryExempt': true,
        'notificationsEnabled': true,
        'deviceAdmin': deviceOwner,
        'deviceOwner': deviceOwner,
      },
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppsController(api)),
          ChangeNotifierProvider(create: (_) => LockController(api)..reload()),
          ChangeNotifierProvider(
            create: (_) => PermissionController(api)..refresh(),
          ),
        ],
        child: MaterialApp(home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 一个只有“打开面板”按钮的页面；点和主页上点某个应用是同一个入口。
  Widget launcher({LockRule? existingRule}) => Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showLockConfigSheet(
                context,
                app: app,
                existingRule: existingRule,
              ),
              child: const Text('打开面板'),
            ),
          ),
        ),
      );

  /// 只在锁定面板里面找 [finder]（面板下面的页面不算）。
  Finder inSheet(Finder finder) =>
      find.descendant(of: find.byType(LockConfigSheet), matching: finder);

  testWidgets('已锁定的应用：面板只显示状态，没有任何能解除或修改的按钮', (tester) async {
    await pumpApp(tester, home: launcher(existingRule: countdown));
    await tester.tap(find.text('打开面板'));
    await tester.pumpAndSettle();

    expect(find.text('锁定中'), findsOneWidget);
    expect(find.text(lockRuleSummary(countdown)), findsOneWidget);
    expect(find.text(expiringNotice), findsOneWidget);

    // 配置表单不出现：没有方式选择，也没有“确认锁定”“保存修改”“解除锁定”。
    expect(find.byType(SegmentedButton<LockMode>), findsNothing);
    expect(find.text('确认锁定'), findsNothing);
    expect(find.text('保存修改'), findsNothing);
    expect(find.text('解除锁定'), findsNothing);
    expect(find.byIcon(Icons.lock_open), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    // 整个面板里只有“知道了”一个按钮，点它只是关掉面板。
    expect(inSheet(find.bySubtype<ButtonStyleButton>()), findsOneWidget);
    expect(inSheet(find.widgetWithText(OutlinedButton, '知道了')), findsOneWidget);

    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.byType(LockConfigSheet), findsNothing);
  });

  testWidgets('每日重复的锁定：面板写明它不会到期，只能卸载', (tester) async {
    await pumpApp(tester, home: launcher(existingRule: daily));
    await tester.tap(find.text('打开面板'));
    await tester.pumpAndSettle();

    expect(find.text('已设置 · 未生效'), findsOneWidget);
    expect(find.text(dailyNotice), findsOneWidget);
    expect(inSheet(find.bySubtype<ButtonStyleButton>()), findsOneWidget);
  });

  testWidgets('新锁定：确认面板写明“不能解除”，点了确认才把规则交给原生', (tester) async {
    final calls = <MethodCall>[];
    await pumpApp(
      tester,
      home: launcher(),
      onLockCall: (call) async {
        if (call.method != 'setLock') return <Object>[];
        calls.add(call);
        // 模仿原生：返回保存后的规则，附带按当前时刻算好的状态字段。
        final request = (call.arguments as Map<Object?, Object?>)
            .cast<String, Object?>();
        return {...request, 'activeNow': true};
      },
    );
    await tester.tap(find.text('打开面板'));
    await tester.pumpAndSettle();

    // 还没确认：配置表单在，原生那边什么都没收到。
    expect(find.byType(SegmentedButton<LockMode>), findsOneWidget);
    expect(calls, isEmpty);

    await tester.tap(find.text('确认锁定'));
    await tester.pumpAndSettle();

    expect(find.text('确认锁定「示例应用」？'), findsOneWidget);
    expect(find.text(expiringNotice), findsOneWidget);
    expect(calls, isEmpty, reason: '确认面板出现时不应该已经提交');

    // 配置面板上的“确认锁定”也还在，要点的是确认面板里的这一个（最上面那层）。
    await tester.tap(find.text('确认锁定').last);
    await tester.pumpAndSettle();

    expect(calls.map((call) => call.method), ['setLock']);
    final sent = calls.single.arguments as Map<Object?, Object?>;
    expect(sent['packageName'], 'com.example.app');
    expect(sent['mode'], 'countdown');
  });

  testWidgets('原生拒绝提交时：原因显示在面板里，面板不关', (tester) async {
    const reason = '这个应用已经锁定，到期前不能再改';
    await pumpApp(
      tester,
      home: launcher(),
      onLockCall: (call) async {
        if (call.method == 'setLock') {
          throw PlatformException(code: 'already_locked', message: reason);
        }
        return <Object>[];
      },
    );
    await tester.tap(find.text('打开面板'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认锁定'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认锁定').last);
    await tester.pumpAndSettle();

    // 提示条会被浮层挡住，所以原因必须写在面板里面。
    expect(find.text(reason), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(LockConfigSheet), findsOneWidget);
  });

  testWidgets('加固页的深度模式一行带高危警告图标', (tester) async {
    await pumpApp(tester, home: const HardeningScreen());

    final tile = find.ancestor(
      of: find.text('深度模式'),
      matching: find.byType(ListTile),
    );
    expect(
      find.descendant(
        of: tile,
        matching: find.byIcon(Icons.warning_amber_rounded),
      ),
      findsOneWidget,
    );
  });

  group('加固页的“退出深度模式”', () {
    Future<void> openDeepModeDetail(WidgetTester tester) async {
      await tester.tap(find.text('深度模式'));
      await tester.pumpAndSettle();
    }

    testWidgets('还有锁定没到期时：没有退出按钮，并写明原因', (tester) async {
      await pumpApp(
        tester,
        home: const HardeningScreen(),
        locks: [countdown],
        deviceOwner: true,
      );
      await openDeepModeDetail(tester);

      expect(find.text('退出深度模式'), findsNothing);
      expect(find.text('我已执行，重新检测'), findsNothing);
      expect(find.textContaining('不能在这里退出深度模式'), findsOneWidget);
      // 电脑上的命令还在：那是 AppLocker 打不开时的救急通道。
      expect(find.text(HardeningScreen.adbLeaveCommand), findsOneWidget);
    });

    testWidgets('每日重复的锁定：写明它不会到期', (tester) async {
      await pumpApp(
        tester,
        home: const HardeningScreen(),
        locks: [daily],
        deviceOwner: true,
      );
      await openDeepModeDetail(tester);

      expect(find.text('退出深度模式'), findsNothing);
      expect(find.textContaining('不会到期'), findsOneWidget);
    });

    testWidgets('没有任何锁定时：可以退出', (tester) async {
      await pumpApp(
        tester,
        home: const HardeningScreen(),
        deviceOwner: true,
      );
      await openDeepModeDetail(tester);

      expect(find.text('退出深度模式'), findsOneWidget);
    });
  });
}
