import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../data/feedback_api.dart';
import '../../data/feedback_models.dart';
import '../../state/feedback_controller.dart';

/// 打开反馈面板。默认是写反馈；[history] 为 true 时直接显示反馈记录（点铃铛进来）。
Future<void> showFeedbackSheet(BuildContext context, {bool history = false}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => FeedbackSheet(initialHistory: history),
  );
}

class FeedbackSheet extends StatefulWidget {
  const FeedbackSheet({super.key, this.initialHistory = false});

  final bool initialHistory;

  @override
  State<FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<FeedbackSheet> {
  final TextEditingController _contentController = TextEditingController();
  final TextEditingController _contactController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  final List<FeedbackDraftImage> _images = [];

  FeedbackType _type = FeedbackType.bug;
  bool _history = false;
  bool _submitting = false;
  bool _picking = false;
  String _formError = '';
  String _imageError = '';
  int? _submittedId;

  @override
  void initState() {
    super.initState();
    _history = widget.initialHistory;
    if (_history) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(context.read<FeedbackController>().refreshStatus());
      });
    }
  }

  @override
  void dispose() {
    _contentController.dispose();
    _contactController.dispose();
    super.dispose();
  }

  void _switchView(bool history) {
    if (_submitting) return;
    setState(() {
      _history = history;
      _formError = '';
      _imageError = '';
      if (!history) _submittedId = null;
    });
    if (history) {
      final controller = context.read<FeedbackController>();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(controller.refreshStatus());
      });
    }
  }

  Future<void> _pickImages() async {
    if (_picking || _submitting || _images.length >= 3) return;
    setState(() {
      _picking = true;
      _imageError = '';
    });
    try {
      final remaining = 3 - _images.length;
      final picked = await _picker.pickMultiImage(
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
        limit: remaining,
      );
      final added = <FeedbackDraftImage>[];
      var message = '';
      for (final file in picked) {
        if (_images.length + added.length >= 3) {
          message = '最多添加 3 张截图。';
          break;
        }
        final bytes = await file.readAsBytes();
        final mimeType = detectImageMimeType(bytes);
        if (mimeType == null) {
          message = '截图格式不支持，请选择 JPG、PNG 或 WebP 图片。';
          continue;
        }
        if (bytes.length > 1.5 * 1024 * 1024) {
          message = '单张截图不能超过 1.5 MB。';
          continue;
        }
        added.add(FeedbackDraftImage(bytes: bytes, mimeType: mimeType, name: file.name));
      }
      if (!mounted) return;
      setState(() {
        _images.addAll(added);
        if (message.isNotEmpty) _imageError = message;
      });
    } catch (_) {
      if (mounted) setState(() => _imageError = '没能读取截图，请重试。');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _submit() async {
    if (_submitting || _picking) return;
    final content = _contentController.text.trim();
    if (content.isEmpty) {
      setState(() => _formError = '请填写反馈内容。');
      return;
    }
    setState(() {
      _submitting = true;
      _formError = '';
    });
    try {
      final id = await context.read<FeedbackController>().submit(
            type: _type,
            content: content,
            contact: _contactController.text,
            images: List.of(_images),
          );
      if (!mounted) return;
      _contentController.clear();
      _contactController.clear();
      setState(() {
        _images.clear();
        _imageError = '';
        _submittedId = id;
        _history = true;
        _submitting = false;
      });
    } on FeedbackException catch (error) {
      if (mounted) {
        setState(() {
          _formError = error.message;
          _submitting = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _formError = '提交失败，请稍后重试。';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final feedback = context.watch<FeedbackController>();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.92),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              history: _history,
              busy: _submitting,
              feedback: feedback,
              onHistory: () => _switchView(true),
              onCompose: () => _switchView(false),
              onRefresh: () => unawaited(feedback.refreshStatus()),
            ),
            Flexible(
              child: _history
                  ? _buildHistory(context, feedback)
                  : _buildCompose(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompose(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final busy = _submitting;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('反馈类型', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          _TypeSelector(
            value: _type,
            enabled: !busy,
            onChanged: (type) => setState(() => _type = type),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _contentController,
            enabled: !busy,
            maxLength: 2000,
            minLines: 4,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: _inputDecoration(
              label: '反馈内容',
              hint: '请描述遇到的问题或建议…',
              alignLabel: true,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text('截图', style: theme.textTheme.labelLarge),
              const SizedBox(width: 8),
              Text(
                '最多 3 张',
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
              ),
              const Spacer(),
              if (_picking)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (var i = 0; i < _images.length; i++)
                _ImageThumb(
                  image: _images[i],
                  onRemove: busy || _picking
                      ? null
                      : () => setState(() => _images.removeAt(i)),
                ),
              if (_images.length < 3)
                _AddImageTile(
                  busy: busy || _picking,
                  onTap: _pickImages,
                ),
            ],
          ),
          if (_imageError.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _imageError,
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _contactController,
            enabled: !busy,
            maxLength: 100,
            keyboardType: TextInputType.emailAddress,
            decoration: _inputDecoration(
              label: '联系方式（选填）',
              hint: '邮箱或其他联系方式',
            ).copyWith(counterText: ''),
          ),
          const SizedBox(height: 8),
          Text(
            '提交时会附带 AppLocker 版本和 Android 版本。截图仅用于排查问题，保留 60 天，请遮挡隐私信息。',
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline, height: 1.5),
          ),
          if (_formError.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _formError,
                style: theme.textTheme.bodyMedium?.copyWith(color: scheme.error),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: busy ? null : () => Navigator.of(context).pop(),
                child: const Text('取消'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: busy || _picking ? null : _submit,
                icon: busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send_rounded, size: 18),
                label: Text(busy ? '提交中…' : '提交'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHistory(BuildContext context, FeedbackController feedback) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final records = feedback.records;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        if (_submittedId != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(Icons.check_circle_outline, size: 20, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '反馈 #$_submittedId 已提交，开发者回复会显示在这里。',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
          ),
        if (feedback.lastError.isNotEmpty && records.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 4),
            child: Text(
              '暂时无法刷新回复：${feedback.lastError}',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          ),
        if (!feedback.loaded)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 40),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (records.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 56, horizontal: 24),
            child: Column(
              children: [
                Icon(Icons.history, size: 40, color: scheme.outline),
                const SizedBox(height: 12),
                Text(
                  '还没有提交过反馈',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  '提交后可以在这里看到处理状态和开发者回复。',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
                ),
              ],
            ),
          )
        else
          for (final record in records)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _FeedbackRecordCard(
                key: ValueKey<int>(record.id),
                record: record,
              ),
            ),
      ],
    );
  }
}

/// 三选一的分段控件：浅色轨道 + 在选中项下面滑动的白色滑块（参考 Dela 的分段控件）。
class _TypeSelector extends StatelessWidget {
  const _TypeSelector({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final FeedbackType value;
  final bool enabled;
  final ValueChanged<FeedbackType> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final track = scheme.surfaceContainerHighest.withValues(alpha: dark ? 0.5 : 0.6);
    final indicator = dark ? scheme.surfaceContainerHigh : scheme.surface;
    return SizedBox(
      height: 44,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const padding = 3.0;
          final segmentWidth = (constraints.maxWidth - padding * 2) / FeedbackType.values.length;
          return Container(
            padding: const EdgeInsets.all(padding),
            decoration: BoxDecoration(
              color: track,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: value.index * segmentWidth,
                  top: 0,
                  bottom: 0,
                  width: segmentWidth,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: indicator,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.5),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: dark ? 0.28 : 0.07),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (final type in FeedbackType.values)
                      Expanded(
                        child: _TypeSegment(
                          type: type,
                          selected: value == type,
                          enabled: enabled,
                          onTap: () => onChanged(type),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _TypeSegment extends StatelessWidget {
  const _TypeSegment({
    required this.type,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final FeedbackType type;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final foreground = selected ? scheme.onSurface : scheme.outline;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? onTap : null,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_typeIcon(type), size: 17, color: foreground),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      type.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontSize: 13,
                        color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
                        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.history,
    required this.busy,
    required this.feedback,
    required this.onHistory,
    required this.onCompose,
    required this.onRefresh,
  });

  final bool history;
  final bool busy;
  final FeedbackController feedback;
  final VoidCallback onHistory;
  final VoidCallback onCompose;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 8, 4),
      child: Row(
        children: [
          Icon(history ? Icons.history : Icons.feedback_outlined, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              history ? '反馈记录' : '提交反馈',
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          if (history) ...[
            IconButton(
              tooltip: '刷新',
              onPressed: busy || feedback.checking ? null : onRefresh,
              icon: feedback.checking
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
            TextButton(
              onPressed: busy ? null : onCompose,
              child: const Text('写反馈'),
            ),
          ] else
            TextButton.icon(
              onPressed: busy ? null : onHistory,
              icon: Badge(
                isLabelVisible: feedback.hasUnreadReply,
                smallSize: 8,
                backgroundColor: scheme.primary,
                child: const Icon(Icons.history, size: 18),
              ),
              label: const Text('记录'),
            ),
          IconButton(
            tooltip: '关闭',
            onPressed: busy ? null : () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

class _ImageThumb extends StatelessWidget {
  const _ImageThumb({required this.image, required this.onRemove});

  final FeedbackDraftImage image;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 76,
      height: 76,
      child: Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              image.bytes,
              width: 76,
              height: 76,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                width: 76,
                height: 76,
                color: scheme.surfaceContainerHighest,
                alignment: Alignment.center,
                child: Icon(Icons.broken_image_outlined, color: scheme.outline),
              ),
            ),
          ),
          if (onRemove != null)
            Positioned(
              top: 4,
              right: 4,
              child: Material(
                color: scheme.surface.withValues(alpha: 0.92),
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onRemove,
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(Icons.close, size: 15, color: scheme.onSurfaceVariant),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AddImageTile extends StatelessWidget {
  const _AddImageTile({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SizedBox(
      width: 76,
      height: 76,
      child: OutlinedButton(
        onPressed: busy ? null : onTap,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(76, 76),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          side: BorderSide(color: scheme.outlineVariant),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_photo_alternate_outlined, size: 22, color: scheme.primary),
            const SizedBox(height: 2),
            Text(
              '添加截图',
              style: theme.textTheme.labelSmall?.copyWith(color: scheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedbackRecordCard extends StatefulWidget {
  const _FeedbackRecordCard({super.key, required this.record});

  final FeedbackRecord record;

  @override
  State<_FeedbackRecordCard> createState() => _FeedbackRecordCardState();
}

class _FeedbackRecordCardState extends State<_FeedbackRecordCard> {
  bool _expanded = false;

  void _toggle() {
    setState(() => _expanded = !_expanded);
    if (_expanded && widget.record.hasUnreadReply) {
      unawaited(context.read<FeedbackController>().markReplyRead(widget.record.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final record = widget.record;
    final unread = record.hasUnreadReply;
    final meta = [
      record.type.label,
      _formatTime(record.createdAt),
      if (record.images > 0) '${record.images} 张截图',
    ].join(' · ');
    return Semantics(
      button: true,
      expanded: _expanded,
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: unread ? scheme.primary : scheme.outlineVariant,
            width: unread ? 1.2 : 1,
          ),
        ),
        child: InkWell(
          onTap: _toggle,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                '#${record.id}',
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(width: 10),
                              _StatusBadge(status: record.status),
                            ],
                          ),
                          const SizedBox(height: 7),
                          Text(
                            meta,
                            style: theme.textTheme.bodySmall?.copyWith(color: scheme.outline),
                          ),
                          if (record.hasReply) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Icon(
                                  Icons.chat_bubble_outline,
                                  size: 15,
                                  color: unread ? scheme.primary : scheme.outline,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    unread ? '开发者有新回复' : '开发者已回复',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: unread ? scheme.primary : scheme.outline,
                                      fontWeight: unread ? FontWeight.w600 : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Icon(
                        _expanded ? Icons.expand_less : Icons.expand_more,
                        color: scheme.outline,
                      ),
                    ),
                  ],
                ),
                if (_expanded) ...[
                  const SizedBox(height: 16),
                  Text(
                    record.content,
                    style: theme.textTheme.bodyMedium?.copyWith(height: 1.65),
                  ),
                  if (record.hasReply) ...[
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.reply, size: 16, color: scheme.primary),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '开发者回复',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  _formatTime(record.replyUpdatedAt),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.end,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.outline,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            record.reply,
                            style: theme.textTheme.bodyMedium?.copyWith(height: 1.65),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final FeedbackStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = switch (status) {
      FeedbackStatus.pending => scheme.onSurfaceVariant,
      FeedbackStatus.processing => scheme.primary,
      FeedbackStatus.resolved =>
        theme.brightness == Brightness.dark ? const Color(0xFF81C995) : const Color(0xFF188038),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        status.label,
        style: theme.textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

InputDecoration _inputDecoration({
  required String label,
  String? hint,
  bool alignLabel = false,
}) {
  return InputDecoration(
    labelText: label,
    hintText: hint,
    alignLabelWithHint: alignLabel,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
  );
}

IconData _typeIcon(FeedbackType type) {
  return switch (type) {
    FeedbackType.bug => Icons.bug_report_outlined,
    FeedbackType.suggestion => Icons.lightbulb_outline,
    FeedbackType.other => Icons.chat_bubble_outline,
  };
}

String _formatTime(int millis) {
  if (millis <= 0) return '';
  final time = DateTime.fromMillisecondsSinceEpoch(millis);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} ${two(time.hour)}:${two(time.minute)}';
}
