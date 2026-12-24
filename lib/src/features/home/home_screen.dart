import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants.dart';
import '../../state/apps_controller.dart';
import '../../state/feedback_controller.dart';
import '../../state/lock_controller.dart';
import '../../state/permission_controller.dart';
import '../about/about_sheet.dart';
import '../feedback/feedback_sheet.dart';
import '../hardening/hardening_screen.dart';
import 'widgets/app_list_tile.dart';

/// 主界面：已锁状态概览 + 搜索/过滤 + 应用列表。
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppsController>().listenToPackageEvents();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await context.read<AppsController>().reload();
    if (!mounted) return;
    await context.read<LockController>().reload();
    if (!mounted) return;
    unawaited(context.read<FeedbackController>().refreshStatus());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final feedback = context.watch<FeedbackController>();
    return Scaffold(
      appBar: AppBar(
        title: const Text(appName),
        actions: [
          IconButton(
            tooltip: '加固',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (context) => const HardeningScreen(),
              ),
            ),
            icon: const Icon(Icons.shield_outlined),
          ),
          IconButton(
            tooltip: '刷新',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
          ),
          if (feedback.hasUnreadReply)
            IconButton(
              tooltip: '反馈有新回复',
              onPressed: () => showFeedbackSheet(context, history: true),
              icon: Badge(
                smallSize: 8,
                backgroundColor: theme.colorScheme.primary,
                child: const Icon(Icons.notifications_outlined),
              ),
            ),
          IconButton(
            tooltip: '关于',
            onPressed: () => showAboutSheet(context),
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: Column(
        children: [
          const _StatusHeader(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: TextField(
              controller: _searchController,
              onChanged: context.read<AppsController>().setQuery,
              decoration: InputDecoration(
                hintText: '搜索应用名称或包名',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: ListenableBuilder(
                  listenable: _searchController,
                  builder: (context, _) => _searchController.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: '清空',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _searchController.clear();
                            context.read<AppsController>().setQuery('');
                          },
                        ),
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
            ),
          ),
          const _FilterChipsRow(),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          const Expanded(child: _AppListView()),
        ],
      ),
    );
  }
}

class _StatusHeader extends StatelessWidget {
  const _StatusHeader();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locks = context.watch<LockController>();
    final permissions = context.watch<PermissionController>();

    final total = locks.rules.length;
    final active = locks.activeLockCountAt(DateTime.now());

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(Icons.lock_outline, color: scheme.onPrimaryContainer),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        total == 0 ? '还没有锁定任何应用' : '已锁定 $total 个应用',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: scheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        total == 0
                            ? '点应用右侧的锁图标，设置锁定时间'
                            : (active > 0 ? '正在生效 $active 个' : '当前没有生效中的锁定'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onPrimaryContainer.withValues(
                            alpha: 0.8,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // 提示行与卡片、与搜索框之间都要留出呼吸空间（对齐 iOS 的宽松节奏）。
          const SizedBox(height: 10),
          // 深度模式下锁定由系统执行；无障碍断了也要提醒，但不要说成“锁定失效”。
          if (!permissions.accessibilityConnected && permissions.deviceOwner)
            _HintRow(
              icon: Icons.accessibility_new,
              text: permissions.accessibilityConfigured
                  ? '无障碍服务未连接，深度模式仍在生效'
                  : '无障碍服务未开启，深度模式仍在生效',
              action: '去恢复',
              onTap: () => context
                  .read<PermissionController>()
                  .openAccessibilitySettings(),
            ),
          if (!permissions.guardRunning)
            _HintRow(
              icon: Icons.shield_moon_outlined,
              text: permissions.guardStartError == null
                  ? '守护服务未运行'
                  : '守护服务启动失败',
              action: '重试',
              onTap: () async {
                final permissions = context.read<PermissionController>();
                await permissions.startGuard();
                await permissions.refresh();
              },
            ),
          if (!permissions.batteryExempt)
            _HintRow(
              icon: Icons.battery_saver_outlined,
              text: '电池优化未关闭',
              action: '去关闭',
              onTap: () async {
                final permissions = context.read<PermissionController>();
                await permissions.requestBatteryExemption();
                await permissions.refresh();
              },
            ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

/// 主界面顶部的一行提示：左边图标，中间一句话，右边一个动作。守护有缺口时才出现。
/// 左右内边距和卡片一致，图标、文字与卡片内容对齐。
class _HintRow extends StatelessWidget {
  const _HintRow({
    required this.icon,
    required this.text,
    required this.action,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
        child: Row(
          children: [
            Icon(icon, size: 18, color: scheme.outline),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.outline,
                ),
              ),
            ),
            Text(
              action,
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChipsRow extends StatelessWidget {
  const _FilterChipsRow();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final apps = context.watch<AppsController>();
    final locks = context.watch<LockController>();
    final visible = apps.visibleApps(
      isLocked: (packageName) => locks.ruleFor(packageName) != null,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        children: [
          FilterChip(
            label: const Text('已锁定'),
            selected: apps.onlyLocked,
            onSelected: apps.setOnlyLocked,
          ),
          const SizedBox(width: 8),
          FilterChip(
            label: const Text('隐藏系统应用'),
            selected: apps.hideSystemApps,
            onSelected: apps.setHideSystemApps,
          ),
          const Spacer(),
          Text(
            '共 ${visible.length} 个',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ],
      ),
    );
  }
}

class _AppListView extends StatelessWidget {
  const _AppListView();

  @override
  Widget build(BuildContext context) {
    final apps = context.watch<AppsController>();
    final locks = context.watch<LockController>();
    final visible = apps.visibleApps(
      isLocked: (packageName) => locks.ruleFor(packageName) != null,
    );

    if (apps.isLoading && visible.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (visible.isEmpty) {
      return Center(
        child: Text(
          apps.isLoading ? '正在读取应用列表…' : '没有匹配的应用',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.outline),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        await context.read<AppsController>().reload();
        if (!context.mounted) return;
        await context.read<LockController>().reload();
      },
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: visible.length,
        itemBuilder: (context, index) {
          final app = visible[index];
          return AppListTile(app: app, rule: locks.ruleFor(app.packageName));
        },
      ),
    );
  }
}
