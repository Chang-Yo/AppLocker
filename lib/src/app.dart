import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'features/home/home_screen.dart';
import 'features/permission/permission_gate_screen.dart';
import 'features/terms/terms_screen.dart';
import 'state/apps_controller.dart';
import 'state/feedback_controller.dart';
import 'state/lock_controller.dart';
import 'state/permission_controller.dart';
import 'state/terms_controller.dart';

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

/// 依次决定显示哪一页：条款确认 → 权限引导 → 主界面。三页共用同一份状态。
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
      // 回到前台时顺便看看有没有新的反馈回复（没有本机反馈记录时不会联网）。
      context.read<FeedbackController>().refreshStatus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final terms = context.watch<TermsController>();
    final permissions = context.watch<PermissionController>();
    if (!terms.loaded || !permissions.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    // 没确认条款时只显示条款页，后面的页面（包括权限申请）一概不出现。
    // 拦截需要执行者：无障碍服务（盖住被锁应用）或深度模式（系统直接暂停），有其一即可。
    final Widget page = !terms.accepted
        ? const TermsScreen(key: ValueKey('terms'))
        : permissions.blockingReady
            ? const HomeScreen(key: ValueKey('home'))
            : const PermissionGateScreen(key: ValueKey('gate'));
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: page,
    );
  }
}
