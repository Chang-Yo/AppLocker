import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../data/device_app.dart';
import '../../../data/lock_rule.dart';
import 'app_icon.dart';
import 'lock_config_sheet.dart';

/// 应用列表的一行：图标、名称、包名、锁定状态与锁图标。
class AppListTile extends StatelessWidget {
  const AppListTile({super.key, required this.app, required this.rule});

  final DeviceApp app;
  final LockRule? rule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final current = rule;
    final locked = current != null && current.isLockedAt(DateTime.now());

    return ListTile(
      leading: AppIcon(packageName: app.packageName, label: app.label),
      title: Text(app.label, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            app.packageName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (current != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                lockRuleStateText(current),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: locked ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
      // 每一行都放锁图标：状态卡和空态的引导文案都写着“点应用右侧的锁图标”，
      // 行上没有图标时这句话就落空了。状态用图标区分：锁定中实心锁高亮，
      // 已设置未生效是时钟，未锁定是描边锁——扫一眼就知道哪些还没设。
      trailing: Semantics(
        label: locked
            ? '锁定中'
            : (current != null ? '已设置 · 未生效' : '未锁定'),
        child: Icon(
          locked
              ? Icons.lock
              : (current != null ? Icons.schedule : Icons.lock_outlined),
          color: locked ? scheme.primary : scheme.onSurfaceVariant,
        ),
      ),
      onTap: () => showLockConfigSheet(
        context,
        app: app,
        existingRule: current,
      ),
    );
  }
}
