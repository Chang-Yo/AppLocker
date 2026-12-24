import 'package:app_locker/src/data/platform/locker_api.dart';
import 'package:app_locker/src/features/home/home_screen.dart';
import 'package:app_locker/src/state/apps_controller.dart';
import 'package:app_locker/src/state/feedback_controller.dart';
import 'package:app_locker/src/state/lock_controller.dart';
import 'package:app_locker/src/state/permission_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// 主页状态卡随滑动方向折叠：向下滑列表收起，给列表让位；向上滑或回到顶部展开。
/// 守护异常的提示行不参与折叠（在 lock/permission 相关测试里单独验证）。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    // 应用列表给 30 个条目，让列表真的可以滚起来；图标取不到就用占位方块。
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/apps'),
      (call) async {
        if (call.method == 'listApps') {
          return [
            for (var i = 0; i < 30; i++)
              {
                'packageName': 'com.example.app$i',
                'label': '应用 $i',
                'isSystem': false,
              },
          ];
        }
        return null;
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/locks'),
      (call) async => <Object>[],
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/permissions'),
      (call) async => {
        'accessibility': true,
        'guardRunning': true,
        'batteryExempt': true,
        'notificationsEnabled': true,
        'deviceAdmin': false,
        'deviceOwner': false,
      },
    );
  });

  Future<void> pumpHome(WidgetTester tester) async {
    // 手机竖屏：让列表有足够多的行可以滚动。
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = LockerApi();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AppsController(api)..reload()),
          ChangeNotifierProvider(create: (_) => LockController(api)..reload()),
          ChangeNotifierProvider(
            create: (_) => PermissionController(api)..refresh(),
          ),
          ChangeNotifierProvider(create: (_) => FeedbackController(api)),
        ],
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('向下滑列表收起状态卡，向上滑展开', (tester) async {
    await pumpHome(tester);
    expect(find.text('还没有设置锁定'), findsOneWidget);

    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(find.text('还没有设置锁定'), findsNothing, reason: '向下滑列表时状态卡要收起');

    await tester.drag(find.byType(ListView).first, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(find.text('还没有设置锁定'), findsOneWidget, reason: '向上滑列表时状态卡要展开');
  });

  testWidgets('回到顶部时状态卡重新展开', (tester) async {
    await pumpHome(tester);

    // 滑远一点（跨过折叠的判定），再一路滑回顶部。
    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('还没有设置锁定'), findsNothing);

    await tester.drag(find.byType(ListView).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(find.text('还没有设置锁定'), findsOneWidget, reason: '回到顶部状态卡要展开');
  });
}
