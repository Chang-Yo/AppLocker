import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'features/about/update_sheet.dart';
import 'features/home/home_screen.dart';
import 'features/permission/permission_gate_screen.dart';
import 'features/terms/terms_screen.dart';
import 'state/apps_controller.dart';
import 'state/feedback_controller.dart';
import 'state/lock_controller.dart';
import 'state/permission_controller.dart';
import 'state/terms_controller.dart';
import 'state/update_controller.dart';

class AppLockerApp extends StatelessWidget {
  const AppLockerApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Material You：优先用系统从壁纸取的色板；测试环境或旧系统拿不到时
    // buildAppTheme 会退回品牌色。浅色/深色都跟随系统。
    return DynamicColorBuilder(
      builder: (lightScheme, darkScheme) => MaterialApp(
        title: 'AppLocker',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light, lightScheme),
        darkTheme: buildAppTheme(Brightness.dark, darkScheme),
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const RootScreen(),
      ),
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
  late final UpdateController _update;
  bool _inForeground = true;
  bool _inBackground = false;
  bool _autoCheckStarted = false;
  bool _promptScheduled = false;
  bool _promptOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _update = context.read<UpdateController>();
    _update.addListener(_onUpdateChanged);
  }

  @override
  void dispose() {
    _update.removeListener(_onUpdateChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _inForeground = true;
      final wasInBackground = _inBackground;
      _inBackground = false;
      // 从系统设置页回来时重新检查权限；同时刷新锁定状态（每日锁定时段可能刚好开始）。
      context.read<PermissionController>().refresh();
      context.read<LockController>().reload();
      context.read<AppsController>().reload();
      // 回到前台时顺便看看有没有新的反馈回复（没有本机反馈记录时不会联网）。
      context.read<FeedbackController>().refreshStatus();
      final terms = context.read<TermsController>();
      if (terms.loaded &&
          terms.accepted &&
          !_promptOpen &&
          // 系统安装器是对话框式界面：它弹出来时应用只 inactive、没有 paused，
          // wasInBackground 还是 false。但用户取消安装回来时，“安装中”必须被
          // 放回“发现新版本”，不然界面上没有任何入口能再走更新流程。
          (wasInBackground || _update.stage == UpdateStage.installing)) {
        unawaited(_update.recheckOnResume());
      }
      // 后台检查发现新版本时如果应用不在前台，等回到前台再弹提示框。
      if (_update.autoPromptPending) _scheduleAutoPrompt();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _inForeground = false;
      _inBackground = true;
    } else if (state == AppLifecycleState.inactive) {
      _inForeground = false;
    }
  }

  void _onUpdateChanged() {
    if (_update.autoPromptPending) _scheduleAutoPrompt();
  }

  /// 弹框要等当前帧的 build 结束，不能在 build 过程中直接调用 showDialog。
  void _scheduleAutoPrompt() {
    if (!_inForeground || _promptScheduled || _promptOpen) return;
    _promptScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _promptScheduled = false;
      unawaited(_maybeShowAutoPrompt());
    });
    // 根组件并没有监听 UpdateController：后台检查完成时界面可能完全空闲、没有任何重建，
    // 不主动要一帧的话，上面的 post-frame 回调要等到用户下一次触摸才会执行，提示框就弹不出来。
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// 确认条款后，每次打开应用静默检查一次更新。未确认条款不联网。
  void _maybeAutoCheck(TermsController terms) {
    if (_autoCheckStarted || !terms.loaded || !terms.accepted) return;
    _autoCheckStarted = true;
    unawaited(_update.autoCheck());
  }

  Future<void> _maybeShowAutoPrompt() async {
    if (!mounted || _promptOpen || !_inForeground) return;
    if (!_update.autoPromptPending ||
        _update.stage != UpdateStage.available) {
      return;
    }
    final terms = context.read<TermsController>();
    if (!terms.loaded || !terms.accepted) return;
    final permissions = context.read<PermissionController>();
    if (!permissions.loaded) return;

    _promptOpen = true;
    // 先清掉标记：弹框期间不要再被重复安排；用户选“以后再说”后按版本静默 6 小时。
    _update.clearAutoPrompt();
    try {
      final shouldUpdate = await showUpdatePrompt(context);
      if (!mounted) return;
      if (shouldUpdate) {
        unawaited(_update.startUpdate());
        unawaited(showUpdateSheet(context));
      } else {
        // “以后再说”：同一版本 6 小时内不再自动弹框。
        await _update.snoozeAutoPrompt();
      }
    } finally {
      _promptOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final terms = context.watch<TermsController>();
    final permissions = context.watch<PermissionController>();
    if (!terms.loaded || !permissions.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    _maybeAutoCheck(terms);
    if (_update.autoPromptPending) _scheduleAutoPrompt();
    // 没确认条款时只显示条款页，后面的页面（包括权限申请）一概不出现。
    // 拦截需要执行者：无障碍服务（盖住被锁应用）或深度模式（系统直接暂停），有其一即可。
    final Widget page = !terms.accepted
        ? const TermsScreen(key: ValueKey('terms'))
        : permissions.blockingReady
            ? const HomeScreen(key: ValueKey('home'))
            : const PermissionGateScreen(key: ValueKey('gate'));
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      // M3 的 fade-through：新页面淡入时从 94% 放大到原尺寸，页面切换不生硬。
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(
            CurvedAnimation(parent: animation, curve: Curves.easeOut),
          ),
          child: child,
        ),
      ),
      child: page,
    );
  }
}
