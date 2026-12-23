import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'features/home/home_screen.dart';
import 'features/permission/permission_gate_screen.dart';
import 'state/apps_controller.dart';
import 'state/lock_controller.dart';
import 'state/permission_controller.dart';

class AppLockerApp extends StatelessWidget {
  const AppLockerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AppLocker',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const RootScreen(),
    );
  }
}

/// 决定显示权限引导页还是主界面；两个页面共用同一份权限状态。
class RootScreen extends StatefulWidget {
  const RootScreen({super.key});

  @override
  State<RootScreen> createState() => _RootScreenState();
}

class _RootScreenState extends State<RootScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // 从系统设置页回来时重新检查权限；同时刷新锁定状态（每日锁定时段可能刚好开始）。
      context.read<PermissionController>().refresh();
      context.read<LockController>().reload();
      context.read<AppsController>().reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final permissions = context.watch<PermissionController>();
    if (!permissions.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: permissions.accessibilityEnabled
          ? const HomeScreen(key: ValueKey('home'))
          : const PermissionGateScreen(key: ValueKey('gate')),
    );
  }
}
