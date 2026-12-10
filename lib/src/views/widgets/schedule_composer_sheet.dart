import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexora/src/models/scheduled_message.dart';
import 'package:nexora/src/services/permission_service.dart';
import 'package:nexora/src/services/scheduled_message_service.dart';
import 'package:nexora/src/views/widgets/media_message_bubble.dart';
import 'package:nexora/src/views/widgets/voice_message_bubble.dart';

/// Resultado quando o usuário opta por "Enviar Agora" dentro do compositor de agendamento,
/// ou `scheduled == true` quando salva na fila futura.
typedef ScheduleComposerOutcome = ({
  bool scheduled,
  bool sendNow,
  ScheduledMessage? message,
});

/// Abre o compositor completo para agendar Texto, Imagem, Vídeo ou Áudio.
Future<ScheduleComposerOutcome?> showScheduleMessageComposer(
  BuildContext context, {
  required String conversationId,
  String initialText = '',
  ScheduledMediaKind initialKind = ScheduledMediaKind.text,
  String? replyToId,
  String? replySnippet,
  String? replySender,
  String? channel,
  bool isViewOnce = false,
  int? ephemeralSeconds,
  bool allowSendNow = true,
  bool hapticFeedback = true,
}) {
  return showModalBottomSheet<ScheduleComposerOutcome>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (_) => _ScheduleComposerSheet(
      conversationId: conversationId,
      initialText: initialText,
      initialKind: initialKind,
      replyToId: replyToId,
      replySnippet: replySnippet,
      replySender: replySender,
      channel: channel,
      isViewOnce: isViewOnce,
      ephemeralSeconds: ephemeralSeconds,
      allowSendNow: allowSendNow,
      hapticFeedback: hapticFeedback,
    ),
  );
}

class _ScheduleComposerSheet extends StatefulWidget {
  const _ScheduleComposerSheet({
    required this.conversationId,
    required this.initialText,
    required this.initialKind,
    this.replyToId,
    this.replySnippet,
    this.replySender,
    this.channel,
    this.isViewOnce = false,
    this.ephemeralSeconds,
    this.allowSendNow = true,
    this.hapticFeedback = true,
  });

  final String conversationId;
  final String initialText;
  final ScheduledMediaKind initialKind;
  final String? replyToId;
  final String? replySnippet;
  final String? replySender;
  final String? channel;
  final bool isViewOnce;
  final int? ephemeralSeconds;
  final bool allowSendNow;
  final bool hapticFeedback;

  @override
  State<_ScheduleComposerSheet> createState() => _ScheduleComposerSheetState();
}

class _ScheduleComposerSheetState extends State<_ScheduleComposerSheet> {
  final _scheduledService = ScheduledMessageService.instance;
  late ScheduledMediaKind _kind;
  late final TextEditingController _textController;
  late DateTime _selectedTime;
  late final String _draftId;

  // Mídia selecionada em staging
  bool _stagingFile = false;
  String? _stagedPath;
  String? _stagedFileName;
  int? _stagedFileSize;
  String? _inlinePreviewBase64;
  bool _committedFile = false;

  // Sub-modo de Áudio: Nota de Voz gravada vs Arquivo de Áudio
  bool _audioVoiceMode = true;
  bool _isRecordingVoice = false;
  int _recordedSeconds = 0;
  List<double> _recordedWaveform = const [];
  Timer? _recordTimer;

  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind;
    _textController = TextEditingController(text: widget.initialText);
    _textController.addListener(() {
      if (mounted) setState(() {});
    });
    _selectedTime = DateTime.now().add(const Duration(minutes: 15));
    _draftId = 'sched_${DateTime.now().millisecondsSinceEpoch}';
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _textController.dispose();
    if (!_committedFile && _stagedPath != null) {
      final orphan = File(_stagedPath!);
      unawaited(
        orphan.exists().then((exists) {
          if (exists) orphan.delete();
        }).catchError((Object _) {}),
      );
    }
    super.dispose();
  }

  Future<void> _discardCurrentStagedFile() async {
    final prev = _stagedPath;
    _stagedPath = null;
    _stagedFileName = null;
    _stagedFileSize = null;
    _inlinePreviewBase64 = null;
    if (prev != null) {
      try {
        final f = File(prev);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  Future<void> _switchKind(ScheduledMediaKind next) async {
    if (_kind == next || _stagingFile) return;
    _stopRecordingIfActive();
    if (_stagedPath != null) {
      await _discardCurrentStagedFile();
    }
    if (mounted) {
      setState(() => _kind = next);
    }
  }

  Future<void> _pickMediaFile() async {
    if (_stagingFile) return;
    final pickerType = switch (_kind) {
      ScheduledMediaKind.image => FileType.image,
      ScheduledMediaKind.video => FileType.video,
      ScheduledMediaKind.audio => FileType.audio,
      ScheduledMediaKind.text => FileType.any,
    };

    try {
      final picked = await FilePicker.pickFile(type: pickerType);
      if (picked == null || !mounted) return;
      setState(() => _stagingFile = true);
      await _discardCurrentStagedFile();

      final staged = await _scheduledService.stageMediaStream(
        scheduleId: '${_draftId}_${DateTime.now().millisecondsSinceEpoch}',
        originalName: picked.name,
        byteStream: picked.readAsByteStream(),
        kind: _kind,
      );
      if (!mounted) return;
      setState(() {
        _stagedPath = staged.stagedPath;
        _stagedFileName = picked.name;
        _stagedFileSize = staged.size;
        _inlinePreviewBase64 = staged.inlinePreviewBase64;
        _stagingFile = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _stagingFile = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não foi possível preparar o arquivo de mídia selecionado.'),
          ),
        );
      }
    }
  }

  Future<void> _startVoiceRecording() async {
    if (!PermissionService.instance.state.microphone) {
      final updated = await PermissionService.instance.requestPermissions();
      if (!updated.microphone) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Permita acesso ao microfone para gravar notas de áudio.'),
            ),
          );
        }
        return;
      }
    }
    if (widget.hapticFeedback) HapticFeedback.mediumImpact();
    _recordTimer?.cancel();
    final rng = Random();
    final samples = <double>[0.35 + rng.nextDouble() * 0.4];
    setState(() {
      _isRecordingVoice = true;
      _recordedSeconds = 1;
      _recordedWaveform = List.of(samples);
    });

    _recordTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final nextSample = (0.22 + rng.nextDouble() * 0.78);
      setState(() {
        _recordedSeconds++;
        if (_recordedWaveform.length < 24) {
          _recordedWaveform = [
            ..._recordedWaveform,
            double.parse(nextSample.toStringAsFixed(2)),
          ];
        } else {
          _recordedWaveform = [
            ..._recordedWaveform.sublist(1),
            double.parse(nextSample.toStringAsFixed(2)),
          ];
        }
      });
      if (_recordedSeconds >= 120) {
        _stopRecordingIfActive();
      }
    });
  }

  void _stopRecordingIfActive() {
    if (!_isRecordingVoice) return;
    _recordTimer?.cancel();
    if (widget.hapticFeedback) HapticFeedback.lightImpact();
    setState(() {
      _isRecordingVoice = false;
      if (_recordedSeconds < 1) _recordedSeconds = 1;
      if (_recordedWaveform.length < 12) {
        final rng = Random(_recordedSeconds);
        _recordedWaveform = List.generate(
          16,
          (_) => double.parse((0.25 + rng.nextDouble() * 0.72).toStringAsFixed(2)),
        );
      }
    });
  }

  void _resetVoiceRecording() {
    _recordTimer?.cancel();
    setState(() {
      _isRecordingVoice = false;
      _recordedSeconds = 0;
      _recordedWaveform = const [];
    });
  }

  bool get _isPayloadReady {
    if (_stagingFile || _isRecordingVoice) return false;
    return switch (_kind) {
      ScheduledMediaKind.text => _textController.text.trim().isNotEmpty,
      ScheduledMediaKind.image || ScheduledMediaKind.video => _stagedPath != null,
      ScheduledMediaKind.audio => _audioVoiceMode
          ? _recordedSeconds > 0
          : _stagedPath != null,
    };
  }

  ScheduledMessage _buildScheduledEntity() {
    final rawText = _textController.text.trim();
    final content = switch (_kind) {
      ScheduledMediaKind.text => rawText,
      ScheduledMediaKind.image => rawText.isNotEmpty
          ? rawText
          : '🖼️ Imagem: ${_stagedFileName ?? 'foto'}',
      ScheduledMediaKind.video => rawText.isNotEmpty
          ? rawText
          : '🎬 Vídeo: ${_stagedFileName ?? 'vídeo'}',
      ScheduledMediaKind.audio => _audioVoiceMode
          ? (rawText.isNotEmpty
              ? rawText
              : 'Nota de áudio (${_recordedSeconds}s)')
          : (rawText.isNotEmpty
              ? rawText
              : '🎵 Áudio: ${_stagedFileName ?? 'áudio'}'),
    };

    return ScheduledMessage(
      id: _draftId,
      conversationId: widget.conversationId,
      content: content,
      scheduledFor: _selectedTime,
      createdAt: DateTime.now(),
      replyToId: widget.replyToId,
      replySnippet: widget.replySnippet,
      replySender: widget.replySender,
      channel: widget.channel,
      isViewOnce: _kind == ScheduledMediaKind.text ? widget.isViewOnce : false,
      ephemeralSeconds: widget.ephemeralSeconds,
      mediaKind: _kind,
      mediaFilePath: (_kind == ScheduledMediaKind.audio && _audioVoiceMode)
          ? null
          : _stagedPath,
      mediaFileName: (_kind == ScheduledMediaKind.audio && _audioVoiceMode)
          ? null
          : _stagedFileName,
      mediaFileSize: (_kind == ScheduledMediaKind.audio && _audioVoiceMode)
          ? null
          : _stagedFileSize,
      inlinePreviewBase64: _kind == ScheduledMediaKind.image
          ? _inlinePreviewBase64
          : null,
      isVoiceNote: _kind == ScheduledMediaKind.audio && _audioVoiceMode,
      audioDurationSeconds:
          (_kind == ScheduledMediaKind.audio && _audioVoiceMode)
          ? _recordedSeconds
          : null,
      audioWaveform: (_kind == ScheduledMediaKind.audio && _audioVoiceMode)
          ? _recordedWaveform
          : null,
    );
  }

  String _formatScheduleTime(DateTime dt) {
    final now = DateTime.now();
    final isToday =
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    final tomorrow = now.add(const Duration(days: 1));
    final isTomorrow = dt.year == tomorrow.year &&
        dt.month == tomorrow.month &&
        dt.day == tomorrow.day;
    final hourStr =
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    if (isToday) return 'Hoje às $hourStr';
    if (isTomorrow) return 'Amanhã às $hourStr';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} às $hourStr';
  }

  String _relativeCountdown(DateTime dt) {
    final diff = dt.difference(DateTime.now());
    if (diff.inSeconds <= 0) return 'Disparo imediato';
    if (diff.inMinutes < 60) {
      final mins = max(1, diff.inMinutes);
      return 'Em $mins min';
    }
    if (diff.inHours < 24) {
      final h = diff.inHours;
      final m = diff.inMinutes % 60;
      return m > 0 ? 'Em ${h}h ${m}m' : 'Em ${h}h';
    }
    final d = diff.inDays;
    return 'Em $d dia(s)';
  }

  Future<void> _pickCustomDateTime() async {
    final now = DateTime.now();
    final initial = _selectedTime.isBefore(now)
        ? now.add(const Duration(minutes: 5))
        : _selectedTime;
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (pickedDate == null || !mounted) return;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (pickedTime == null || !mounted) return;

    final candidate = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      pickedTime.hour,
      pickedTime.minute,
    );
    setState(() {
      _selectedTime = candidate.isBefore(DateTime.now())
          ? DateTime.now().add(const Duration(minutes: 1))
          : candidate;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: colors.outlineVariant,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.schedule_send_rounded,
                  color: colors.primary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Agendar Mensagem ou Mídia',
                      style: TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    Text(
                      'Programe o envio automático de texto, foto, vídeo ou áudio',
                      style: TextStyle(
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Seletor de Tipo (Texto, Imagem, Vídeo, Áudio)
          Row(
            children: [
              for (final item in const [
                (ScheduledMediaKind.text, Icons.notes_rounded),
                (ScheduledMediaKind.image, Icons.image_rounded),
                (ScheduledMediaKind.video, Icons.videocam_rounded),
                (ScheduledMediaKind.audio, Icons.mic_rounded),
              ]) ...[
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: item.$1 == ScheduledMediaKind.audio ? 0 : 6,
                    ),
                    child: _FormatTabButton(
                      label: item.$1.label,
                      icon: item.$2,
                      selected: _kind == item.$1,
                      onTap: () => _switchKind(item.$1),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),

          // Área de Conteúdo conforme formato selecionado
          _buildMediaContentSection(colors, isDark),
          const SizedBox(height: 16),

          // Atalhos rápidos de data e hora
          const Text(
            'Quando enviar:',
            style: TextStyle(fontSize: 12.8, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              _presetChip('Em 1 min', const Duration(minutes: 1)),
              _presetChip('Em 5 min', const Duration(minutes: 5)),
              _presetChip('Em 15 min', const Duration(minutes: 15)),
              _presetChip('Em 30 min', const Duration(minutes: 30)),
              _presetChip('Em 1 hora', const Duration(hours: 1)),
              ActionChip(
                avatar: const Icon(Icons.nights_stay_outlined, size: 15),
                label: const Text('Hoje 20:00', style: TextStyle(fontSize: 12)),
                onPressed: () {
                  final now = DateTime.now();
                  var target = DateTime(now.year, now.month, now.day, 20, 0);
                  if (target.isBefore(now)) {
                    target = target.add(const Duration(days: 1));
                  }
                  setState(() => _selectedTime = target);
                },
              ),
              ActionChip(
                avatar: const Icon(Icons.wb_sunny_outlined, size: 15),
                label: const Text('Amanhã 09:00', style: TextStyle(fontSize: 12)),
                onPressed: () {
                  final tmr = DateTime.now().add(const Duration(days: 1));
                  setState(() {
                    _selectedTime = DateTime(tmr.year, tmr.month, tmr.day, 9, 0);
                  });
                },
              ),
              ActionChip(
                avatar: Icon(
                  Icons.calendar_month_rounded,
                  size: 15,
                  color: colors.primary,
                ),
                label: Text(
                  'Data e hora...',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: colors.primary,
                  ),
                ),
                onPressed: _pickCustomDateTime,
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Resumo do horário selecionado
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: colors.primary.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                Icon(Icons.event_available_rounded, color: colors.primary, size: 19),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _formatScheduleTime(_selectedTime),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: colors.primary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _relativeCountdown(_selectedTime),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // Botões de ação
          Row(
            children: [
              if (widget.allowSendNow) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isPayloadReady
                        ? () {
                            _committedFile = true;
                            final msg = _buildScheduledEntity();
                            Navigator.pop(context, (
                              scheduled: false,
                              sendNow: true,
                              message: msg,
                            ));
                          }
                        : null,
                    icon: const Icon(Icons.flash_on_rounded, size: 17),
                    label: const Text('Enviar Agora'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                flex: widget.allowSendNow ? 2 : 1,
                child: FilledButton.icon(
                  onPressed: _isPayloadReady
                      ? () async {
                          _committedFile = true;
                          final msg = _buildScheduledEntity();
                          await _scheduledService.scheduleMessage(msg);
                          if (widget.hapticFeedback) {
                            HapticFeedback.mediumImpact();
                          }
                          if (context.mounted) {
                            Navigator.pop(context, (
                              scheduled: true,
                              sendNow: false,
                              message: msg,
                            ));
                          }
                        }
                      : null,
                  icon: const Icon(Icons.schedule_rounded, size: 18),
                  label: Text('Agendar ${_kind.label}'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _presetChip(String label, Duration delta) {
    return ActionChip(
      avatar: const Icon(Icons.timer_outlined, size: 15),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      onPressed: () {
        setState(() => _selectedTime = DateTime.now().add(delta));
      },
    );
  }

  Widget _buildMediaContentSection(ColorScheme colors, bool isDark) {
    if (_kind == ScheduledMediaKind.text) {
      return TextField(
        controller: _textController,
        autofocus: widget.initialText.isEmpty,
        minLines: 3,
        maxLines: 5,
        maxLength: 8000,
        decoration: const InputDecoration(
          labelText: 'Mensagem de texto a ser enviada',
          hintText: 'Digite sua mensagem, nota ou bloco de código...',
          alignLabelWithHint: true,
          counterText: '',
        ),
      );
    }

    if (_kind == ScheduledMediaKind.audio) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: true,
                icon: Icon(Icons.mic_rounded, size: 17),
                label: Text('Gravar Nota de Voz', style: TextStyle(fontSize: 12)),
              ),
              ButtonSegment(
                value: false,
                icon: Icon(Icons.audio_file_rounded, size: 17),
                label: Text('Arquivo de Áudio', style: TextStyle(fontSize: 12)),
              ),
            ],
            selected: {_audioVoiceMode},
            onSelectionChanged: (s) async {
              final useVoice = s.first;
              if (useVoice == _audioVoiceMode) return;
              _stopRecordingIfActive();
              if (_stagedPath != null) await _discardCurrentStagedFile();
              setState(() => _audioVoiceMode = useVoice);
            },
          ),
          const SizedBox(height: 12),
          if (_audioVoiceMode)
            _buildVoiceRecorderCard(colors, isDark)
          else
            _buildFilePickerCard(
              colors: colors,
              isDark: isDark,
              emptyIcon: Icons.audiotrack_rounded,
              emptyTitle: 'Selecionar arquivo de áudio (MP3, WAV, M4A, OGG, FLAC)',
              buttonLabel: 'Escolher Áudio',
            ),
          const SizedBox(height: 10),
          TextField(
            controller: _textController,
            maxLength: 500,
            decoration: const InputDecoration(
              hintText: 'Legenda ou descrição opcional para o áudio...',
              prefixIcon: Icon(Icons.short_text_rounded, size: 19),
              isDense: true,
              counterText: '',
            ),
          ),
        ],
      );
    }

    // Imagem ou Vídeo
    final isImage = _kind == ScheduledMediaKind.image;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildFilePickerCard(
          colors: colors,
          isDark: isDark,
          emptyIcon: isImage ? Icons.add_photo_alternate_rounded : Icons.video_call_rounded,
          emptyTitle: isImage
              ? 'Selecione uma foto ou imagem do seu dispositivo'
              : 'Selecione um vídeo do seu dispositivo',
          buttonLabel: isImage ? 'Escolher Imagem' : 'Escolher Vídeo',
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _textController,
          maxLength: 1000,
          decoration: InputDecoration(
            hintText: isImage
                ? 'Adicionar legenda opcional à imagem...'
                : 'Adicionar legenda opcional ao vídeo...',
            prefixIcon: const Icon(Icons.short_text_rounded, size: 19),
            isDense: true,
            counterText: '',
          ),
        ),
      ],
    );
  }

  Widget _buildVoiceRecorderCard(ColorScheme colors, bool isDark) {
    final m = (_recordedSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (_recordedSeconds % 60).toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: isDark ? 0.42 : 0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: _isRecordingVoice
              ? colors.error.withValues(alpha: 0.65)
              : colors.outlineVariant.withValues(alpha: 0.5),
          width: _isRecordingVoice ? 1.5 : 1,
        ),
      ),
      child: Column(
        children: [
          if (_isRecordingVoice) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: colors.error,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Gravando nota de voz • $m:$s',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    fontFamily: 'monospace',
                    color: colors.error,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 26,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final bar in _recordedWaveform)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1.8),
                      width: 3,
                      height: 24 * bar.clamp(0.2, 1.0),
                      decoration: BoxDecoration(
                        color: colors.primary,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              onPressed: _stopRecordingIfActive,
              icon: const Icon(Icons.stop_rounded, size: 18),
              label: const Text('Finalizar Gravação'),
            ),
          ] else if (_recordedSeconds > 0) ...[
            VoiceMessageBubble(
              durationSeconds: _recordedSeconds,
              waveform: _recordedWaveform,
              isLocal: false,
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _resetVoiceRecording,
              icon: const Icon(Icons.refresh_rounded, size: 17),
              label: const Text('Descartar e Regravar'),
            ),
          ] else ...[
            Icon(Icons.mic_none_rounded, size: 32, color: colors.primary),
            const SizedBox(height: 6),
            Text(
              'Grave uma mensagem de voz criptografada para envio programado',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: _startVoiceRecording,
              icon: const Icon(Icons.fiber_manual_record_rounded, size: 17),
              label: const Text('Iniciar Gravação de Voz'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFilePickerCard({
    required ColorScheme colors,
    required bool isDark,
    required IconData emptyIcon,
    required String emptyTitle,
    required String buttonLabel,
  }) {
    if (_stagingFile) {
      return Container(
        height: 130,
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.45)),
        ),
        child: const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(strokeWidth: 2.5),
              SizedBox(height: 10),
              Text(
                'Preparando mídia em armazenamento seguro...',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      );
    }

    if (_stagedPath == null) {
      return InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _pickMediaFile,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: isDark ? 0.36 : 0.48),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colors.primary.withValues(alpha: 0.35),
              width: 1.2,
            ),
          ),
          child: Column(
            children: [
              Icon(emptyIcon, size: 34, color: colors.primary),
              const SizedBox(height: 8),
              Text(
                emptyTitle,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: _pickMediaFile,
                icon: const Icon(Icons.folder_open_rounded, size: 17),
                label: Text(buttonLabel),
              ),
            ],
          ),
        ),
      );
    }

    final file = File(_stagedPath!);
    final sizeStr = ScheduledMessage.formatBytes(_stagedFileSize);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: isDark ? 0.45 : 0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.primary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_kind == ScheduledMediaKind.image)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 160),
                child: Image.file(
                  file,
                  cacheWidth: 700,
                  fit: BoxFit.cover,
                ),
              ),
            ),
          if (_kind == ScheduledMediaKind.image) const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  switch (_kind) {
                    ScheduledMediaKind.image => Icons.image_rounded,
                    ScheduledMediaKind.video => Icons.videocam_rounded,
                    ScheduledMediaKind.audio => Icons.audiotrack_rounded,
                    ScheduledMediaKind.text => Icons.notes_rounded,
                  },
                  color: colors.primary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _stagedFileName ?? 'Arquivo selecionado',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    Text(
                      'Pronto para agendamento${sizeStr.isNotEmpty ? ' • $sizeStr' : ''}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: colors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (_kind == ScheduledMediaKind.video ||
                  _kind == ScheduledMediaKind.audio)
                IconButton(
                  tooltip: 'Pré-visualizar mídia',
                  onPressed: () => showMediaPreviewDialog(
                    context,
                    file: file,
                    isVideo: _kind == ScheduledMediaKind.video,
                    title: _stagedFileName ?? _kind.label,
                  ),
                  icon: Icon(
                    Icons.play_circle_outline_rounded,
                    color: colors.primary,
                  ),
                ),
              IconButton(
                tooltip: 'Trocar arquivo',
                onPressed: _pickMediaFile,
                icon: const Icon(Icons.swap_horiz_rounded, size: 20),
              ),
              IconButton(
                tooltip: 'Remover arquivo',
                onPressed: () async {
                  await _discardCurrentStagedFile();
                  if (mounted) setState(() {});
                },
                icon: Icon(Icons.close_rounded, size: 20, color: colors.error),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FormatTabButton extends StatelessWidget {
  const _FormatTabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: selected
          ? colors.primary.withValues(alpha: isDark ? 0.2 : 0.14)
          : colors.surfaceContainerHighest.withValues(alpha: isDark ? 0.35 : 0.45),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9.5, horizontal: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? colors.primary.withValues(alpha: 0.55)
                  : colors.outlineVariant.withValues(alpha: 0.4),
              width: selected ? 1.4 : 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? colors.primary : colors.onSurfaceVariant,
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Abre o painel de gerenciamento da fila de mensagens agendadas
/// (de uma conversa específica ou global quando `conversationId == null`).
Future<void> showScheduledQueueSheet(
  BuildContext context, {
  String? conversationId,
  String Function(String conversationId)? resolveConversationTitle,
  Future<void> Function(ScheduledMessage item)? onDispatchNow,
  VoidCallback? onCreateNew,
}) {
  final service = ScheduledMessageService.instance;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetCtx) => StatefulBuilder(
      builder: (context, setSheetState) {
        final colors = Theme.of(context).colorScheme;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final list = conversationId != null
            ? service.getMessagesForConversation(conversationId)
            : service.allMessages;

        Future<void> rescheduleItem(ScheduledMessage item) async {
          final now = DateTime.now();
          final base = item.scheduledFor.isAfter(now)
              ? item.scheduledFor
              : now.add(const Duration(minutes: 10));
          final date = await showDatePicker(
            context: context,
            initialDate: base,
            firstDate: now,
            lastDate: now.add(const Duration(days: 365)),
          );
          if (date == null || !context.mounted) return;
          final time = await showTimePicker(
            context: context,
            initialTime: TimeOfDay.fromDateTime(base),
          );
          if (time == null || !context.mounted) return;
          final nextDt = DateTime(
            date.year,
            date.month,
            date.day,
            time.hour,
            time.minute,
          );
          await service.rescheduleMessage(
            item.id,
            nextDt.isBefore(DateTime.now())
                ? DateTime.now().add(const Duration(minutes: 1))
                : nextDt,
          );
          setSheetState(() {});
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(Icons.schedule_send_rounded, color: colors.primary, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      conversationId == null
                          ? 'Central de Agendamentos (${list.length})'
                          : 'Fila Agendada (${list.length})',
                      style: const TextStyle(
                        fontSize: 17.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (onCreateNew != null)
                    FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(34, 34),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 6,
                        ),
                      ),
                      onPressed: () {
                        Navigator.pop(sheetCtx);
                        onCreateNew();
                      },
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Novo', style: TextStyle(fontSize: 12)),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Column(
                    children: [
                      Icon(
                        Icons.event_available_outlined,
                        size: 42,
                        color: colors.onSurfaceVariant.withValues(alpha: 0.45),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Nenhum texto, imagem, vídeo ou áudio agendado no momento.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 390),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final item = list[i];
                      final dt = item.scheduledFor;
                      final timeStr =
                          '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')} às ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
                      final hasThumb =
                          item.mediaKind == ScheduledMediaKind.image &&
                          item.hasStagedFile &&
                          File(item.mediaFilePath!).existsSync();
                      final chatLabel = resolveConversationTitle != null
                          ? resolveConversationTitle(item.conversationId)
                          : null;

                      return Container(
                        padding: const EdgeInsets.all(11),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest
                              .withValues(alpha: isDark ? 0.38 : 0.48),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: item.waitingForPeer
                                ? Colors.amber.withValues(alpha: 0.5)
                                : colors.outlineVariant.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          children: [
                            if (hasThumb)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(9),
                                child: Image.file(
                                  File(item.mediaFilePath!),
                                  width: 44,
                                  height: 44,
                                  cacheWidth: 160,
                                  fit: BoxFit.cover,
                                ),
                              )
                            else
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: colors.primary.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  switch (item.mediaKind) {
                                    ScheduledMediaKind.image => Icons.image_rounded,
                                    ScheduledMediaKind.video => Icons.videocam_rounded,
                                    ScheduledMediaKind.audio => item.isVoiceNote
                                        ? Icons.mic_rounded
                                        : Icons.audiotrack_rounded,
                                    ScheduledMediaKind.text => Icons.notes_rounded,
                                  },
                                  color: colors.primary,
                                  size: 20,
                                ),
                              ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colors.primary.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          item.mediaKind.label.toUpperCase(),
                                          style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            color: colors.primary,
                                          ),
                                        ),
                                      ),
                                      if (chatLabel != null) ...[
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            chatLabel,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    item.summaryLabel,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    item.waitingForPeer
                                        ? '⏳ Aguardando conexão P2P (programado: $timeStr)'
                                        : '🕒 Disparo: $timeStr',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: item.waitingForPeer
                                          ? Colors.amber
                                          : colors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Alterar data e horário',
                                  icon: const Icon(
                                    Icons.edit_calendar_rounded,
                                    size: 19,
                                  ),
                                  onPressed: () => rescheduleItem(item),
                                ),
                                if (onDispatchNow != null)
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Enviar imediatamente',
                                    icon: Icon(
                                      Icons.send_rounded,
                                      size: 19,
                                      color: colors.primary,
                                    ),
                                    onPressed: () async {
                                      Navigator.pop(sheetCtx);
                                      await onDispatchNow(item);
                                    },
                                  ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Cancelar agendamento',
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 19,
                                    color: colors.error,
                                  ),
                                  onPressed: () async {
                                    await service.cancelMessage(item.id);
                                    setSheetState(() {});
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}
