import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

/// 过滤更新说明里的链接，只保留文字和贡献者。
///
/// GitHub Release 的说明里经常带 PR 和提交链接（例如 “by @user in https://...”），
/// 在手机的更新提示框里既占地方又容易误触，所以显示前统一去掉：
/// Markdown 链接保留显示文字，裸 URL、HTML 链接和只剩“Full Changelog:”的行直接删除。
String stripUpdateNoteLinks(String notes) {
  var text = notes.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  // 图片整体去掉；Markdown 链接只保留显示文字。
  text = text.replaceAll(RegExp(r'!\[[^\]]*\]\([^)]*\)'), '');
  text = text.replaceAllMapped(
    RegExp(r'\[([^\]]*)\]\([^)]*\)'),
    (match) => match[1] ?? '',
  );
  // 引用式链接：去掉定义行，引用处只保留显示文字。
  text = text.replaceAll(
    RegExp(r'^\s*\[[^\]]+\]:\s*\S+.*$', multiLine: true),
    '',
  );
  text = text.replaceAllMapped(
    RegExp(r'\[([^\]]+)\]\[[^\]]*\]'),
    (match) => match[1] ?? '',
  );
  // HTML 链接只保留标签里的文字。
  text = text.replaceAllMapped(
    RegExp(r'<a\b[^>]*>(.*?)</a>', caseSensitive: false, dotAll: true),
    (match) => match[1] ?? '',
  );
  // 自动链接和裸 URL。
  text = text.replaceAll(
    RegExp(r'<https?://[^>\s]+>', caseSensitive: false),
    '',
  );
  text = text.replaceAll(
    RegExp(r'https?://[^\s<>()\[\]]+', caseSensitive: false),
    '',
  );
  text = text.replaceAll(
    RegExp(r'www\.[^\s<>()\[\]]+', caseSensitive: false),
    '',
  );

  final cleaned = <String>[];
  for (final rawLine in text.split('\n')) {
    if (rawLine.trim().isEmpty) {
      cleaned.add('');
      continue;
    }
    final indent = RegExp(r'^[ \t]*').stringMatch(rawLine) ?? '';
    var content = rawLine
        .substring(indent.length)
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .trimRight();
    // GitHub 生成的说明常见 “by @user in <链接>”，去掉链接后把结尾的连接词也去掉。
    content = content.replaceFirst(
      RegExp(r'\s+(?:in|at)\s*$', caseSensitive: false),
      '',
    );

    if (content.trim().isEmpty) continue;
    if (RegExp(r'^(?:[*+-]|\d+\.)\s*$').hasMatch(content.trim())) continue;

    final plain = content.replaceAll(RegExp(r'[*_`~#>]'), '').trim();
    if (RegExp(r'^Full Changelog:?$', caseSensitive: false).hasMatch(plain)) {
      continue;
    }
    cleaned.add('$indent$content');
  }

  final result = <String>[];
  var lastBlank = true;
  for (final line in cleaned) {
    if (line.trim().isEmpty) {
      if (!lastBlank) result.add('');
      lastBlank = true;
    } else {
      result.add(line);
      lastBlank = false;
    }
  }
  while (result.isNotEmpty && result.last.trim().isEmpty) {
    result.removeLast();
  }
  return result.join('\n').trim();
}

/// 更新说明（GitHub Release 的 Markdown）的统一渲染：
/// 标题、列表、加粗、行内代码、引用和链接都按应用主题排版。
/// 链接会在显示前过滤掉，不再可点击。
class UpdateNotes extends StatelessWidget {
  const UpdateNotes(this.notes, {super.key});

  final String notes;

  @override
  Widget build(BuildContext context) {
    final text = stripUpdateNoteLinks(notes).trim();
    if (text.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final body = (theme.textTheme.bodyMedium ?? const TextStyle(fontSize: 14))
        .copyWith(color: scheme.onSurfaceVariant, height: 1.55);
    final heading = theme.textTheme.titleMedium ?? body;
    final styleSheet = MarkdownStyleSheet.fromTheme(theme).copyWith(
      p: body,
      pPadding: EdgeInsets.zero,
      // 兜底：即使还有残留的链接语法，也按普通正文显示，不显示成蓝色可点链接。
      a: body,
      em: body.copyWith(fontStyle: FontStyle.italic),
      strong: body.copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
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
      h3: (theme.textTheme.titleSmall ?? heading).copyWith(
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
      code: (theme.textTheme.bodySmall ?? body).copyWith(
        fontFamily: 'monospace',
        backgroundColor: scheme.surfaceContainerHighest,
      ),
      codeblockPadding: const EdgeInsets.all(12),
      codeblockDecoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      blockquote: body,
      blockquotePadding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 8,
      ),
      blockquoteDecoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: scheme.primary, width: 3)),
      ),
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      tableHead: body.copyWith(
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
      tableBody: body,
      tableHeadAlign: TextAlign.left,
      tablePadding: const EdgeInsets.only(bottom: 8),
      tableBorder: TableBorder.all(color: scheme.outlineVariant),
      // 单元格文字离表格边框线至少 6dp，4dp 会显得文字贴着线。
      tableCellsPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    );

    return Container(
      width: double.infinity,
      // 外壳 16/12：和状态卡等容器的内边距一致，正文不贴着背景和描边。
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: MarkdownBody(data: text, shrinkWrap: true, styleSheet: styleSheet),
    );
  }
}
