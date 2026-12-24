import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../state/permission_controller.dart';
import '../home/widgets/app_icon.dart';

/// 权限引导页：无障碍服务未开启时显示，开启后自动切换到主界面。
///
/// 不自设任何“安全围栏”——这里只解释每个权限为什么需要，以及怎么开启；
/// 是否授予完全由用户自己在系统设置里决定。
class PermissionGateScreen extends StatelessWidget {
  const PermissionGateScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final permissions = context.watch<PermissionController>();
    final accessibilityOn = permissions.accessibilityConnected;
    final accessibilityConfigured = permissions.accessibilityConfigured;
    final accessibilityDisconnected =
        accessibilityConfigured && !accessibilityOn;
    final batteryOn = permissions.batteryExempt;
    final notificationsOn = permissions.notificationsEnabled;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
          children: [
            // 顶部放应用图标和名字：让用户一眼知道是谁在要权限（Google 权限页的做法）。
            AppIcon(packageName: appPackageName, label: appName, size: 64),
            const SizedBox(height: 8),
            Text(
              appName,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              accessibilityOn
                  ? '无障碍服务已开启'
                  : accessibilityDisconnected
                  ? '无障碍服务已开启，但没有连上'
                  : '需要开启无障碍服务',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              accessibilityDisconnected
                  ? '系统设置里的开关还开着，但服务没有真正运行，当前拦截不会生效。'
                        '通常是系统清理、后台限制或安全管控把它停掉了。'
                  : '无障碍服务是 Android 留给应用锁类工具的唯一入口：'
                        'AppLocker 用它认出被锁定的应用，并把它们盖住。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),

            _SectionCard(
              icon: Icons.accessibility_new,
              title: '无障碍服务',
              statusLabel: accessibilityOn
                  ? '运行中'
                  : accessibilityDisconnected
                  ? '已开启但未连接'
                  : '未开启',
              statusOn: accessibilityOn,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _BulletLine('识别屏幕上的窗口属于哪个应用，并盖住被锁应用（不读取任何文字和控件）'),
                  const _BulletLine('多任务、分屏、画中画里打开被锁应用，一样拦截'),
                  const _BulletLine('锁定记录只保存在本机，不上传'),
                  if (accessibilityDisconnected) ...[
                    const SizedBox(height: 4),
                    Text(
                      '处理办法：回到系统设置，把 AppLocker 的无障碍开关关掉再打开。'
                      '如果过一会儿又断开，请检查电池优化、自启动和手机管家的风险管控。',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                        height: 1.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text('开启步骤', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 6),
                  const _NumberedLine(1, '点击下方按钮进入系统无障碍设置页'),
                  const _NumberedLine(2, '在列表里找到 AppLocker，打开开关（部分机型会弹出系统确认框）'),
                  const _NumberedLine(3, '返回本应用，状态会自动刷新'),
                  const SizedBox(height: 8),
                  Text(
                    '如果开关是灰色的或提示“受限设置”：在 AppLocker 的应用信息页右上角菜单里打开“允许受限设置”，再回来开启。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: accessibilityOn
                        ? null
                        : () => context
                              .read<PermissionController>()
                              .openAccessibilitySettings(),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(
                      accessibilityOn
                          ? '已开启'
                          : accessibilityDisconnected
                          ? '前往系统设置重新开启'
                          : '前往系统设置开启',
                    ),
                  ),
                  if (!accessibilityOn)
                    TextButton(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        await context.read<PermissionController>().refresh();
                        if (!context.mounted) return;
                        final latest = context.read<PermissionController>();
                        if (!latest.accessibilityConnected) {
                          messenger.showSnackBar(
                            SnackBar(
                              content: Text(
                                latest.accessibilityConfigured
                                    ? '系统设置里的开关还开着，但服务还没有连上。请把 AppLocker 的无障碍开关关掉再打开。'
                                    : '还没有检测到服务开启。请确认在系统设置里打开了 AppLocker 的开关。',
                              ),
                            ),
                          );
                        }
                      },
                      child: const Text('重新检测'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            _SectionCard(
              icon: Icons.battery_saver_outlined,
              title: '电池优化（强烈建议）',
              statusLabel: batteryOn ? '已关闭' : '未关闭',
              statusOn: batteryOn,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _BulletLine('不关闭的话，“一键清理”会连 AppLocker 一起杀掉'),
                  const _BulletLine('点击按钮后会弹出系统对话框，选择“允许”'),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: batteryOn
                        ? null
                        : () => context
                              .read<PermissionController>()
                              .requestBatteryExemption(),
                    icon: Icon(batteryOn ? Icons.check : Icons.open_in_new),
                    label: Text(batteryOn ? '已关闭' : '前往系统设置关闭'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            _SectionCard(
              icon: Icons.notifications_outlined,
              title: '守护通知（可选）',
              statusLabel: notificationsOn ? '已开启' : '未开启',
              statusOn: notificationsOn,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _BulletLine('通知栏常驻一条“守护中”，一眼看出守护还在'),
                  const _BulletLine('不开启不影响拦截'),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () => context
                        .read<PermissionController>()
                        .openNotificationSettings(),
                    icon: Icon(
                      notificationsOn ? Icons.check : Icons.open_in_new,
                    ),
                    label: Text(notificationsOn ? '已开启' : '前往系统设置开启'),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),
            Text(
              '在系统设置里撤回权限后，本应用会回到这个页面。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.statusLabel,
    required this.statusOn,
    required this.child,
  });

  final IconData icon;
  final String title;
  final String statusLabel;
  final bool statusOn;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
              Container(
                // 和加固页的状态胶囊一致：文字离背景边至少 6dp。
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: statusOn
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: statusOn
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _BulletLine extends StatelessWidget {
  const _BulletLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              Icons.circle,
              size: 6,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NumberedLine extends StatelessWidget {
  const _NumberedLine(this.number, this.text);

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            // 20dp 的圆给 labelSmall 的数字四边留出约 5dp，18dp 会贴边。
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$number',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
