import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants.dart';
import '../../state/feedback_controller.dart';
import '../../state/permission_controller.dart';
import '../../state/update_controller.dart';
import '../feedback/feedback_sheet.dart';
import '../hardening/hardening_screen.dart';
import 'update_sheet.dart';

/// 关于页：从底部浮起，不弹居中对话框。
/// 只放一眼能扫完的东西：版本、三项状态、两个外链入口、提交反馈、检查更新；长说明一律不进这里。
/// 屏幕矮（横屏、分屏）时限高九成滚动着看；不限高的话内容会顶到屏幕底边，被手势条压住。
Future<void> showAboutSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheetContext) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.9,
      ),
      child: const SingleChildScrollView(child: AboutSheet()),
    ),
  );
}

class AboutSheet extends StatefulWidget {
  const AboutSheet({super.key});

  @override
  State<AboutSheet> createState() => _AboutSheetState();
}

class _AboutSheetState extends State<AboutSheet> {
  /// 最近一次外链打开失败的原因；显示在面板里（提示条会被这个面板挡住）。
  String? _openError;

  Future<void> _openUrl(String url) async {
    bool ok;
    try {
      ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    setState(() {
      _openError = ok ? null : '无法打开链接，请确认设备上有没有可用的浏览器。';
    });
  }

  /// 三行状态的统一出口：进“加固”页处理，那里有每一项的补救步骤。
  /// 先关掉本面板再推新页面：从加固页返回时直接回到主页。
  void _openHardening(BuildContext context) {
    final navigator = Navigator.of(context);
    navigator.pop();
    navigator.push(
      MaterialPageRoute<void>(builder: (context) => const HardeningScreen()),
    );
  }

  /// 检查更新：结果已经知道（有新版本、正在下载、等授权、下载失败）时，
  /// 直接把更新面板调出来看进度和重试，不要闷头重查一遍网络；
  /// 真的不知道状态时才联网检查，检查完有新版本就弹出更新面板。
  /// 失败原因和“已最新”一样直接显示在这一行上。
  /// （不用屏幕底部的提示条：它会被这个浮层本身挡住。）
  Future<void> _checkForUpdates(BuildContext context) async {
    final update = context.read<UpdateController>();
    // 用户手动检查时，不再同时弹出启动时自动检查留下的提示框。
    update.clearAutoPrompt();
    final stage = update.stage;
    if (stage == UpdateStage.available ||
        stage == UpdateStage.needPermission ||
        stage == UpdateStage.downloading ||
        stage == UpdateStage.downloadFailed) {
      showUpdateSheet(context);
      return;
    }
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
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(
            update.currentVersion.isEmpty
                ? 'Android 13+'
                : '版本 ${update.currentVersion} · Android 13+',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          _StatusRow(
            label: '无障碍服务',
            ok: permissions.accessibilityEnabled,
            okLabel: '已开启',
            notOkLabel: '未开启',
            onTap: () => _openHardening(context),
          ),
          _StatusRow(
            label: '守护服务',
            ok: permissions.guardRunning,
            okLabel: '运行中',
            notOkLabel: '未运行',
            onTap: () => _openHardening(context),
          ),
          _StatusRow(
            label: '电池优化',
            ok: permissions.batteryExempt,
            okLabel: '已关闭',
            notOkLabel: '未关闭',
            onTap: () => _openHardening(context),
          ),
          const Divider(height: 24),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.code),
            title: const Text('GitHub 项目'),
            trailing: Icon(Icons.open_in_new, size: 20, color: scheme.onSurfaceVariant),
            onTap: () => _openUrl(projectUrl),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.volunteer_activism_outlined),
            title: const Text('赞助作者'),
            trailing: Icon(Icons.chevron_right, size: 20, color: scheme.onSurfaceVariant),
            onTap: () => _openUrl(sponsorUrl),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.feedback_outlined),
            title: const Text('提交反馈'),
            subtitle: feedback.hasUnreadReply
                ? Text(
                    '开发者有新回复',
                    style: theme.textTheme.bodySmall
                        ?.copyWith(color: scheme.primary),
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
                Icon(Icons.chevron_right, size: 20, color: scheme.onSurfaceVariant),
              ],
            ),
            onTap: () => showFeedbackSheet(
              context,
              history: feedback.hasUnreadReply,
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.cloud_download_outlined),
            title: const Text('检查更新'),
            // 检查或下载失败时，原因写在这一行下面。
            subtitle: switch (update.stage) {
              UpdateStage.failed => Text(
                  '暂时无法检查更新（${update.message}）',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              UpdateStage.downloadFailed => Text(
                  '下载没有完成（${update.message}）',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              _ => null,
            },
            trailing: _checkTrailing(theme, update),
            // 检查中和安装中不响应点击：检查中状态就画在这一行上，安装中要等
            // 系统的安装界面走完。其余情况要么联网检查，要么直接打开更新面板。
            onTap: update.stage == UpdateStage.checking ||
                    update.stage == UpdateStage.installing
                ? null
                : () => _checkForUpdates(context),
          ),
          const SizedBox(height: 8),
          if (_openError != null) ...[
            Text(
              _openError!,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
            const SizedBox(height: 8),
          ],
          Text(
            '锁定记录只保存在本机、不上传；联网只用于检查更新、反馈和可关闭的匿名统计。',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Align(
            alignment: Alignment.centerLeft,
            // 上下各留 14dp：保证这个链接的可点区域不低于 48dp。
            child: InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: () => showActivityStatsSheet(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  '匿名使用统计',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    decoration: TextDecoration.underline,
                    decorationColor: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// “检查更新”这一行右边显示的东西：检查中是小转圈，下载中是实时百分比，
  /// 已最新是“已最新”，失败是断开的云，其余是箭头。
  Widget _checkTrailing(ThemeData theme, UpdateController update) {
    final outline = theme.colorScheme.onSurfaceVariant;
    switch (update.stage) {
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
      case UpdateStage.downloading:
        final progress = update.progress;
        return Text(
          progress > 0 ? '下载中 ${(progress * 100).round()}%' : '下载中…',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        );
      case UpdateStage.installing:
        return Text(
          '正在安装',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        );
      case UpdateStage.upToDate:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline, size: 20, color: outline),
            const SizedBox(width: 4),
            Text(
              '已最新',
              style: theme.textTheme.bodySmall?.copyWith(color: outline),
            ),
          ],
        );
      case UpdateStage.failed:
      case UpdateStage.downloadFailed:
        return Icon(
          Icons.cloud_off_outlined,
          size: 20,
          color: theme.colorScheme.error,
        );
      default:
        return Icon(Icons.chevron_right, size: 20, color: outline);
    }
  }
}

/// 关于页底部“匿名使用统计”入口打开的小面板：说明收集什么，并提供开关。
/// 和关于面板一样限高九成：屏幕矮时内容会顶到屏幕底边，被手势条压住。
Future<void> showActivityStatsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheetContext) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.9,
      ),
      child: const SingleChildScrollView(child: _ActivityStatsSheet()),
    ),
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
                  style: theme.textTheme.titleMedium,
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
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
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
/// 整行可点，进“加固”页处理；文字与加固页的未就绪措辞保持一致。
class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.label,
    required this.ok,
    required this.okLabel,
    required this.notOkLabel,
    required this.onTap,
  });

  final String label;
  final bool ok;
  final String okLabel;
  final String notOkLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Row(
          children: [
            Icon(
              ok ? Icons.check_circle : Icons.cancel_outlined,
              size: 20,
              color: ok ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
            Text(
              ok ? okLabel : notOkLabel,
              style: theme.textTheme.bodySmall?.copyWith(
                color: ok ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, size: 20, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}
