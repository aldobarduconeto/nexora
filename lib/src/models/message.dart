import 'dart:convert';

class Message {
  final int messageId;
  final String? historyId;
  final String? historyRecord;
  final bool historyDeleted;
  final DateTime sentAt;
  final String textMsg;
  final String senderId;
  final String sessionId;
  final DateTime receivedAt;

  // Features de mensagens
  final String? replyToId;
  final String? replySnippet;
  final String? replySender;
  final Map<String, List<String>> reactions; // emoji -> lista de userIds
  final bool isPinned;
  final bool isStarred;
  final String mediaType; // 'text', 'audio', 'audio_file', 'image', 'video', 'file', 'poll', 'checklist', 'sketch'
  final int? audioDurationSeconds;
  final List<double>? audioWaveform;
  final DateTime? expiresAt;

  // Features de Comunidades e Grupos
  final String? channel; // Tópico/canal da comunidade (ex: 'geral', 'anuncios')
  final String? pollQuestion;
  final List<String>? pollOptions;
  final Map<String, List<String>> pollVotes; // indexOpcao -> [userIds]

  // Features de Conversas 1-a-1
  final bool isViewOnce; // Visualização única (bomba / autodestrutiva)
  final DateTime? viewedAt; // Momento da visualização
  final int? ephemeralSeconds; // Duração efêmera em segundos

  // Features Colaborativas P2P (Checklist & Rascunho Vetorial)
  final String? checklistId;
  final String? checklistTitle;
  final List<String>? checklistItems;
  final Map<String, List<String>> checklistDone; // indexItem -> [userIds]
  final String? sketchData; // JSON compacto de traços vetoriais

  // Metadados de mídia rica e arquivos agendados/enviados
  final String? mediaFilePath; // Caminho local do arquivo neste aparelho
  final String? mediaFileName;
  final int? mediaFileSize;
  final String? mediaPreviewBase64; // Miniatura JPEG compacta inline P2P

  /// Alias de compatibilidade para `textMsg`
  String get content => textMsg;

  Message({
    required this.messageId,
    this.historyId,
    this.historyRecord,
    this.historyDeleted = false,
    required this.sentAt,
    required this.textMsg,
    required this.senderId,
    required this.sessionId,
    DateTime? receivedAt,
    this.replyToId,
    this.replySnippet,
    this.replySender,
    this.reactions = const {},
    this.isPinned = false,
    this.isStarred = false,
    this.mediaType = 'text',
    this.audioDurationSeconds,
    this.audioWaveform,
    this.expiresAt,
    this.channel,
    this.pollQuestion,
    this.pollOptions,
    this.pollVotes = const {},
    this.isViewOnce = false,
    this.viewedAt,
    this.ephemeralSeconds,
    this.checklistId,
    this.checklistTitle,
    this.checklistItems,
    this.checklistDone = const {},
    this.sketchData,
    this.mediaFilePath,
    this.mediaFileName,
    this.mediaFileSize,
    this.mediaPreviewBase64,
  }) : receivedAt = receivedAt ?? sentAt;

  Message copyWith({
    int? messageId,
    String? historyId,
    String? historyRecord,
    DateTime? sentAt,
    String? textMsg,
    String? senderId,
    String? sessionId,
    DateTime? receivedAt,
    String? replyToId,
    String? replySnippet,
    String? replySender,
    Map<String, List<String>>? reactions,
    bool? isPinned,
    bool? isStarred,
    String? mediaType,
    int? audioDurationSeconds,
    List<double>? audioWaveform,
    DateTime? expiresAt,
    String? channel,
    String? pollQuestion,
    List<String>? pollOptions,
    Map<String, List<String>>? pollVotes,
    bool? isViewOnce,
    DateTime? viewedAt,
    int? ephemeralSeconds,
    String? checklistId,
    String? checklistTitle,
    List<String>? checklistItems,
    Map<String, List<String>>? checklistDone,
    String? sketchData,
    String? mediaFilePath,
    String? mediaFileName,
    int? mediaFileSize,
    String? mediaPreviewBase64,
  }) {
    return Message(
      messageId: messageId ?? this.messageId,
      historyId: historyId ?? this.historyId,
      historyRecord: historyRecord ?? this.historyRecord,
      historyDeleted: historyDeleted,
      sentAt: sentAt ?? this.sentAt,
      textMsg: textMsg ?? this.textMsg,
      senderId: senderId ?? this.senderId,
      sessionId: sessionId ?? this.sessionId,
      receivedAt: receivedAt ?? this.receivedAt,
      replyToId: replyToId ?? this.replyToId,
      replySnippet: replySnippet ?? this.replySnippet,
      replySender: replySender ?? this.replySender,
      reactions: reactions ?? this.reactions,
      isPinned: isPinned ?? this.isPinned,
      isStarred: isStarred ?? this.isStarred,
      mediaType: mediaType ?? this.mediaType,
      audioDurationSeconds: audioDurationSeconds ?? this.audioDurationSeconds,
      audioWaveform: audioWaveform ?? this.audioWaveform,
      expiresAt: expiresAt ?? this.expiresAt,
      channel: channel ?? this.channel,
      pollQuestion: pollQuestion ?? this.pollQuestion,
      pollOptions: pollOptions ?? this.pollOptions,
      pollVotes: pollVotes ?? this.pollVotes,
      isViewOnce: isViewOnce ?? this.isViewOnce,
      viewedAt: viewedAt ?? this.viewedAt,
      ephemeralSeconds: ephemeralSeconds ?? this.ephemeralSeconds,
      checklistId: checklistId ?? this.checklistId,
      checklistTitle: checklistTitle ?? this.checklistTitle,
      checklistItems: checklistItems ?? this.checklistItems,
      checklistDone: checklistDone ?? this.checklistDone,
      sketchData: sketchData ?? this.sketchData,
      mediaFilePath: mediaFilePath ?? this.mediaFilePath,
      mediaFileName: mediaFileName ?? this.mediaFileName,
      mediaFileSize: mediaFileSize ?? this.mediaFileSize,
      mediaPreviewBase64: mediaPreviewBase64 ?? this.mediaPreviewBase64,
    );
  }

  Map<String, dynamic> toMap() => {
    'messageId': messageId,
    if (historyId != null) 'historyId': historyId,
    if (historyRecord != null) 'historyRecord': historyRecord,
    if (historyDeleted) 'historyDeleted': true,
    'sentAt': sentAt.toUtc().toIso8601String(),
    'textMsg': textMsg,
    'senderId': senderId,
    'sessionId': sessionId,
    'receivedAt': receivedAt.toUtc().toIso8601String(),
    if (replyToId != null) 'replyToId': replyToId,
    if (replySnippet != null) 'replySnippet': replySnippet,
    if (replySender != null) 'replySender': replySender,
    if (reactions.isNotEmpty) 'reactions': reactions,
    'isPinned': isPinned,
    'isStarred': isStarred,
    'mediaType': mediaType,
    if (audioDurationSeconds != null)
      'audioDurationSeconds': audioDurationSeconds,
    if (audioWaveform != null) 'audioWaveform': audioWaveform,
    if (expiresAt != null) 'expiresAt': expiresAt!.toUtc().toIso8601String(),
    if (channel != null) 'channel': channel,
    if (pollQuestion != null) 'pollQuestion': pollQuestion,
    if (pollOptions != null) 'pollOptions': pollOptions,
    if (pollVotes.isNotEmpty) 'pollVotes': pollVotes,
    'isViewOnce': isViewOnce,
    if (viewedAt != null) 'viewedAt': viewedAt!.toUtc().toIso8601String(),
    if (ephemeralSeconds != null) 'ephemeralSeconds': ephemeralSeconds,
    if (checklistId != null) 'checklistId': checklistId,
    if (checklistTitle != null) 'checklistTitle': checklistTitle,
    if (checklistItems != null) 'checklistItems': checklistItems,
    if (checklistDone.isNotEmpty) 'checklistDone': checklistDone,
    if (sketchData != null) 'sketchData': sketchData,
    if (mediaFilePath != null) 'mediaFilePath': mediaFilePath,
    if (mediaFileName != null) 'mediaFileName': mediaFileName,
    if (mediaFileSize != null) 'mediaFileSize': mediaFileSize,
    if (mediaPreviewBase64 != null) 'mediaPreviewBase64': mediaPreviewBase64,
  };

  factory Message.fromMap(Map<String, dynamic> map) {
    Map<String, List<String>> parsedReactions = {};
    if (map['reactions'] is Map) {
      final rawReactions = map['reactions'] as Map;
      for (final entry in rawReactions.entries) {
        if (entry.value is List) {
          parsedReactions[entry.key.toString()] =
              List<String>.from(entry.value as List);
        }
      }
    }

    List<double>? parsedWaveform;
    if (map['audioWaveform'] is List) {
      parsedWaveform = (map['audioWaveform'] as List)
          .map((v) => (v as num).toDouble())
          .toList();
    }

    Map<String, List<String>> parsedPollVotes = {};
    if (map['pollVotes'] is Map) {
      final rawVotes = map['pollVotes'] as Map;
      for (final entry in rawVotes.entries) {
        if (entry.value is List) {
          parsedPollVotes[entry.key.toString()] =
              List<String>.from(entry.value as List);
        }
      }
    }

    Map<String, List<String>> parsedChecklistDone = {};
    if (map['checklistDone'] is Map) {
      final rawDone = map['checklistDone'] as Map;
      for (final entry in rawDone.entries) {
        if (entry.value is List) {
          parsedChecklistDone[entry.key.toString()] =
              List<String>.from(entry.value as List);
        }
      }
    }

    return Message(
      messageId: map['messageId'] as int,
      historyId: map['historyId'] as String?,
      historyRecord: map['historyRecord'] as String?,
      historyDeleted: map['historyDeleted'] == true,
      sentAt: DateTime.parse(map['sentAt'] as String).toLocal(),
      textMsg: map['textMsg'] as String? ?? '',
      senderId: map['senderId'] as String? ?? '',
      sessionId: map['sessionId'] as String? ?? '',
      receivedAt: map['receivedAt'] != null
          ? DateTime.parse(map['receivedAt'] as String).toLocal()
          : null,
      replyToId: map['replyToId'] as String?,
      replySnippet: map['replySnippet'] as String?,
      replySender: map['replySender'] as String?,
      reactions: parsedReactions,
      isPinned: map['isPinned'] as bool? ?? false,
      isStarred: map['isStarred'] as bool? ?? false,
      mediaType: map['mediaType'] as String? ?? 'text',
      audioDurationSeconds: map['audioDurationSeconds'] as int?,
      audioWaveform: parsedWaveform,
      expiresAt: map['expiresAt'] is String
          ? DateTime.tryParse(map['expiresAt'] as String)?.toLocal()
          : null,
      channel: map['channel'] as String?,
      pollQuestion: map['pollQuestion'] as String?,
      pollOptions: map['pollOptions'] is List
          ? List<String>.from(map['pollOptions'] as List)
          : null,
      pollVotes: parsedPollVotes,
      isViewOnce: map['isViewOnce'] as bool? ?? false,
      viewedAt: map['viewedAt'] is String
          ? DateTime.tryParse(map['viewedAt'] as String)?.toLocal()
          : null,
      ephemeralSeconds: map['ephemeralSeconds'] as int?,
      checklistId: map['checklistId'] as String?,
      checklistTitle: map['checklistTitle'] as String?,
      checklistItems: map['checklistItems'] is List
          ? List<String>.from(map['checklistItems'] as List)
          : null,
      checklistDone: parsedChecklistDone,
      sketchData: map['sketchData'] as String?,
      mediaFilePath: map['mediaFilePath'] as String?,
      mediaFileName: map['mediaFileName'] as String?,
      mediaFileSize: (map['mediaFileSize'] as num?)?.toInt(),
      mediaPreviewBase64: map['mediaPreviewBase64'] as String?,
    );
  }

  String toJson() => jsonEncode(toMap());
  factory Message.fromJson(String source) =>
      Message.fromMap(jsonDecode(source) as Map<String, dynamic>);
}
