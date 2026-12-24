import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants.dart';
import '../../state/feedback_controller.dart';
import '../../state/permission_controller.dart';
import '../../state/update_controller.dart';
import '../feedback/feedback_sheet.dart';
import 'update_sheet.dart';

/// 关于页：从底部浮起，不弹居中对话框。
/// 只放一眼能扫完的东西：版本、三项状态、两个外链入口、提交反馈、检查更新；长说明一律不进这里。
/// 外面套一层可滚动容器：屏幕矮（横屏、分屏）时浮层装不下，至少还能滚着看。
Future<void> showAboutSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (sheetContext) => const SingleChildScrollView(child: AboutSheet()),
  );
}

class AboutSheet extends StatelessWidget {
  const AboutSheet({super.key});

  Future<void> _openUrl(BuildContext context, String url) async {
    // 先取好要用的东西再干活：await 之后这个 context 就不能用了。
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) {
        messenger.showSnackBar(SnackBar(content: Text('无法打开 $url')));
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text('无法打开 $url')));
    }
  }

  /// 检查更新：有新版本就弹出更新面板；失败原因和“已最新”一样直接显示在这一行上。
  /// （不用屏幕底部的提示条：它会被这个浮层本身挡住。）
  Future<void> _checkForUpdates(BuildContext context) async {
    final update = context.read<UpdateController>();
    // 用户手动检查时，不再同时弹出启动时自动检查留下的提示框。
    update.clearAutoPrompt();
    await update.check();
    if (update.stage == UpdateStage.available && context.mounted) {
      showUpdateSheet(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final permissions = context.watch<PermissionController>();
    final update = context.watch<UpdateController>();
    final feedback = context.watch<FeedbackController>();

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            appName,
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            update.currentVersion.isEmpty
                ? 'Android 15+'
                : '版本 ${update.currentVersion} · Android 15+',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
          ),
          const SizedBox(height: 16),
          _StatusRow(
            label: '无障碍服务',
            ok: permissions.accessibilityEnabled,
            okLabel: '已开启',
          ),
          _StatusRow(
            label: '守护服务',
            ok: permissions.guardRunning,
            okLabel: '运行中',
          ),
          _StatusRow(
            label: '电池优化',
            ok: permissions.batteryExempt,
            okLabel: '已关闭',
          ),
          const Divider(height: 24),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: FaIcon(
              FontAwesomeIcons.github,
              color: scheme.primary,
            ),
            title: const Text('GitHub 项目'),
            trailing: Icon(Icons.open_in_new, size: 18, color: scheme.outline),
            onTap: () => _openUrl(context, projectUrl),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.volunteer_activism_outlined,
              color: scheme.primary,
            ),
            title: const Text('赞助作者'),
            trailing: Icon(Icons.chevron_right, size: 18, color: scheme.outline),
            onTap: () => _openUrl(context, sponsorUrl),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.feedback_outlined,
              color: scheme.primary,
            ),
            title: const Text('提交反馈'),
            subtitle: feedback.hasUnreadReply
                ? Text(
                    '开发者有新回复',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                : null,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (feedback.hasUnreadReply) ...[
                  Icon(
                    Icons.notifications_outlined,
                    size: 20,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 4),
                ],
                Icon(Icons.chevron_right, size: 18, color: scheme.outline),
              ],
            ),
            onTap: () => showFeedbackSheet(
              context,
              history: feedback.hasUnreadReply,
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.cloud_download_outlined,
              color: scheme.primary,
            ),
            title: const Text('检查更新'),
            // 检查失败时，原因写在这一行下面。
            subtitle: update.stage == UpdateStage.failed
                ? Text(
                    '暂时无法检查更新（${update.message}）',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  )
                : null,
            trailing: _checkTrailing(theme, update.stage),
            onTap: update.stage == UpdateStage.checking
                ? null
                : () => _checkForUpdates(context),
          ),
          const SizedBox(height: 8),
          Text(
            '锁定记录只保存在本机、不上传；联网只用于检查更新、反馈和可关闭的匿名统计。',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
          ),
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: () => showActivityStatsSheet(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Text(
                  '匿名使用统计',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.outline,
                    decoration: TextDecoration.underline,
                    decorationColor: scheme.outline,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// “检查更新”这一行右边显示的东西：检查中是小转圈，已最新是“已最新”，失败是断开的云，其余是箭头。
  Widget _checkTrailing(ThemeData theme, UpdateStage stage) {
    final outline = theme.colorScheme.outline;
    switch (stage) {
      case UpdateStage.checking:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '检查中…',
              style: theme.textTheme.bodySmall?.copyWith(color: outline),
            ),
            const SizedBox(width: 12),
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ],
        );
      case UpdateStage.upToDate:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline, size: 18, color: outline),
            const SizedBox(width: 4),
            Text(
              '已最新',
              style: theme.textTheme.bodySmall?.copyWith(color: outline),
            ),
          ],
        );
      case UpdateStage.failed:
        return Icon(
          Icons.cloud_off_outlined,
          size: 18,
          color: theme.colorScheme.error,
        );
      default:
        return Icon(Icons.chevron_right, size: 18, color: outline);
    }
  }
}

/// 关于页底部“匿名使用统计”入口打开的小面板：说明收集什么，并提供开关。
Future<void> showActivityStatsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => const _ActivityStatsSheet(),
  );
}

class _ActivityStatsSheet extends StatelessWidget {
  const _ActivityStatsSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final permissions = context.watch<PermissionController>();
    final enabled = permissions.activityStatsEnabled;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.bar_chart_outlined, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '匿名使用统计',
                  style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '每天最多发送两次匿名计数，只包含北京时间的日期、当天随机生成的编号（零点换新），'
            '以及“仍安装并运行”和“当天使用过锁定功能”两个标记。不包含锁定记录、应用列表或设备标识；'
            '服务端只保存编号的哈希，约 180 天后删除。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.55,
            ),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('开启匿名使用统计'),
            subtitle: Text(
              enabled
                  ? '已开启：每天上报一次存活，使用锁定时上报活跃。'
                  : '已关闭：不再发送任何统计请求。',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
            ),
            value: enabled,
            onChanged: (value) =>
                context.read<PermissionController>().setActivityStatsEnabled(value),
          ),
        ],
      ),
    );
  }
}

/// 一行状态：对勾或叉 + 名称，右侧一句话结论。
class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.label,
    required this.ok,
    required this.okLabel,
  });

  final String label;
  final bool ok;
  final String okLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle : Icons.cancel_outlined,
            size: 18,
            color: ok ? scheme.primary : scheme.outline,
          ),
          const SizedBox(width: 10),
          Text(label, style: theme.textTheme.bodyMedium),
          const Spacer(),
          Text(
            ok ? okLabel : '未就绪',
            style: theme.textTheme.bodySmall?.copyWith(
              color: ok ? scheme.primary : scheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}
