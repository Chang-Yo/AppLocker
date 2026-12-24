import 'package:app_locker/src/app.dart';
import 'package:app_locker/src/data/platform/locker_api.dart';
import 'package:app_locker/src/features/home/home_screen.dart';
import 'package:app_locker/src/features/permission/permission_gate_screen.dart';
import 'package:app_locker/src/features/terms/terms_screen.dart';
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

/// 条款确认是进入应用的硬门槛：没确认就只能看到条款页。
/// 原生通道全部用假实现代替，这里只验证界面侧的门控逻辑。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  var termsAccepted = false;
  var accessibilityOn = true;
  var deviceOwner = false;
  final acceptCalls = <MethodCall>[];

  setUp(() {
    termsAccepted = false;
    accessibilityOn = true;
    deviceOwner = false;
    acceptCalls.clear();
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/terms'),
      (call) async {
        if (call.method == 'accept') {
          acceptCalls.add(call);
          termsAccepted = true;
        }
        return {'accepted': termsAccepted, 'version': 1};
      },
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('app_locker/permissions'),
      (call) async => {
        'accessibility': accessibilityOn,
        'guardRunning': true,
        'batteryExempt': true,
        'notificationsEnabled': true,
        'deviceAdmin': false,
        'deviceOwner': deviceOwner,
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

  Widget buildApp() {
    final api = LockerApi();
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
        ChangeNotifierProvider(
          create: (_) => UpdateController(api)..load(),
        ),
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

  /// 条款页很长，列表只构建可视区域附近的条目；要一路滚到底才能看到勾选框。
  Future<void> scrollToEndAndAgree(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.byType(CheckboxListTile),
      300,
      scrollable: find.byType(Scrollable),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
  }

  testWidgets('未确认条款时只显示条款页，勾选后才能确认', (tester) async {
    await tester.pumpWidget(buildApp());
    await settleLoaded(tester);

    expect(find.byType(TermsScreen), findsOneWidget);
    expect(find.byType(PermissionGateScreen), findsNothing);
    expect(find.byType(HomeScreen), findsNothing);

    final button = find.widgetWithText(FilledButton, '确认并继续');
    expect(tester.widget<FilledButton>(button).onPressed, isNull,
        reason: '没勾选时按钮必须是禁用的');
    await tester.tap(button);
    await settleLoaded(tester);
    expect(acceptCalls, isEmpty, reason: '没勾选时不能向原生提交确认');

    await scrollToEndAndAgree(tester);
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(acceptCalls.length, 1);
    expect(find.byType(TermsScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('已确认过条款时不再显示条款页', (tester) async {
    termsAccepted = true;
    await tester.pumpWidget(buildApp());
    await settleLoaded(tester);

    expect(find.byType(TermsScreen), findsNothing);
    expect(acceptCalls, isEmpty);
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('确认条款但没开无障碍服务时进入权限引导页', (tester) async {
    accessibilityOn = false;
    await tester.pumpWidget(buildApp());
    await settleLoaded(tester);

    final button = find.widgetWithText(FilledButton, '确认并继续');
    await scrollToEndAndAgree(tester);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.byType(TermsScreen), findsNothing);
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.byType(PermissionGateScreen), findsOneWidget);
  });

  testWidgets('深度模式开启时，即使没开无障碍服务也直接进主界面', (tester) async {
    termsAccepted = true;
    accessibilityOn = false;
    deviceOwner = true;
    await tester.pumpWidget(buildApp());
    await settleLoaded(tester);

    expect(find.byType(PermissionGateScreen), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
