import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:nexora/src/models/scheduled_message.dart';
import 'package:nexora/src/views/widgets/rich_message_text.dart';

/// Bolha rica para exibição de mensagens de Imagem, Vídeo ou Arquivo de Áudio
/// (enviadas ou disparadas por agendamento P2P / Cofre).
class MediaMessageBubble extends StatelessWidget {
  const MediaMessageBubble({
    super.key,
    required this.mediaType, // 'image', 'video', 'audio_file'
    required this.caption,
    required this.textColor,
    this.localFilePath,
    this.fileName,
    this.fileSize,
    this.previewBase64,
  });

  final String mediaType;
  final String caption;
  final Color textColor;
  final String? localFilePath;
  final String? fileName;
  final int? fileSize;
  final String? previewBase64;

  bool _hasLocalFile() {
    final p = localFilePath;
    if (p == null || p.trim().isEmpty) return false;
    try {
      return File(p).existsSync();
    } catch (_) {
      return false;
    }
  }

  Uint8List? _decodePreview() {
    final raw = previewBase64;
    if (raw == null || raw.isEmpty) return null;
    try {
      return base64Decode(raw);
    } catch (_) {
      return null;
    }
  }

  bool get _hasMeaningfulCaption {
    final c = caption.trim();
    if (c.isEmpty) return false;
    // Ignora legendas automáticas padrão geradas quando o usuário não escreveu legenda
    if (c.startsWith('🖼️ Imagem:') && fileName != null && c.endsWith(fileName!)) {
      return false;
    }
    if (c.startsWith('🎬 Vídeo:') && fileName != null && c.endsWith(fileName!)) {
      return false;
    }
    if (c.startsWith('🎵 Áudio:') && fileName != null && c.endsWith(fileName!)) {
      return false;
    }
    return true;
  }

  void _openImageViewer(
    BuildContext context, {
    File? localFile,
    Uint8List? previewBytes,
  }) {
    final colors = Theme.of(context).colorScheme;
    showDialog<void>(
      context: context,
      builder: (dlgCtx) => Dialog(
        backgroundColor: const Color(0xFF070A12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.5)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820, maxHeight: 640),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(Icons.image_rounded, color: colors.primary, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        fileName ?? 'Imagem Criptografada P2P',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                        ),
                      ),
                    ),
                    if (fileSize != null && fileSize! > 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          ScheduledMessage.formatBytes(fileSize),
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    IconButton(
                      onPressed: () => Navigator.pop(dlgCtx),
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Flexible(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: InteractiveViewer(
                      minScale: 0.7,
                      maxScale: 4.5,
                      child: localFile != null
                          ? Image.file(localFile, fit: BoxFit.contain)
                          : Image.memory(previewBytes!, fit: BoxFit.contain),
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
    final hasLocal = _hasLocalFile();
    final localFile = hasLocal ? File(localFilePath!) : null;

    Widget mediaCard;
    if (mediaType == 'image') {
      final previewBytes = localFile == null ? _decodePreview() : null;
      mediaCard = _buildImageCard(
        context,
        colors: colors,
        localFile: localFile,
        previewBytes: previewBytes,
      );
    } else if (mediaType == 'video') {
      mediaCard = _buildVideoCard(
        context,
        colors: colors,
        localFile: localFile,
      );
    } else {
      mediaCard = _AudioFilePlayerCard(
        localFile: localFile,
        fileName: fileName ?? 'Áudio P2P',
        fileSize: fileSize,
      );
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 360),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          mediaCard,
          if (_hasMeaningfulCaption) ...[
            const SizedBox(height: 8),
            RichMessageText(
              text: caption.trim(),
              textColor: textColor,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildImageCard(
    BuildContext context, {
    required ColorScheme colors,
    required File? localFile,
    required Uint8List? previewBytes,
  }) {
    if (localFile == null && previewBytes == null) {
      return _buildFileFallbackBanner(
        colors: colors,
        icon: Icons.image_rounded,
        kindLabel: 'Imagem P2P',
      );
    }

    return GestureDetector(
      onTap: () => _openImageViewer(
        context,
        localFile: localFile,
        previewBytes: previewBytes,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Stack(
          alignment: Alignment.bottomLeft,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(
                minWidth: 220,
                maxWidth: 340,
                maxHeight: 240,
              ),
              child: localFile != null
                  ? Image.file(
                      localFile,
                      cacheWidth: 900,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      errorBuilder: (_, _, _) => _buildFileFallbackBanner(
                        colors: colors,
                        icon: Icons.broken_image_outlined,
                        kindLabel: 'Imagem indisponível',
                      ),
                    )
                  : Image.memory(
                      previewBytes!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                    ),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.62),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        [
                          if (fileName != null && fileName!.isNotEmpty) fileName!,
                          if (fileSize != null && fileSize! > 0)
                            ScheduledMessage.formatBytes(fileSize),
                        ].join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.62),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.zoom_out_map_rounded,
                      color: Colors.white,
                      size: 13,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoCard(
    BuildContext context, {
    required ColorScheme colors,
    required File? localFile,
  }) {
    final sizeLabel = ScheduledMessage.formatBytes(fileSize);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFF0E1526),
            Color.lerp(const Color(0xFF0E1526), colors.primary, 0.14)!,
          ],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.32),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.movie_creation_rounded,
                  color: colors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName ?? 'Vídeo P2P Criptografado',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        'Vídeo E2EE',
                        if (sizeLabel.isNotEmpty) sizeLabel,
                      ].join(' • '),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.68),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (localFile != null) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: () => showMediaPreviewDialog(
                  context,
                  file: localFile,
                  isVideo: true,
                  title: fileName ?? 'Vídeo P2P',
                ),
                icon: const Icon(Icons.play_circle_fill_rounded, size: 18),
                label: const Text('Assistir Vídeo'),
              ),
            ),
          ] else ...[
            const SizedBox(height: 8),
            Text(
              'Arquivo transferido diretamente via canal P2P para a pasta escolhida.',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 10.5,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFileFallbackBanner({
    required ColorScheme colors,
    required IconData icon,
    required String kindLabel,
  }) {
    final sizeLabel = ScheduledMessage.formatBytes(fileSize);
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: [
          Icon(icon, color: colors.primary, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fileName ?? kindLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
                Text(
                  [
                    kindLabel,
                    if (sizeLabel.isNotEmpty) sizeLabel,
                  ].join(' • '),
                  style: TextStyle(
                    fontSize: 11,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AudioFilePlayerCard extends StatefulWidget {
  const _AudioFilePlayerCard({
    required this.localFile,
    required this.fileName,
    this.fileSize,
  });

  final File? localFile;
  final String fileName;
  final int? fileSize;

  @override
  State<_AudioFilePlayerCard> createState() => _AudioFilePlayerCardState();
}

class _AudioFilePlayerCardState extends State<_AudioFilePlayerCard> {
  Player? _player;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration>? _durSub;
  bool _playing = false;
  bool _opening = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void dispose() {
    unawaited(_playingSub?.cancel());
    unawaited(_posSub?.cancel());
    unawaited(_durSub?.cancel());
    unawaited(_player?.dispose());
    super.dispose();
  }

  Future<void> _togglePlay() async {
    final file = widget.localFile;
    if (file == null || _opening) return;

    if (_player == null) {
      setState(() => _opening = true);
      try {
        MediaKit.ensureInitialized();
        final p = Player(
          configuration: const PlayerConfiguration(protocolWhitelist: ['file']),
        );
        _player = p;
        _playingSub = p.stream.playing.listen((val) {
          if (mounted) setState(() => _playing = val);
        });
        _posSub = p.stream.position.listen((pos) {
          if (mounted) setState(() => _position = pos);
        });
        _durSub = p.stream.duration.listen((dur) {
          if (mounted) setState(() => _duration = dur);
        });
        await p.open(Media(file.uri.toString()));
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Não foi possível reproduzir este áudio.')),
          );
        }
      } finally {
        if (mounted) setState(() => _opening = false);
      }
      return;
    }

    await _player!.playOrPause();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasFile = widget.localFile != null;
    final sizeLabel = ScheduledMessage.formatBytes(widget.fileSize);
    final progress = _duration.inMilliseconds > 0
        ? (_position.inMilliseconds / _duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: isDark ? 0.5 : 0.65),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        children: [
          if (hasFile)
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: _togglePlay,
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.primary,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: _opening
                    ? SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.onPrimary,
                        ),
                      )
                    : Icon(
                        _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: colors.onPrimary,
                        size: 21,
                      ),
              ),
            )
          else
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.16),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(Icons.audiotrack_rounded, color: colors.primary, size: 19),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12.8,
                  ),
                ),
                const SizedBox(height: 4),
                if (hasFile && _duration.inMilliseconds > 0) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 4,
                      backgroundColor: colors.outlineVariant.withValues(alpha: 0.4),
                      valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${_fmt(_position)} / ${_fmt(_duration)}',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontFamily: 'monospace',
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ] else
                  Text(
                    [
                      hasFile ? 'Toque para reproduzir' : 'Áudio transferido via P2P',
                      if (sizeLabel.isNotEmpty) sizeLabel,
                    ].join(' • '),
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Abre um reprodutor modal para pré-visualizar vídeo ou áudio local usando MediaKit.
Future<void> showMediaPreviewDialog(
  BuildContext context, {
  required File file,
  required bool isVideo,
  required String title,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _LocalMediaPlayerDialog(
      file: file,
      isVideo: isVideo,
      title: title,
    ),
  );
}

class _LocalMediaPlayerDialog extends StatefulWidget {
  const _LocalMediaPlayerDialog({
    required this.file,
    required this.isVideo,
    required this.title,
  });

  final File file;
  final bool isVideo;
  final String title;

  @override
  State<_LocalMediaPlayerDialog> createState() => _LocalMediaPlayerDialogState();
}

class _LocalMediaPlayerDialogState extends State<_LocalMediaPlayerDialog> {
  Player? _player;
  VideoController? _videoController;
  StreamSubscription<String>? _errorSub;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      MediaKit.ensureInitialized();
      final p = _player = Player(
        configuration: const PlayerConfiguration(protocolWhitelist: ['file']),
      );
      _errorSub = p.stream.error.listen((_) {
        if (mounted) setState(() => _failed = true);
      });
      if (widget.isVideo) {
        _videoController = VideoController(p);
      }
      await p.open(Media(widget.file.uri.toString()));
      if (mounted) setState(() => _loading = false);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    unawaited(_errorSub?.cancel());
    unawaited(_player?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: _failed
          ? const Text('Não foi possível reproduzir este arquivo de mídia.')
          : _videoController != null
          ? SizedBox(
              width: 620,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: Video(controller: _videoController!),
                ),
              ),
            )
          : _loading
          ? const SizedBox(
              height: 80,
              child: Center(child: CircularProgressIndicator()),
            )
          : StreamBuilder<bool>(
              stream: _player!.stream.playing,
              initialData: _player!.state.playing,
              builder: (context, snap) {
                final playing = snap.data ?? false;
                return FilledButton.tonalIcon(
                  onPressed: _player!.playOrPause,
                  icon: Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  ),
                  label: Text(playing ? 'Pausar áudio' : 'Reproduzir áudio'),
                );
              },
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fechar'),
        ),
      ],
    );
  }
}
