import 'package:flutter/material.dart';

/// 锁定操作的二次确认：从底部浮起。
/// 锁定一经确认就不能解除、不能修改，所以提交前必须经过这一步，并把 [notice]（这件事本身）写在面板里。
/// 往下拖、点外面都等于取消。
Future<bool> showConfirmLockSheet(
  BuildContext context, {
  required String appLabel,
  required String summary,
  required String notice,
}) async {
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
                Icons.lock_outline,
                color: Theme.of(sheetContext).colorScheme.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '确认锁定「$appLabel」？',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(summary),
          const SizedBox(height: 4),
          // 这是全应用唯一不可逆的操作，后果提示要用 error 色醒目呈现，不能是淡灰小字。
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 20,
                color: Theme.of(sheetContext).colorScheme.error,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  notice,
                  style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                        color: Theme.of(sheetContext).colorScheme.error,
                      ),
                ),
              ),
            ],
          ),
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
                  child: const Text('确认锁定'),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
  return confirmed ?? false;
}
