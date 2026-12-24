import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/update_controller.dart';
import 'update_notes.dart';

/// 发现新版本时从底部浮起的面板：用户确认 → 下载 → 交给系统安装器。
Future<void> showUpdateSheet(BuildContext context) {
  context.read<UpdateController>().setUpdateSheetVisible(true);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => const SingleChildScrollView(child: UpdateSheet()),
  );
}

/// 自动检查发现新版本时弹出的提示框。返回 true 表示用户选择立即更新。
Future<bool> showUpdatePrompt(BuildContext context) async {
  final update = context.read<UpdateController>();
  final info = update.update;
  if (info == null) return false;
  return await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      return AlertDialog(
        icon: Icon(Icons.system_update, color: theme.colorScheme.primary),
        title: Text('发现新版本 ${info.version}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (update.currentVersion.isNotEmpty) ...[
                Text(
                  '当前版本 ${update.currentVersion}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (info.notes.isNotEmpty) ...[
                UpdateNotes(info.notes),
                const SizedBox(height: 12),
              ],
              Text(
                '下载完成后会自动打开系统安装器，安装时仍需在系统界面确认。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('以后再说'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('下载更新'),
          ),
        ],
      );
    },
  ) ??
      false;
}

class UpdateSheet extends StatefulWidget {
  const UpdateSheet({super.key});

  @override
  State<UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<UpdateSheet> with WidgetsBindingObserver {
  late final UpdateController _update = context.read<UpdateController>();

  @override
  void initState() {
    super.initState();
    _update.addListener(_onChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _update.removeListener(_onChanged);
    _update.onUpdateSheetClosed();
    super.dispose();
  }

  /// 系统安装器一旦被调起，这个面板就没有用了：关掉它，别留在安装器后面。
  void _onChanged() {
    if (_update.stage == UpdateStage.installing && mounted) {
      Navigator.of(context).pop();
    }
  }

  /// 从“安装未知应用”的设置页回来时，接着上次的进度走。
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _update.onResume();
  }

  /// “以后再说”：记录同一版本 6 小时内不再自动提示，然后关掉面板。
  Future<void> _snoozeAndClose() async {
    await _update.snoozeAutoPrompt();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final update = context.watch<UpdateController>();
    final stage = update.stage;
    // 下载中禁止拖拽/返回关闭：面板一关，下载就脱离了界面，
    // 完成时系统安装器会在没有面板的情况下凭空弹出。
    return PopScope(
      canPop: stage != UpdateStage.downloading,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(stage: stage, update: update),
            const SizedBox(height: 12),
            // 阶段切换（可更新→下载中→失败）平滑过渡，面板高度不猛跳。
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeInOut,
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: KeyedSubtree(
                  key: ValueKey(stage),
                  child: _stageContent(theme, update, stage),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stageContent(
    ThemeData theme,
    UpdateController update,
    UpdateStage stage,
  ) {
    if (stage == UpdateStage.downloading) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            // 拿不到文件总大小时用不确定进度条：固定的 0% 看起来像卡死。
            child: LinearProgressIndicator(
              value: update.progress > 0 ? update.progress : null,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            update.progress > 0
                ? '${(update.progress * 100).round()}%'
                : '正在下载…',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton(
            onPressed: _update.cancelDownload,
            child: const Text('取消'),
          ),
        ],
      );
    }
    if (stage == UpdateStage.downloadFailed) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            update.message,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('关闭'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _update.retryDownload,
                  child: const Text('重试'),
                ),
              ),
            ],
          ),
        ],
      );
    }
    if (stage == UpdateStage.needPermission) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '安装前，需要在系统设置里允许 AppLocker 安装应用。',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _snoozeAndClose,
                  child: const Text('以后再说'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _update.openInstallPermissionSettings,
                  child: const Text('去允许'),
                ),
              ),
            ],
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (update.update?.notes.isNotEmpty ?? false) ...[
          UpdateNotes(update.update!.notes),
          const SizedBox(height: 8),
        ],
        Text(
          '安装期间 AppLocker 会重启，拦截会短暂中断；更新完成后自动恢复。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _snoozeAndClose,
                child: const Text('以后再说'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: _update.startUpdate,
                child: const Text('更新'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 面板顶上的图标和标题，随阶段变化。
class _Header extends StatelessWidget {
  const _Header({required this.stage, required this.update});

  final UpdateStage stage;
  final UpdateController update;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final (IconData icon, String title, String? subtitle) = switch (stage) {
      UpdateStage.downloading => (
        Icons.cloud_download_outlined,
        '正在下载…',
        null,
      ),
      UpdateStage.downloadFailed => (
        Icons.cloud_off_outlined,
        '下载没有完成',
        null,
      ),
      UpdateStage.needPermission => (
        Icons.install_mobile_outlined,
        '需要你的允许',
        null,
      ),
      _ => (
        Icons.system_update,
        '发现新版本 ${update.update?.version ?? ''}',
        update.currentVersion.isEmpty
            ? null
            : '当前版本 ${update.currentVersion}',
      ),
    };
    return Row(
      children: [
        // 图标随阶段淡入淡出，不做单帧跳变。
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween(begin: 0.8, end: 1.0).animate(animation),
              child: child,
            ),
          ),
          child: Icon(icon, key: ValueKey(stage), color: scheme.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleMedium),
              if (subtitle != null)
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
