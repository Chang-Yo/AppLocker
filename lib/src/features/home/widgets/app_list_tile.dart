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
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
          ),
          if (current != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                lockRuleStateText(current),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: locked ? scheme.primary : scheme.outline,
                ),
              ),
            ),
        ],
      ),
      trailing: Icon(
        locked
            ? Icons.lock
            : (current != null ? Icons.schedule : Icons.lock_open_outlined),
        color: locked ? scheme.primary : scheme.outline,
      ),
      onTap: () => showLockConfigSheet(
        context,
        app: app,
        existingRule: current,
      ),
    );
  }
}
