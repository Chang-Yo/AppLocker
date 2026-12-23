import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../state/permission_controller.dart';

/// 关于弹窗：版本、权限状态、数据存放说明。
Future<void> showAppAboutDialog(BuildContext context) async {
  final permissions = context.read<PermissionController>();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('关于 $appName'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('版本 $appVersion'),
          const SizedBox(height: 12),
          _StatusRow(label: '无障碍服务', on: permissions.accessibilityEnabled),
          const SizedBox(height: 6),
          _StatusRow(label: '悬浮窗权限', on: permissions.overlayGranted),
          const SizedBox(height: 16),
          const Text(
            '· 锁定记录只保存在本机，按应用包名记录：应用卸载后重装，锁定依然有效。\n'
            '· 解锁方式：在本应用里解除锁定，或等待锁定时段结束。\n'
            '· 只支持 Android 15 及以上。',
            style: TextStyle(height: 1.5),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('关闭'),
        ),
      ],
    ),
  );
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({required this.label, required this.on});

  final String label;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(
          on ? Icons.check_circle : Icons.cancel_outlined,
          size: 18,
          color: on ? scheme.primary : scheme.outline,
        ),
        const SizedBox(width: 6),
        Text('$label：${on ? '已开启' : '未开启'}'),
      ],
    );
  }
}
