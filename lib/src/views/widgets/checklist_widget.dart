import 'package:flutter/material.dart';

/// Card interativo de Checklist Colaborativo P2P sincronizado em tempo real.
class ChecklistWidget extends StatelessWidget {
  const ChecklistWidget({
    super.key,
    required this.title,
    required this.items,
    required this.doneMap,
    required this.currentUserId,
    required this.resolveAuthorName,
    required this.onToggleItem,
    this.isLocal = false,
  });

  final String title;
  final List<String> items;
  final Map<String, List<String>> doneMap;
  final String currentUserId;
  final String Function(String userId) resolveAuthorName;
  final void Function(int index, bool nextChecked) onToggleItem;
  final bool isLocal;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final total = items.length;
    int completed = 0;
    for (int i = 0; i < total; i++) {
      if ((doneMap['$i'] ?? const []).isNotEmpty) {
        completed++;
      }
    }
    final progress = total == 0 ? 0.0 : (completed / total);
    final allDone = total > 0 && completed == total;

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 245, maxWidth: 370),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: (allDone ? const Color(0xFF00DC82) : colors.primary)
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  allDone
                      ? Icons.task_alt_rounded
                      : Icons.checklist_rtl_rounded,
                  size: 16,
                  color: allDone ? const Color(0xFF00DC82) : colors.primary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        letterSpacing: -0.2,
                        color: colors.onSurface,
                      ),
                    ),
                    Text(
                      allDone
                          ? 'Todas as $total tarefas concluídas!'
                          : '$completed de $total concluídas • Sincronizado P2P',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: allDone
                            ? const Color(0xFF00DC82)
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: (allDone ? const Color(0xFF00DC82) : colors.primary)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${(progress * 100).round()}%',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: allDone ? const Color(0xFF00DC82) : colors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress),
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              builder: (context, val, _) => LinearProgressIndicator(
                value: val,
                minHeight: 5.5,
                backgroundColor:
                    colors.surfaceContainerHighest.withValues(alpha: 0.55),
                valueColor: AlwaysStoppedAnimation<Color>(
                  allDone ? const Color(0xFF00DC82) : colors.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          for (int i = 0; i < items.length; i++) ...[
            _buildItemRow(context, i, items[i], colors, isDark),
            if (i + 1 < items.length) const SizedBox(height: 5),
          ],
        ],
      ),
    );
  }

  Widget _buildItemRow(
    BuildContext context,
    int index,
    String label,
    ColorScheme colors,
    bool isDark,
  ) {
    final completers = doneMap['$index'] ?? const [];
    final isDone = completers.isNotEmpty;
    final lastActor = isDone ? completers.last : null;
    final actorLabel = lastActor == null
        ? null
        : (lastActor == currentUserId ? 'Você' : resolveAuthorName(lastActor));

    return Material(
      color: isDone
          ? colors.primary.withValues(alpha: isDark ? 0.12 : 0.08)
          : colors.surfaceContainerHighest.withValues(alpha: isDark ? 0.35 : 0.45),
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: () => onToggleItem(index, !isDone),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: isDone
                  ? colors.primary.withValues(alpha: 0.35)
                  : colors.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 19,
                height: 19,
                decoration: BoxDecoration(
                  color: isDone ? colors.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: isDone ? colors.primary : colors.outlineVariant,
                    width: 1.6,
                  ),
                ),
                alignment: Alignment.center,
                child: isDone
                    ? Icon(
                        Icons.check_rounded,
                        size: 13,
                        color: colors.onPrimary,
                      )
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.8,
                    fontWeight: isDone ? FontWeight.w500 : FontWeight.w600,
                    decoration: isDone ? TextDecoration.lineThrough : null,
                    decorationColor: colors.onSurfaceVariant,
                    color: isDone
                        ? colors.onSurfaceVariant.withValues(alpha: 0.8)
                        : colors.onSurface,
                  ),
                ),
              ),
              if (actorLabel != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    actorLabel,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Diálogo para criar um novo Checklist Colaborativo P2P com até 10 itens.
Future<({String title, List<String> items})?> showCreateChecklistDialog(
  BuildContext context,
) async {
  final titleCtrl = TextEditingController();
  final itemCtrls = [
    TextEditingController(),
    TextEditingController(),
    TextEditingController(),
  ];
  final formKey = GlobalKey<FormState>();

  final result = await showDialog<({String title, List<String> items})>(
    context: context,
    builder: (dialogCtx) => StatefulBuilder(
      builder: (context, setDialogState) {
        final colors = Theme.of(context).colorScheme;
        return AlertDialog(
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.checklist_rtl_rounded,
                  color: colors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Novo Checklist Colaborativo P2P',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 430,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Todos os participantes conectados podem marcar e acompanhar o progresso das tarefas ao vivo pelo canal criptografado.',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: titleCtrl,
                      autofocus: true,
                      maxLength: 60,
                      decoration: const InputDecoration(
                        labelText: 'Título da lista (ex: Deploy Sprint P2P)',
                        prefixIcon: Icon(Icons.title_rounded),
                        counterText: '',
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Informe um título para a lista.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    for (int i = 0; i < itemCtrls.length; i++) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: itemCtrls[i],
                                maxLength: 90,
                                decoration: InputDecoration(
                                  labelText: 'Tarefa ${i + 1}${i == 0 ? ' (obrigatória)' : ''}',
                                  isDense: true,
                                  counterText: '',
                                  prefixIcon: const Icon(
                                    Icons.check_box_outline_blank_rounded,
                                    size: 18,
                                  ),
                                ),
                                validator: i == 0
                                    ? (v) => (v == null || v.trim().isEmpty)
                                        ? 'Adicione pelo menos uma tarefa.'
                                        : null
                                    : null,
                              ),
                            ),
                            if (itemCtrls.length > 2) ...[
                              const SizedBox(width: 6),
                              IconButton(
                                tooltip: 'Remover item',
                                icon: const Icon(Icons.remove_circle_outline_rounded, size: 19),
                                onPressed: () {
                                  setDialogState(() {
                                    final removed = itemCtrls.removeAt(i);
                                    removed.dispose();
                                  });
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (itemCtrls.length < 10)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () {
                            setDialogState(() {
                              itemCtrls.add(TextEditingController());
                            });
                          },
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Adicionar mais uma tarefa'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancelar'),
            ),
            FilledButton.icon(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                final items = itemCtrls
                    .map((c) => c.text.trim())
                    .where((t) => t.isNotEmpty)
                    .toList();
                if (items.isEmpty) return;
                Navigator.pop(
                  dialogCtx,
                  (title: titleCtrl.text.trim(), items: items),
                );
              },
              icon: const Icon(Icons.send_rounded, size: 16),
              label: const Text('Publicar Checklist'),
            ),
          ],
        );
      },
    ),
  );

  titleCtrl.dispose();
  for (final c in itemCtrls) {
    c.dispose();
  }
  return result;
}
