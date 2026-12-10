import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Renderizador leve de Markdown e blocos de código com botão de cópia rápida.
/// Suporta ```linguagem\ncódigo``` , `código inline`, **negrito** e *itálico*.
class RichMessageText extends StatelessWidget {
  const RichMessageText({
    super.key,
    required this.text,
    required this.textColor,
  });

  final String text;
  final Color textColor;

  static final RegExp _codeBlockPattern =
      RegExp(r'```([a-zA-Z0-9_+-]*)\n?([\s\S]*?)```');
  static final RegExp _inlinePattern =
      RegExp(r'(`[^`\n]+`|\*\*[^*\n]+\*\*|\*[^*\n]+\*)');

  @override
  Widget build(BuildContext context) {
    if (!text.contains('`') && !text.contains('*')) {
      return SelectableText(
        text,
        style: TextStyle(
          color: textColor,
          height: 1.45,
          fontSize: 14,
        ),
      );
    }

    final matches = _codeBlockPattern.allMatches(text).toList();
    if (matches.isEmpty) {
      return _buildInlineSelectable(context, text);
    }

    final children = <Widget>[];
    int cursor = 0;
    for (final m in matches) {
      if (m.start > cursor) {
        final before = text.substring(cursor, m.start).trim();
        if (before.isNotEmpty) {
          children.add(_buildInlineSelectable(context, before));
          children.add(const SizedBox(height: 8));
        }
      }
      final lang = (m.group(1) ?? '').trim();
      final code = (m.group(2) ?? '').trimRight();
      children.add(_CodeSnippetCard(language: lang, code: code));
      children.add(const SizedBox(height: 6));
      cursor = m.end;
    }
    if (cursor < text.length) {
      final after = text.substring(cursor).trim();
      if (after.isNotEmpty) {
        children.add(_buildInlineSelectable(context, after));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }

  Widget _buildInlineSelectable(BuildContext context, String raw) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final spans = <InlineSpan>[];
    int cursor = 0;

    for (final m in _inlinePattern.allMatches(raw)) {
      if (m.start > cursor) {
        spans.add(TextSpan(text: raw.substring(cursor, m.start)));
      }
      final token = m.group(0)!;
      if (token.startsWith('`') && token.endsWith('`') && token.length >= 2) {
        spans.add(
          TextSpan(
            text: ' ${token.substring(1, token.length - 1)} ',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 12.8,
              fontWeight: FontWeight.w600,
              color: colors.primary,
              backgroundColor: colors.surfaceContainerHighest
                  .withValues(alpha: isDark ? 0.65 : 0.75),
            ),
          ),
        );
      } else if (token.startsWith('**') &&
          token.endsWith('**') &&
          token.length >= 4) {
        spans.add(
          TextSpan(
            text: token.substring(2, token.length - 2),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        );
      } else if (token.startsWith('*') &&
          token.endsWith('*') &&
          token.length >= 2) {
        spans.add(
          TextSpan(
            text: token.substring(1, token.length - 1),
            style: const TextStyle(fontStyle: FontStyle.italic),
          ),
        );
      } else {
        spans.add(TextSpan(text: token));
      }
      cursor = m.end;
    }
    if (cursor < raw.length) {
      spans.add(TextSpan(text: raw.substring(cursor)));
    }

    return SelectableText.rich(
      TextSpan(
        style: TextStyle(
          color: textColor,
          height: 1.45,
          fontSize: 14,
        ),
        children: spans,
      ),
    );
  }
}

class _CodeSnippetCard extends StatefulWidget {
  const _CodeSnippetCard({required this.language, required this.code});

  final String language;
  final String code;

  @override
  State<_CodeSnippetCard> createState() => _CodeSnippetCardState();
}

class _CodeSnippetCardState extends State<_CodeSnippetCard> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Container(
      constraints: const BoxConstraints(minWidth: 210),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0F1A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.terminal_rounded, size: 13, color: colors.primary),
                    const SizedBox(width: 6),
                    Text(
                      widget.language.isEmpty
                          ? 'CÓDIGO'
                          : widget.language.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: _copy,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _copied ? Icons.check_rounded : Icons.copy_rounded,
                          size: 12,
                          color: _copied
                              ? const Color(0xFF00DC82)
                              : Colors.white70,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _copied ? 'Copiado' : 'Copiar',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: _copied
                                ? const Color(0xFF00DC82)
                                : Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(11),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SelectableText(
                widget.code,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12.5,
                  color: Color(0xFFE2E8F0),
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
