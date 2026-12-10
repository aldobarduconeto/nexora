import 'dart:convert';

/// Tipos de conteúdo suportados no agendamento de mensagens.
enum ScheduledMediaKind {
  text('text', 'Texto'),
  image('image', 'Imagem'),
  video('video', 'Vídeo'),
  audio('audio', 'Áudio');

  const ScheduledMediaKind(this.id, this.label);
  final String id;
  final String label;

  static ScheduledMediaKind fromId(String? raw) => switch (raw) {
    'image' => ScheduledMediaKind.image,
    'video' => ScheduledMediaKind.video,
    'audio' => ScheduledMediaKind.audio,
    _ => ScheduledMediaKind.text,
  };
}

/// Representa uma mensagem agendada (Texto, Imagem, Vídeo ou Áudio)
/// para envio automático em data e hora futuras.
class ScheduledMessage {
  final String id;
  final String conversationId;
  final String content; // Texto principal ou legenda opcional da mídia
  final DateTime scheduledFor;
  final DateTime createdAt;
  final String? replyToId;
  final String? replySnippet;
  final String? replySender;
  final String? channel;
  final bool isViewOnce;
  final int? ephemeralSeconds;

  // Campos multimídia (Imagem, Vídeo, Áudio / Nota de Voz)
  final ScheduledMediaKind mediaKind;
  final String? mediaFilePath; // Caminho local em staging seguro
  final String? mediaFileName;
  final int? mediaFileSize;
  final String? inlinePreviewBase64; // Miniatura compacta para imagens P2P
  final bool isVoiceNote; // true = nota de voz gravada, false = arquivo de áudio
  final int? audioDurationSeconds;
  final List<double>? audioWaveform;
  final bool waitingForPeer; // true se o horário chegou enquanto desconectado

  const ScheduledMessage({
    required this.id,
    required this.conversationId,
    required this.content,
    required this.scheduledFor,
    required this.createdAt,
    this.replyToId,
    this.replySnippet,
    this.replySender,
    this.channel,
    this.isViewOnce = false,
    this.ephemeralSeconds,
    this.mediaKind = ScheduledMediaKind.text,
    this.mediaFilePath,
    this.mediaFileName,
    this.mediaFileSize,
    this.inlinePreviewBase64,
    this.isVoiceNote = false,
    this.audioDurationSeconds,
    this.audioWaveform,
    this.waitingForPeer = false,
  });

  bool get hasStagedFile =>
      mediaFilePath != null && mediaFilePath!.trim().isNotEmpty;

  /// Descrição curta amigável para notificações e listas de agendamento.
  String get summaryLabel {
    final clean = content.trim();
    return switch (mediaKind) {
      ScheduledMediaKind.text => clean,
      ScheduledMediaKind.image =>
        clean.isNotEmpty ? '🖼️ Imagem: $clean' : '🖼️ Imagem (${mediaFileName ?? 'foto'})',
      ScheduledMediaKind.video =>
        clean.isNotEmpty ? '🎬 Vídeo: $clean' : '🎬 Vídeo (${mediaFileName ?? 'vídeo'})',
      ScheduledMediaKind.audio => isVoiceNote
          ? (clean.isNotEmpty
              ? '🎙️ Nota de voz (${audioDurationSeconds ?? 0}s): $clean'
              : '🎙️ Nota de voz (${audioDurationSeconds ?? 0}s)')
          : (clean.isNotEmpty
              ? '🎵 Áudio: $clean'
              : '🎵 Áudio (${mediaFileName ?? 'áudio'})'),
    };
  }

  static String formatBytes(int? bytes) {
    if (bytes == null || bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  ScheduledMessage copyWith({
    String? id,
    String? conversationId,
    String? content,
    DateTime? scheduledFor,
    DateTime? createdAt,
    String? replyToId,
    String? replySnippet,
    String? replySender,
    String? channel,
    bool? isViewOnce,
    int? ephemeralSeconds,
    ScheduledMediaKind? mediaKind,
    String? mediaFilePath,
    String? mediaFileName,
    int? mediaFileSize,
    String? inlinePreviewBase64,
    bool? isVoiceNote,
    int? audioDurationSeconds,
    List<double>? audioWaveform,
    bool? waitingForPeer,
  }) => ScheduledMessage(
    id: id ?? this.id,
    conversationId: conversationId ?? this.conversationId,
    content: content ?? this.content,
    scheduledFor: scheduledFor ?? this.scheduledFor,
    createdAt: createdAt ?? this.createdAt,
    replyToId: replyToId ?? this.replyToId,
    replySnippet: replySnippet ?? this.replySnippet,
    replySender: replySender ?? this.replySender,
    channel: channel ?? this.channel,
    isViewOnce: isViewOnce ?? this.isViewOnce,
    ephemeralSeconds: ephemeralSeconds ?? this.ephemeralSeconds,
    mediaKind: mediaKind ?? this.mediaKind,
    mediaFilePath: mediaFilePath ?? this.mediaFilePath,
    mediaFileName: mediaFileName ?? this.mediaFileName,
    mediaFileSize: mediaFileSize ?? this.mediaFileSize,
    inlinePreviewBase64: inlinePreviewBase64 ?? this.inlinePreviewBase64,
    isVoiceNote: isVoiceNote ?? this.isVoiceNote,
    audioDurationSeconds: audioDurationSeconds ?? this.audioDurationSeconds,
    audioWaveform: audioWaveform ?? this.audioWaveform,
    waitingForPeer: waitingForPeer ?? this.waitingForPeer,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'conversationId': conversationId,
    'content': content,
    'scheduledFor': scheduledFor.toUtc().toIso8601String(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    if (replyToId != null) 'replyToId': replyToId,
    if (replySnippet != null) 'replySnippet': replySnippet,
    if (replySender != null) 'replySender': replySender,
    if (channel != null) 'channel': channel,
    'isViewOnce': isViewOnce,
    if (ephemeralSeconds != null) 'ephemeralSeconds': ephemeralSeconds,
    'mediaKind': mediaKind.id,
    if (mediaFilePath != null) 'mediaFilePath': mediaFilePath,
    if (mediaFileName != null) 'mediaFileName': mediaFileName,
    if (mediaFileSize != null) 'mediaFileSize': mediaFileSize,
    if (inlinePreviewBase64 != null) 'inlinePreviewBase64': inlinePreviewBase64,
    if (isVoiceNote) 'isVoiceNote': true,
    if (audioDurationSeconds != null)
      'audioDurationSeconds': audioDurationSeconds,
    if (audioWaveform != null) 'audioWaveform': audioWaveform,
    if (waitingForPeer) 'waitingForPeer': true,
  };

  factory ScheduledMessage.fromMap(Map<String, dynamic> map) {
    List<double>? parsedWaveform;
    if (map['audioWaveform'] is List) {
      parsedWaveform = (map['audioWaveform'] as List)
          .map((v) => (v as num).toDouble())
          .toList();
    }
    return ScheduledMessage(
      id: map['id'] as String,
      conversationId: map['conversationId'] as String,
      content: map['content'] as String? ?? '',
      scheduledFor: DateTime.parse(map['scheduledFor'] as String).toLocal(),
      createdAt: DateTime.parse(map['createdAt'] as String).toLocal(),
      replyToId: map['replyToId'] as String?,
      replySnippet: map['replySnippet'] as String?,
      replySender: map['replySender'] as String?,
      channel: map['channel'] as String?,
      isViewOnce: map['isViewOnce'] as bool? ?? false,
      ephemeralSeconds: map['ephemeralSeconds'] as int?,
      mediaKind: ScheduledMediaKind.fromId(map['mediaKind'] as String?),
      mediaFilePath: map['mediaFilePath'] as String?,
      mediaFileName: map['mediaFileName'] as String?,
      mediaFileSize: (map['mediaFileSize'] as num?)?.toInt(),
      inlinePreviewBase64: map['inlinePreviewBase64'] as String?,
      isVoiceNote: map['isVoiceNote'] as bool? ?? false,
      audioDurationSeconds: (map['audioDurationSeconds'] as num?)?.toInt(),
      audioWaveform: parsedWaveform,
      waitingForPeer: map['waitingForPeer'] as bool? ?? false,
    );
  }

  String toJson() => jsonEncode(toMap());
  factory ScheduledMessage.fromJson(String source) =>
      ScheduledMessage.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
