import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart' show HapticFeedback;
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

  /// 滑动方向驱动的状态卡折叠：列表向下滑收起，向上滑/回到顶部展开。
  bool _statusCollapsed = false;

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

  /// 状态卡的折叠逻辑：向下滑列表（看更深的内容）收起，给列表让位；
  /// 向上滑或回到顶部展开。
  ///
  /// 注意两件事（都是实测踩过的坑）：
  /// - UserScrollNotification 只在方向变化时发一次，起步时 offset 还很小，
  ///   所以不能拿 offset 门槛过滤它；
  /// - direction 跟随手指的物理移动方向：手指上滑（offset 变大、看更深内容）
  ///   报的是 [ScrollDirection.reverse]，和直觉相反。
  ///
  /// 返回 false 让通知继续冒泡，不影响下拉刷新。
  bool _onUserScroll(UserScrollNotification notification) {
    final direction = notification.direction;
    if (direction == ScrollDirection.reverse) {
      if (!_statusCollapsed) setState(() => _statusCollapsed = true);
    } else if (direction == ScrollDirection.forward ||
        notification.metrics.pixels <= 0) {
      if (_statusCollapsed) setState(() => _statusCollapsed = false);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final feedback = context.watch<FeedbackController>();
    final apps = context.watch<AppsController>();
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
            // 刷新进行中给个小转圈：用户知道已经点上了，不会连点。
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 150),
              child: apps.isLoading
                  ? const SizedBox(
                      key: ValueKey('busy'),
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, key: ValueKey('idle')),
            ),
          ),
          IconButton(
            tooltip: feedback.hasUnreadReply ? '反馈有新回复' : '反馈记录',
            onPressed: () => showFeedbackSheet(
              context,
              history: feedback.hasUnreadReply,
            ),
            // 铃铛常驻、用徽标切换未读：图标集合不跳位置（Gmail 的做法）。
            icon: Badge(
              isLabelVisible: feedback.hasUnreadReply,
              smallSize: 8,
              backgroundColor: scheme.primary,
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
          // 列表向下滑时收起状态卡，多给列表一行内容的高度；向上滑立即展开。
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: _StatusHeader(showCard: !_statusCollapsed),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: TextField(
              controller: _searchController,
              onChanged: context.read<AppsController>().setQuery,
              // Google 自家应用（设置、Play）的搜索框：填充胶囊、无边框、无高差。
              style: theme.textTheme.bodyLarge,
              decoration: InputDecoration(
                filled: true,
                fillColor: scheme.surfaceContainerHighest,
                hintText: '搜索应用名称或包名',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide.none,
                ),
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
              ),
            ),
          ),
          const _FilterChipsRow(),
          Expanded(
            child: NotificationListener<UserScrollNotification>(
              onNotification: _onUserScroll,
              child: _AppListView(
                onClearFilters: () {
                  _searchController.clear();
                  context.read<AppsController>().setQuery('');
                  context.read<AppsController>().setOnlyLocked(false);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusHeader extends StatelessWidget {
  const _StatusHeader({required this.showCard});

  /// 列表向下滑时收起状态卡。提示行不参与折叠：守护有缺口属于异常状态，要常驻可见。
  final bool showCard;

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
          if (showCard) ...[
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
                        // 状态摘要变化时淡入淡出，不生硬跳变。
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          transitionBuilder: (child, animation) =>
                              FadeTransition(opacity: animation, child: child),
                          child: Text(
                            key: ValueKey(total),
                            total == 0 ? '还没有设置锁定' : '已为 $total 个应用设置锁定',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(color: scheme.onPrimaryContainer),
                          ),
                        ),
                        const SizedBox(height: 4),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          transitionBuilder: (child, animation) =>
                              FadeTransition(opacity: animation, child: child),
                          child: Text(
                            key: ValueKey('$total-$active'),
                            total == 0
                                ? '点应用右侧的锁图标，设置锁定时间'
                                : (active > 0 ? '正在生效 $active 个' : '当前没有生效中的锁定'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onPrimaryContainer.withValues(
                                alpha: 0.8,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // 提示行与卡片、与搜索框之间都要留出呼吸空间。
            const SizedBox(height: 12),
          ],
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
                final messenger = ScaffoldMessenger.of(context);
                final permissions = context.read<PermissionController>();
                final ok = await permissions.startGuard();
                await permissions.refresh();
                // 重试失败时提示行原地不动，给一次性反馈，避免“点了没反应”的困惑。
                if (!ok) {
                  messenger.showSnackBar(
                    const SnackBar(content: Text('守护服务没能启动，请检查后台限制')),
                  );
                }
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
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// 主界面顶部的一行提示：左边图标，中间一句话，右边一个动作。守护有缺口时才出现。
/// 左右内边距和卡片一致，图标、文字与卡片内容对齐。
/// 行高保持 ≥48dp 的可点区域，文字用 onSurfaceVariant 保证对比度。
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
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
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
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Row(
        children: [
          FilterChip(
            label: const Text('已设置锁定'),
            selected: apps.onlyLocked,
            onSelected: (value) {
              HapticFeedback.selectionClick();
              apps.setOnlyLocked(value);
            },
          ),
          const SizedBox(width: 8),
          FilterChip(
            label: const Text('隐藏系统应用'),
            selected: apps.hideSystemApps,
            onSelected: (value) {
              HapticFeedback.selectionClick();
              apps.setHideSystemApps(value);
            },
          ),
          const Spacer(),
          Text(
            '共 ${visible.length} 个',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _AppListView extends StatelessWidget {
  const _AppListView({required this.onClearFilters});

  /// 清空搜索词和筛选条件（空态里的“清除搜索和筛选”按钮用）。
  final VoidCallback onClearFilters;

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

    // 加载失败且手上没有旧列表：明确报错 + 重试，不能谎报“没有匹配的应用”。
    // 空态也要包在可滚动的容器里，保持“下拉重试”的手势。
    if (apps.error != null && apps.apps.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        children: [
          SizedBox(height: MediaQuery.sizeOf(context).height * 0.22),
          _EmptyState(
            icon: Icons.cloud_off_outlined,
            title: '无法读取应用列表',
            detail: '可能是系统暂时没有响应，下拉或点“重试”再试一次。',
            actionLabel: '重试',
            onAction: () => context.read<AppsController>().reload(),
          ),
        ],
      );
    }

    if (visible.isEmpty) {
      // “已设置锁定”筛选下为空，真实原因是还没有锁定过任何应用，别误导成搜索没结果。
      final filteredByLock =
          apps.onlyLocked && locks.rules.isEmpty;
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        children: [
          SizedBox(height: MediaQuery.sizeOf(context).height * 0.22),
          _EmptyState(
            icon: filteredByLock ? Icons.lock_outline : Icons.search_off,
            title: filteredByLock ? '还没有设置锁定' : '没有匹配的应用',
            detail: filteredByLock
                ? '回到列表，点应用右侧的锁图标设置锁定时间。'
                : '换个关键词，或清空搜索和筛选再看看。',
            actionLabel: filteredByLock ? null : '清除搜索和筛选',
            onAction: onClearFilters,
          ),
        ],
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
        // 手势导航条是全屏画法（edge-to-edge）画进列表底下的，给最后留出它的高度。
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).padding.bottom + 24,
        ),
        itemCount: visible.length,
        itemBuilder: (context, index) {
          final app = visible[index];
          return AppListTile(app: app, rule: locks.ruleFor(app.packageName));
        },
      ),
    );
  }
}

/// 空态：图标 + 一句话 + （可选）一个恢复动作，遵循 M3 的空态结构。
class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.detail,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String detail;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      children: [
        Icon(icon, size: 48, color: scheme.onSurfaceVariant),
        const SizedBox(height: 12),
        Text(
          title,
          style: theme.textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          detail,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
        if (actionLabel != null) ...[
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: onAction,
            child: Text(actionLabel!),
          ),
        ],
      ],
    );
  }
}
