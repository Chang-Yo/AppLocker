import 'package:flutter/material.dart';

/// 锁定操作的二次确认弹窗。锁定是敏感操作，提交前必须经过这一步。
Future<bool> showConfirmLockDialog(
  BuildContext context, {
  required String appLabel,
  required String summary,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.lock_outline),
      title: Text('确认锁定「$appLabel」？'),
      content: Text('$summary\n\n锁定生效期间，这个应用将无法被打开。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('确认锁定'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
