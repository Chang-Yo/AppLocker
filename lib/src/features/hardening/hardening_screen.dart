import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, PlatformException;
import 'package:provider/provider.dart';

import '../../data/lock_rule.dart';
import '../../state/lock_controller.dart';
import '../../state/permission_controller.dart';

/// 加固页：一行一项，点开看说明和操作。
///
/// 列表上只放“图标 + 名称 + 一句话”，密集的说明文字全部收进每一项的底部面板，
/// 保持这一页一眼能扫完。
class HardeningScreen extends StatelessWidget {
  const HardeningScreen({super.key});

  /// 把 AppLocker 设为“设备所有者”的命令，用户需要用电脑执行一次。
  static const adbCommand =
      'adb shell dpm set-device-owner com.changyo.app_locker/.blocker.LockAdminReceiver';

  /// 界面打不开时，在电脑上退出深度模式的命令。
  static const adbLeaveCommand =
      'adb shell am broadcast -a com.changyo.app_locker.LEAVE_DEEP_MODE '
      '-n com.changyo.app_locker/.blocker.LeaveDeepModeReceiver';

  @override
  Widget build(BuildContext context) {
    final permissions = context.watch<PermissionController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('加固'),
        actions: [
          IconButton(
            tooltip: '重新检测',
            onPressed: () => context.read<PermissionController>().refresh(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              '让 AppLocker 更难被系统清理或顺手关掉。',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 16),
          _Group(
            tiles: [
              _HardeningTile(
                icon: Icons.accessibility_new,
                title: '无障碍服务',
                subtitle: '拦截被锁应用',
                on: permissions.accessibilityConnected,
                onLabel: '运行中',
                offLabel: permissions.accessibilityConfigured ? '未连接' : '未开启',
                detail: _accessibilityDetail,
              ),
              _HardeningTile(
                icon: Icons.shield_moon_outlined,
                title: '守护服务',
                subtitle: '后台常驻，防清理',
                on: permissions.guardRunning,
                onLabel: '运行中',
                offLabel: '未运行',
                detail: _guardDetail,
              ),
              _HardeningTile(
                icon: Icons.battery_saver_outlined,
                title: '电池优化',
                subtitle: '加入电池白名单',
                on: permissions.batteryExempt,
                onLabel: '已关闭',
                offLabel: '未关闭',
                detail: _batteryDetail,
              ),
              _HardeningTile(
                icon: Icons.notifications_outlined,
                title: '守护通知',
                subtitle: '状态栏守护提醒',
                on: permissions.notificationsEnabled,
                onLabel: '已开启',
                offLabel: '未开启',
                detail: _notificationDetail,
              ),
              _HardeningTile(
                icon: Icons.admin_panel_settings_outlined,
                title: '设备管理器',
                subtitle: '防顺手停止、卸载',
                on: permissions.deviceAdmin,
                onLabel: '已激活',
                offLabel: '未激活',
                detail: _adminDetail,
              ),
              _HardeningTile(
                icon: Icons.enhanced_encryption_outlined,
                title: '深度模式',
                subtitle: '系统级拦截，需要电脑',
                on: permissions.deviceOwner,
                onLabel: '已开启',
                offLabel: '未开启',
                warning: true,
                detail: _deepModeDetail,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---- 每一项的底部面板：说明 + 操作 ----
  //
  // 面板内容都在 builder（构建期）里读状态，这样面板开着时状态一变，内容跟着刷新。

  void _accessibilityDetail(BuildContext context) {
    showHardeningSheet(
      context,
      icon: Icons.accessibility_new,
      title: '无障碍服务',
      builder: (sheetContext) {
        final permissions = sheetContext.watch<PermissionController>();
        final connected = permissions.accessibilityConnected;
        final configured = permissions.accessibilityConfigured;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHeader(
              sheetContext,
              on: connected,
              onLabel: '运行中',
              offLabel: configured ? '未连接' : '未开启',
            ),
            if (configured && !connected)
              const _Bullet(
                '系统设置里的开关还开着，但服务没有真正连上，普通模式下拦截不会生效。通常是系统清理、后台限制或安全管控把它停掉了。',
              )
            else if (!connected)
              const _Bullet('普通模式靠它盖住被锁应用；未开启时只能靠深度模式（如果已开启）。'),
            const _Bullet('识别屏幕上的窗口属于哪个应用，并盖住被锁应用；不读取窗口里的文字和控件。'),
            const _Bullet('如果过一会儿又断开，请检查电池优化、自启动和手机管家的风险管控。'),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: connected
                  ? null
                  : () async {
                      final controller = sheetContext
                          .read<PermissionController>();
                      Navigator.of(sheetContext).pop();
                      await controller.openAccessibilitySettings();
                    },
              icon: Icon(connected ? Icons.check : Icons.open_in_new),
              label: Text(connected ? '已开启' : '前往系统设置开启'),
            ),
          ],
        );
      },
    );
  }

  void _guardDetail(BuildContext context) {
    showHardeningSheet(
      context,
      icon: Icons.shield_moon_outlined,
      title: '守护服务',
      builder: (sheetContext) {
        final permissions = sheetContext.watch<PermissionController>();
        final errorText = switch (permissions.guardStartError) {
          'background_restricted' => '上一次启动被系统拒绝：Android 不允许后台应用启动前台服务。请让 AppLocker 保持在前台再点重试，并检查电池优化、自启动设置。',
          'foreground_failed' =>
            '上一次启动失败：系统没有允许守护服务进入前台。请再点一次重试；如果仍然失败，请检查通知权限和系统后台限制。',
          _ => null,
        };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHeader(
              sheetContext,
              on: permissions.guardRunning,
              onLabel: '运行中',
              offLabel: '未运行',
            ),
            const _Bullet(
              '原生 Android 上划掉最近任务也会继续运行；部分国产系统会把划掉任务当成强行停止，不要用它来结束 AppLocker。',
            ),
            const _Bullet('通知栏常驻一条“AppLocker 守护中”；通知不见了，说明守护已停。'),
            const _Bullet('打开主界面时自动启动，重启手机后也会自动启动。'),
            if (!permissions.guardRunning && errorText != null)
              _Bullet(errorText),
            if (!permissions.guardRunning) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () async {
                  final controller = sheetContext.read<PermissionController>();
                  await controller.startGuard();
                  await controller.refresh();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('启动守护服务'),
              ),
            ],
          ],
        );
      },
    );
  }

  void _batteryDetail(BuildContext context) {
    showHardeningSheet(
      context,
      icon: Icons.battery_saver_outlined,
      title: '电池优化',
      builder: (sheetContext) {
        final permissions = sheetContext.watch<PermissionController>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHeader(
              sheetContext,
              on: permissions.batteryExempt,
              onLabel: '已关闭',
              offLabel: '未关闭',
            ),
            // 深度模式下正在生效的锁定由系统执行，AppLocker 被杀也不失效，后果不同。
            if (permissions.deviceOwner)
              const _Bullet('深度模式下锁定由系统执行，被清理不影响锁定本身；但锁定的开始和结束可能不准时。')
            else
              const _Bullet('不关闭的话，部分系统的“一键清理”会连 AppLocker 一起杀掉，锁定随之失效。'),
            const _Bullet('点下面的按钮，在系统对话框里选“允许”。'),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: permissions.batteryExempt
                  ? null
                  : () async {
                      // 先取好要用的东西再关面板：pop 之后这个 context 就不能用了。
                      final controller = sheetContext
                          .read<PermissionController>();
                      Navigator.of(sheetContext).pop();
                      await controller.requestBatteryExemption();
                      await controller.refresh();
                    },
              icon: Icon(
                permissions.batteryExempt ? Icons.check : Icons.open_in_new,
              ),
              label: Text(permissions.batteryExempt ? '已关闭' : '前往系统设置关闭'),
            ),
          ],
        );
      },
    );
  }

  void _notificationDetail(BuildContext context) {
    showHardeningSheet(
      context,
      icon: Icons.notifications_outlined,
      title: '守护通知',
      builder: (sheetContext) {
        final permissions = sheetContext.watch<PermissionController>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHeader(
              sheetContext,
              on: permissions.notificationsEnabled,
              onLabel: '已开启',
              offLabel: '未开启',
            ),
            const _Bullet('开启后才能看到常驻的“守护中”通知，一眼确认守护还在。'),
            const _Bullet('不开启不影响拦截，守护服务照样在后台运行。'),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () async {
                final controller = sheetContext.read<PermissionController>();
                Navigator.of(sheetContext).pop();
                await controller.openNotificationSettings();
              },
              icon: Icon(
                permissions.notificationsEnabled
                    ? Icons.check
                    : Icons.open_in_new,
              ),
              label: Text(
                permissions.notificationsEnabled ? '已开启' : '前往系统设置开启',
              ),
            ),
          ],
        );
      },
    );
  }

  void _adminDetail(BuildContext context) {
    showHardeningSheet(
      context,
      icon: Icons.admin_panel_settings_outlined,
      title: '设备管理器',
      builder: (sheetContext) {
        final permissions = sheetContext.watch<PermissionController>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHeader(
              sheetContext,
              on: permissions.deviceAdmin,
              onLabel: '已激活',
              offLabel: '未激活',
            ),
            const _Bullet('激活后，系统设置里点“强行停止”不会有任何反应；卸载时系统会先要求停用它。'),
            const _Bullet('挡不住电脑上的 adb 命令。要这种强度，开深度模式。'),
            const _Bullet('AppLocker 不锁屏、不清除数据，要的只是“设备管理应用”这个身份。'),
            const _Bullet('要停用：系统设置里搜索“设备管理应用”，找到 AppLocker 点“停用”。'),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              onPressed: permissions.deviceAdmin
                  ? null
                  : () async {
                      final controller = sheetContext
                          .read<PermissionController>();
                      Navigator.of(sheetContext).pop();
                      await controller.requestDeviceAdmin();
                      await controller.refresh();
                    },
              icon: Icon(
                permissions.deviceAdmin ? Icons.check : Icons.open_in_new,
              ),
              label: Text(permissions.deviceAdmin ? '已激活' : '前往系统设置激活'),
            ),
          ],
        );
      },
    );
  }

  void _deepModeDetail(BuildContext context) {
    showHardeningSheet(
      context,
      icon: Icons.enhanced_encryption_outlined,
      title: '深度模式',
      builder: (sheetContext) {
        final permissions = sheetContext.watch<PermissionController>();
        // 还没到期的锁定。有的话不能在这里退出深度模式：退出会放掉所有被系统暂停的应用，
        // 锁定就只剩无障碍服务这一层，而去系统设置里关掉服务就什么都没有了。
        final locks = sheetContext.watch<LockController>().rules;
        final on = permissions.deviceOwner;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sheetHeader(sheetContext, on: on, onLabel: '已开启', offLabel: '未开启'),
            const _Bullet('锁定时段内，被锁应用被系统直接暂停：点图标提示“被工作政策阻止”，通知、多任务里也没有。'),
            const _Bullet('执行者是系统：拒绝“强行停止”和卸载（连电脑上的 adb 也不行），重启后照样生效。'),
            const _Bullet('开启期间系统会显示“受管理”图标和“此设备属于您的组织”提示，退出后消失。'),
            const _Bullet('前提：设备上没有其他设备所有者，也没有已登录的账号。'),
            if (on) ...[
              if (locks.isEmpty)
                const _Bullet(
                  'AppLocker 打不开时，被暂停的应用会一直暂停，只能用电脑执行下面的命令退出。拿不准就别开。',
                )
              else if (locks.any((rule) => rule.mode == LockMode.daily))
                const _Bullet('有“每日重复”的锁定，它不会到期：不能在这里退出深度模式，只能用电脑执行下面的命令。')
              else
                _Bullet(
                  '还有 ${locks.length} 个锁定没到期，到期前不能在这里退出深度模式；等不及就用电脑执行下面的命令。',
                ),
            ],
            const SizedBox(height: 12),
            _CommandBox(
              label: on ? '在电脑上执行这条命令退出：' : '手机连上电脑，执行这条命令开启：',
              command: on ? adbLeaveCommand : adbCommand,
            ),
            const SizedBox(height: 12),
            // 有没到期的锁定时不放“退出”按钮；原生侧还有第二道判断，会直接拒绝。
            if (!on)
              FilledButton.tonalIcon(
                onPressed: () async {
                  final controller = sheetContext.read<PermissionController>();
                  Navigator.of(sheetContext).pop();
                  await controller.refresh();
                },
                icon: const Icon(Icons.refresh),
                label: const Text('我已执行，重新检测'),
              )
            else if (locks.isEmpty)
              FilledButton.tonalIcon(
                onPressed: () => _leaveDeepMode(sheetContext),
                icon: const Icon(Icons.logout),
                label: const Text('退出深度模式'),
              ),
          ],
        );
      },
    );
  }

  Future<void> _leaveDeepMode(BuildContext context) async {
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.logout,
                  color: Theme.of(sheetContext).colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '退出深度模式？',
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text('AppLocker 不再是设备所有者，设备管理器一并停用；之后锁定只靠无障碍服务拦截。'),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(sheetContext).pop(false),
                    child: const Text('取消'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.of(sheetContext).pop(true),
                    child: const Text('退出'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !context.mounted) return;
    // 先取好要用的东西再关面板：pop 之后这个 context 就不能用了。
    final controller = context.read<PermissionController>();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop(); // 关掉说明面板
    String message;
    try {
      final ok = await controller.leaveDeepMode();
      message = ok ? '已退出深度模式' : '退出没有成功，请重试';
    } on PlatformException catch (error) {
      // 原生侧的第二次判断：还有没到期的锁定时它也会拒绝，原因直接给用户看。
      message = error.message ?? '退出没有成功，请重试。';
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
    await controller.refresh();
  }
}

/// 底部说明面板的外壳：拖动手柄 + 可滚动内容。内容由 [builder] 在构建期生成，
/// 所以里面可以用 `watch` 跟随状态刷新。
Future<void> showHardeningSheet(
  BuildContext context, {
  required IconData icon,
  required String title,
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheetContext) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  icon,
                  size: 24,
                  color: Theme.of(sheetContext).colorScheme.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            builder(sheetContext),
          ],
        ),
      ),
    ),
  );
}

/// 面板标题下的状态行：一个状态小标签。
Widget _sheetHeader(
  BuildContext context, {
  required bool on,
  required String onLabel,
  required String offLabel,
}) {
  return Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 16),
    child: Align(
      alignment: Alignment.centerLeft,
      child: _StatusPill(on: on, onLabel: onLabel, offLabel: offLabel),
    ),
  );
}

/// 一条可以用电脑执行的 adb 命令：整块就是一个“复制”按钮，点任意位置复制整条命令。
/// （不用可选中文本——复制整条命令是唯一用途，点中小图标太难点。）
/// 复制成功就地把右侧图标换成对勾：面板是浮层，底部提示条会被它挡住。
class _CommandBox extends StatefulWidget {
  const _CommandBox({required this.label, required this.command});

  final String label;
  final String command;

  @override
  State<_CommandBox> createState() => _CommandBoxState();
}

class _CommandBoxState extends State<_CommandBox> {
  bool _copied = false;
  Timer? _revertTimer;

  void _copy() {
    Clipboard.setData(ClipboardData(text: widget.command));
    _revertTimer?.cancel();
    setState(() => _copied = true);
    _revertTimer = Timer(const Duration(seconds: 1), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  void dispose() {
    _revertTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 16),
      child: Material(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        child: Tooltip(
          message: '复制命令',
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _copy,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.label,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.command,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // 复制成功图标换成对勾，1 秒后换回；反馈就在指尖，不依赖被面板挡住的提示条。
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 150),
                    child: Icon(
                      _copied ? Icons.check : Icons.copy_outlined,
                      key: ValueKey(_copied),
                      size: 20,
                      color: _copied ? scheme.primary : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 加固页的分组列表：一个圆角容器，里面一行一项，项与项之间细分隔线。
class _Group extends StatelessWidget {
  const _Group({required this.tiles});

  final List<_HardeningTile> tiles;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 底色和边框用 Material 画，不用 Container：列表行的点按水波纹是画在“离它最近的 Material”上的，
    // 中间隔一层带底色的 Container 就会把它盖住，点了没有反馈。
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 72),
            tiles[i],
          ],
        ],
      ),
    );
  }
}

/// 加固页的一行：图标、名称、一句话、状态，点击打开说明面板。
class _HardeningTile extends StatelessWidget {
  const _HardeningTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.on,
    required this.onLabel,
    required this.offLabel,
    required this.detail,
    this.warning = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool on;
  final String onLabel;
  final String offLabel;
  final void Function(BuildContext context) detail;

  /// 高危操作：在名称旁边显示一个警告图标。
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? scheme.primaryContainer : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          icon,
          size: 20,
          color: on ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        ),
      ),
      title: Row(
        children: [
          Flexible(child: Text(title, style: theme.textTheme.titleSmall)),
          if (warning) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: '高危操作，请先了解风险',
              child: Icon(
                Icons.warning_amber_rounded,
                size: 20,
                color: scheme.error,
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(
        subtitle,
        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _StatusPill(on: on, onLabel: onLabel, offLabel: offLabel),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right, size: 20, color: scheme.onSurfaceVariant),
        ],
      ),
      onTap: () => detail(context),
    );
  }
}

/// 状态小标签：开启时用主色容器，关闭时灰色。
class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.on,
    required this.onLabel,
    required this.offLabel,
  });

  final bool on;
  final String onLabel;
  final String offLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      // 胶囊里的文字离彩色背景边至少 6dp：太近看起来像“背景贴着字”。
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: on ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        on ? onLabel : offLabel,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: on ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// 面板里的一条要点。
class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Icon(Icons.circle, size: 6, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
