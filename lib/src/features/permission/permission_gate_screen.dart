import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/permission_controller.dart';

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
    final accessibilityOn = permissions.accessibilityEnabled;
    final overlayOn = permissions.overlayGranted;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
          children: [
            Icon(
              Icons.security,
              size: 64,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              accessibilityOn ? '无障碍服务已开启' : '需要开启无障碍服务',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Android 不允许普通应用直接知道“现在打开了哪个应用”，也不允许直接阻止别的应用启动。'
              '无障碍服务是系统开放给这类工具的唯一入口，AppLocker 用它来识别前台应用、拦截被锁定的应用。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),

            _SectionCard(
              icon: Icons.accessibility_new,
              title: '无障碍服务',
              statusLabel: accessibilityOn ? '已开启' : '未开启',
              statusOn: accessibilityOn,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _BulletLine('识别当前打开的应用（只读取应用标识，不读取屏幕上的任何内容）'),
                  const _BulletLine('打开被锁定的应用时立即显示拦截页'),
                  const _BulletLine('锁定记录只保存在本机，不联网、不上传'),
                  const SizedBox(height: 12),
                  Text(
                    '开启步骤',
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 6),
                  const _NumberedLine(1, '点击下方按钮进入系统无障碍设置页'),
                  const _NumberedLine(2, '在列表里找到 AppLocker，打开开关（部分机型会弹出系统确认框）'),
                  const _NumberedLine(3, '返回本应用，状态会自动刷新'),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: accessibilityOn
                        ? null
                        : () => context
                            .read<PermissionController>()
                            .openAccessibilitySettings(),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(accessibilityOn ? '已开启' : '前往系统设置开启'),
                  ),
                  if (!accessibilityOn)
                    TextButton(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        await context.read<PermissionController>().refresh();
                        if (!context.mounted) return;
                        if (!context
                            .read<PermissionController>()
                            .accessibilityEnabled) {
                          messenger.showSnackBar(const SnackBar(
                            content: Text('还没有检测到服务开启。请确认在系统设置里打开了 AppLocker 的开关。'),
                          ));
                        }
                      },
                      child: const Text('已开启？点此重新检测'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            _SectionCard(
              icon: Icons.layers_outlined,
              title: '悬浮窗权限（可选）',
              statusLabel: overlayOn ? '已开启' : '未开启',
              statusOn: overlayOn,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _BulletLine('开启后，拦截层会直接覆盖在被锁定的应用上，拦截更即时'),
                  const _BulletLine('不开启也能拦截，改用备用拦截页，效果相同'),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: () => context
                        .read<PermissionController>()
                        .openOverlaySettings(),
                    icon: Icon(overlayOn ? Icons.check : Icons.open_in_new),
                    label: Text(overlayOn ? '已开启' : '前往系统设置开启'),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),
            Text(
              '在系统设置里撤回权限后，本应用会回到这个页面。',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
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
              Expanded(
                child: Text(title, style: theme.textTheme.titleMedium),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusOn ? scheme.primaryContainer : scheme.surfaceContainerHighest,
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
              color: theme.colorScheme.outline,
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
            width: 18,
            height: 18,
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
