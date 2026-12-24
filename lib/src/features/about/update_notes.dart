import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// 更新说明（GitHub Release 的 Markdown）的统一渲染：
/// 标题、列表、加粗、行内代码、引用和链接都按应用主题排版。
class UpdateNotes extends StatelessWidget {
  const UpdateNotes(this.notes, {super.key});

  final String notes;

  Future<void> _openLink(String? href) async {
    if (href == null || href.isEmpty) return;
    final uri = Uri.tryParse(href);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // 打不开链接不影响看更新说明。
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = notes.trim();
    if (text.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final body = (theme.textTheme.bodyMedium ?? const TextStyle(fontSize: 14))
        .copyWith(color: scheme.onSurfaceVariant, height: 1.55);
    final heading = theme.textTheme.titleMedium ?? body;
    final styleSheet = MarkdownStyleSheet.fromTheme(theme).copyWith(
      p: body,
      pPadding: EdgeInsets.zero,
      a: body.copyWith(
        color: scheme.primary,
        decoration: TextDecoration.underline,
        decorationColor: scheme.primary,
      ),
      em: body.copyWith(fontStyle: FontStyle.italic),
      strong: body.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
      del: body.copyWith(decoration: TextDecoration.lineThrough),
      h1: heading.copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
        height: 1.3,
      ),
      h1Padding: const EdgeInsets.only(top: 2, bottom: 4),
      h2: heading.copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
        height: 1.3,
      ),
      h2Padding: const EdgeInsets.only(top: 4, bottom: 4),
      h3: heading.copyWith(
        fontSize: (heading.fontSize ?? 16) - 1,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
        height: 1.3,
      ),
      h3Padding: const EdgeInsets.only(top: 4, bottom: 2),
      h4: body.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
      h4Padding: const EdgeInsets.only(top: 2, bottom: 2),
      h5: body.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
      h5Padding: const EdgeInsets.only(top: 2, bottom: 2),
      h6: body.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
      h6Padding: const EdgeInsets.only(top: 2, bottom: 2),
      listBullet: body,
      listBulletPadding: const EdgeInsets.only(right: 6),
      listIndent: 18,
      blockSpacing: 6,
      code: body.copyWith(
        fontFamily: 'monospace',
        fontSize: (body.fontSize ?? 14) * 0.9,
        backgroundColor: scheme.surfaceContainerHighest,
      ),
      codeblockPadding: const EdgeInsets.all(10),
      codeblockDecoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      blockquote: body,
      blockquotePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      blockquoteDecoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border(
          left: BorderSide(color: scheme.primary, width: 3),
        ),
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      tableHead: body.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
      tableBody: body,
      tableHeadAlign: TextAlign.left,
      tablePadding: const EdgeInsets.only(bottom: 4),
      tableBorder: TableBorder.all(color: scheme.outlineVariant),
      tableCellsPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: MarkdownBody(
        data: text,
        shrinkWrap: true,
        styleSheet: styleSheet,
        onTapLink: (_, href, _) => _openLink(href),
      ),
    );
  }
}
