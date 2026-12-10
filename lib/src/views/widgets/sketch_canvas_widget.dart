import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';

/// Modelo compacto de traço vetorial normalizado (coordenadas 0..1000).
class VectorStroke {
  const VectorStroke({
    required this.colorHex,
    required this.width,
    required this.points,
  });

  final int colorHex;
  final double width;
  final List<Offset> points; // coordenadas normalizadas 0.0..1.0

  Color get color => Color(colorHex);

  Map<String, dynamic> toMap() {
    final flat = <int>[];
    for (final p in points) {
      flat.add((p.dx.clamp(0.0, 1.0) * 1000).round());
      flat.add((p.dy.clamp(0.0, 1.0) * 1000).round());
    }
    return {
      'c': colorHex,
      'w': double.parse(width.toStringAsFixed(1)),
      'p': flat,
    };
  }

  factory VectorStroke.fromMap(Map<String, dynamic> map) {
    final rawPts = map['p'] as List? ?? const [];
    final pts = <Offset>[];
    for (int i = 0; i + 1 < rawPts.length; i += 2) {
      final nx = ((rawPts[i] as num).toDouble() / 1000.0).clamp(0.0, 1.0);
      final ny = ((rawPts[i + 1] as num).toDouble() / 1000.0).clamp(0.0, 1.0);
      pts.add(Offset(nx, ny));
    }
    return VectorStroke(
      colorHex: (map['c'] as num?)?.toInt() ?? 0xFF00DC82,
      width: ((map['w'] as num?)?.toDouble() ?? 3.5).clamp(1.0, 18.0),
      points: pts,
    );
  }
}

class SketchDocument {
  const SketchDocument({
    required this.strokes,
    this.showGrid = true,
    this.aspectRatio = 1.45,
  });

  final List<VectorStroke> strokes;
  final bool showGrid;
  final double aspectRatio;

  int get totalPoints => strokes.fold<int>(0, (acc, s) => acc + s.points.length);

  String encode() => jsonEncode({
    'v': 1,
    'g': showGrid,
    'ar': double.parse(aspectRatio.toStringAsFixed(2)),
    's': strokes.map((s) => s.toMap()).toList(),
  });

  static SketchDocument? tryDecode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final rawStrokes = map['s'] as List? ?? const [];
      return SketchDocument(
        showGrid: map['g'] as bool? ?? true,
        aspectRatio: ((map['ar'] as num?)?.toDouble() ?? 1.45).clamp(0.8, 2.2),
        strokes: rawStrokes
            .whereType<Map<String, dynamic>>()
            .map(VectorStroke.fromMap)
            .where((s) => s.points.isNotEmpty)
            .toList(),
      );
    } catch (_) {
      return null;
    }
  }
}

class _SketchPainter extends CustomPainter {
  _SketchPainter({
    required this.strokes,
    required this.showGrid,
    required this.gridColor,
    this.progress = 1.0,
  });

  final List<VectorStroke> strokes;
  final bool showGrid;
  final Color gridColor;
  final double progress; // 0.0..1.0 para replay animado

  @override
  void paint(Canvas canvas, Size size) {
    if (showGrid) {
      final gridPaint = Paint()
        ..color = gridColor
        ..strokeWidth = 0.8;
      const step = 24.0;
      for (double x = step; x < size.width; x += step) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
      }
      for (double y = step; y < size.height; y += step) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
      }
    }

    final totalPts = strokes.fold<int>(0, (sum, s) => sum + s.points.length);
    if (totalPts == 0) return;
    int budget = (totalPts * progress.clamp(0.0, 1.0)).ceil();

    for (final stroke in strokes) {
      if (budget <= 0) break;
      final count = min(budget, stroke.points.length);
      budget -= count;
      if (count <= 0) continue;

      final scale = size.width / 320.0;
      final paint = Paint()
        ..color = stroke.color
        ..strokeWidth = (stroke.width * scale).clamp(1.4, 22.0)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      if (count == 1) {
        final p = Offset(
          stroke.points.first.dx * size.width,
          stroke.points.first.dy * size.height,
        );
        canvas.drawCircle(
          p,
          paint.strokeWidth * 0.55,
          Paint()..color = stroke.color,
        );
        continue;
      }

      final path = Path();
      final p0 = Offset(
        stroke.points[0].dx * size.width,
        stroke.points[0].dy * size.height,
      );
      path.moveTo(p0.dx, p0.dy);

      for (int i = 1; i < count; i++) {
        final prev = Offset(
          stroke.points[i - 1].dx * size.width,
          stroke.points[i - 1].dy * size.height,
        );
        final curr = Offset(
          stroke.points[i].dx * size.width,
          stroke.points[i].dy * size.height,
        );
        final mid = Offset((prev.dx + curr.dx) / 2, (prev.dy + curr.dy) / 2);
        path.quadraticBezierTo(prev.dx, prev.dy, mid.dx, mid.dy);
      }
      final last = Offset(
        stroke.points[count - 1].dx * size.width,
        stroke.points[count - 1].dy * size.height,
      );
      path.lineTo(last.dx, last.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SketchPainter oldDelegate) =>
      oldDelegate.strokes != strokes ||
      oldDelegate.showGrid != showGrid ||
      oldDelegate.progress != progress ||
      oldDelegate.gridColor != gridColor;
}

/// Bolha interativa para exibir um Rascunho Vetorial P2P com replay de traços e zoom.
class SketchMessageBubble extends StatefulWidget {
  const SketchMessageBubble({
    super.key,
    required this.sketchJson,
    this.caption,
  });

  final String sketchJson;
  final String? caption;

  @override
  State<SketchMessageBubble> createState() => _SketchMessageBubbleState();
}

class _SketchMessageBubbleState extends State<SketchMessageBubble>
    with SingleTickerProviderStateMixin {
  late AnimationController _replayController;
  SketchDocument? _doc;

  @override
  void initState() {
    super.initState();
    _doc = SketchDocument.tryDecode(widget.sketchJson);
    _replayController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
      value: 1.0,
    );
  }

  @override
  void didUpdateWidget(covariant SketchMessageBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sketchJson != widget.sketchJson) {
      _doc = SketchDocument.tryDecode(widget.sketchJson);
    }
  }

  @override
  void dispose() {
    _replayController.dispose();
    super.dispose();
  }

  void _replay() {
    _replayController.forward(from: 0.0);
  }

  void _openFullscreen(BuildContext context, SketchDocument doc) {
    final colors = Theme.of(context).colorScheme;
    showDialog<void>(
      context: context,
      builder: (dlgCtx) => Dialog(
        backgroundColor: const Color(0xFF0A0E17),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 560),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(Icons.draw_rounded, color: colors.primary, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        (widget.caption != null &&
                                widget.caption!.trim().isNotEmpty &&
                                !widget.caption!.startsWith('🎨'))
                            ? widget.caption!
                            : 'Quadro Vetorial P2P Criptografado',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Fechar',
                      onPressed: () => Navigator.pop(dlgCtx),
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      color: const Color(0xFF0E1422),
                      child: InteractiveViewer(
                        minScale: 0.8,
                        maxScale: 4.0,
                        child: AspectRatio(
                          aspectRatio: doc.aspectRatio,
                          child: CustomPaint(
                            painter: _SketchPainter(
                              strokes: doc.strokes,
                              showGrid: doc.showGrid,
                              gridColor: Colors.white.withValues(alpha: 0.06),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final doc = _doc;
    if (doc == null || doc.strokes.isEmpty) {
      return const Text('Rascunho vetorial indisponível');
    }

    final cleanCaption = (widget.caption ?? '').trim();
    final showCustomCaption =
        cleanCaption.isNotEmpty && cleanCaption != '🎨 Rascunho Vetorial P2P';

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 230, maxWidth: 340),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.draw_rounded, size: 15, color: colors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Quadro Vetorial P2P (${doc.strokes.length} traços)',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: colors.primary,
                  ),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _replay,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.replay_rounded, size: 13, color: colors.primary),
                      const SizedBox(width: 3),
                      Text(
                        'Replay',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: colors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _openFullscreen(context, doc),
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    Icons.open_in_full_rounded,
                    size: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          GestureDetector(
            onTap: () => _openFullscreen(context, doc),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF0D1320),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: 0.28),
                  ),
                ),
                child: AspectRatio(
                  aspectRatio: doc.aspectRatio,
                  child: AnimatedBuilder(
                    animation: _replayController,
                    builder: (context, _) => CustomPaint(
                      painter: _SketchPainter(
                        strokes: doc.strokes,
                        showGrid: doc.showGrid,
                        gridColor: Colors.white.withValues(alpha: 0.055),
                        progress: _replayController.value,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (showCustomCaption) ...[
            const SizedBox(height: 7),
            Text(
              cleanCaption,
              style: TextStyle(
                fontSize: 13,
                color: colors.onSurface,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Abre o editor interativo de Quadro Branco / Rascunho Vetorial P2P.
Future<({String sketchJson, String caption})?> showP2PSketchDialog(
  BuildContext context,
) async {
  return showDialog<({String sketchJson, String caption})>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _SketchEditorDialog(),
  );
}

class _SketchEditorDialog extends StatefulWidget {
  const _SketchEditorDialog();

  @override
  State<_SketchEditorDialog> createState() => _SketchEditorDialogState();
}

class _SketchEditorDialogState extends State<_SketchEditorDialog> {
  static const _palette = <int>[
    0xFF00DC82, // Mint
    0xFF06B6D4, // Cyan
    0xFF3B82F6, // Blue
    0xFFA855F7, // Purple
    0xFFF59E0B, // Amber
    0xFFF43F5E, // Crimson
    0xFFF8FAFC, // White
  ];

  final List<VectorStroke> _strokes = [];
  List<Offset> _activePoints = [];
  int _selectedColor = _palette.first;
  double _strokeWidth = 3.5;
  bool _showGrid = true;
  final TextEditingController _captionController = TextEditingController();

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  void _startStroke(Offset localPos, Size canvasSize) {
    if (_strokes.length >= 60) return;
    final norm = Offset(
      (localPos.dx / canvasSize.width).clamp(0.0, 1.0),
      (localPos.dy / canvasSize.height).clamp(0.0, 1.0),
    );
    setState(() {
      _activePoints = [norm];
      _strokes.add(
        VectorStroke(
          colorHex: _selectedColor,
          width: _strokeWidth,
          points: _activePoints,
        ),
      );
    });
  }

  void _appendPoint(Offset localPos, Size canvasSize) {
    if (_activePoints.isEmpty || _activePoints.length >= 180) return;
    final norm = Offset(
      (localPos.dx / canvasSize.width).clamp(0.0, 1.0),
      (localPos.dy / canvasSize.height).clamp(0.0, 1.0),
    );
    final last = _activePoints.last;
    // Filtra micro-movimentos redundantes para manter payload compacto (<8 KB)
    if ((norm - last).distance < 0.011) return;
    setState(() {
      _activePoints.add(norm);
    });
  }

  void _endStroke() {
    _activePoints = [];
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(Icons.draw_rounded, color: colors.primary, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Quadro de Rascunho Vetorial P2P',
                          style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Desenhe esquemas ou notas visuais • Criptografia AES-256-GCM',
                          style: TextStyle(fontSize: 11.5, color: colors.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: _showGrid ? 'Ocultar grade' : 'Exibir grade',
                    onPressed: () => setState(() => _showGrid = !_showGrid),
                    icon: Icon(
                      _showGrid ? Icons.grid_4x4_rounded : Icons.grid_off_rounded,
                      size: 19,
                      color: _showGrid ? colors.primary : colors.onSurfaceVariant,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Desfazer último traço',
                    onPressed: _strokes.isEmpty
                        ? null
                        : () => setState(() => _strokes.removeLast()),
                    icon: const Icon(Icons.undo_rounded, size: 19),
                  ),
                  IconButton(
                    tooltip: 'Limpar quadro',
                    onPressed: _strokes.isEmpty
                        ? null
                        : () => setState(_strokes.clear),
                    icon: const Icon(Icons.delete_sweep_outlined, size: 19),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Área do Canvas Vetorial
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF0C1220),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.35),
                      width: 1.2,
                    ),
                  ),
                  child: AspectRatio(
                    aspectRatio: 1.45,
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final canvasSize = Size(box.maxWidth, box.maxHeight);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanStart: (d) => _startStroke(d.localPosition, canvasSize),
                          onPanUpdate: (d) => _appendPoint(d.localPosition, canvasSize),
                          onPanEnd: (_) => _endStroke(),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              CustomPaint(
                                painter: _SketchPainter(
                                  strokes: List.of(_strokes),
                                  showGrid: _showGrid,
                                  gridColor: Colors.white.withValues(alpha: 0.055),
                                ),
                              ),
                              if (_strokes.isEmpty)
                                IgnorePointer(
                                  child: Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.gesture_rounded,
                                          size: 32,
                                          color: Colors.white.withValues(alpha: 0.25),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          'Arraste o cursor ou o dedo para desenhar',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.white.withValues(alpha: 0.38),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Barra de Cores e Espessura
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final hex in _palette)
                        Padding(
                          padding: const EdgeInsets.only(right: 7),
                          child: GestureDetector(
                            onTap: () => setState(() => _selectedColor = hex),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              width: _selectedColor == hex ? 26 : 22,
                              height: _selectedColor == hex ? 26 : 22,
                              decoration: BoxDecoration(
                                color: Color(hex),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: _selectedColor == hex
                                      ? Colors.white
                                      : Colors.white24,
                                  width: _selectedColor == hex ? 2.4 : 1,
                                ),
                                boxShadow: _selectedColor == hex
                                    ? [
                                        BoxShadow(
                                          color: Color(hex).withValues(alpha: 0.5),
                                          blurRadius: 8,
                                        ),
                                      ]
                                    : null,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  SegmentedButton<double>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    segments: const [
                      ButtonSegment(value: 2.2, label: Text('Fino', style: TextStyle(fontSize: 11))),
                      ButtonSegment(value: 4.0, label: Text('Médio', style: TextStyle(fontSize: 11))),
                      ButtonSegment(value: 7.5, label: Text('Forte', style: TextStyle(fontSize: 11))),
                    ],
                    selected: {_strokeWidth},
                    onSelectionChanged: (s) => setState(() => _strokeWidth = s.first),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _captionController,
                maxLength: 120,
                decoration: const InputDecoration(
                  hintText: 'Legenda opcional para o desenho...',
                  prefixIcon: Icon(Icons.short_text_rounded, size: 19),
                  isDense: true,
                  counterText: '',
                ),
              ),
              const SizedBox(height: 14),

              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancelar'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: _strokes.isEmpty
                        ? null
                        : () {
                            final doc = SketchDocument(
                              strokes: _strokes,
                              showGrid: _showGrid,
                            );
                            final caption = _captionController.text.trim();
                            Navigator.pop(
                              context,
                              (
                                sketchJson: doc.encode(),
                                caption: caption.isEmpty
                                    ? '🎨 Rascunho Vetorial P2P'
                                    : caption,
                              ),
                            );
                          },
                    icon: const Icon(Icons.send_rounded, size: 16),
                    label: const Text('Enviar Rascunho'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
