import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:nexora/src/models/scheduled_message.dart';
import 'package:nexora/src/services/notification_service.dart';
import 'package:nexora/src/services/settings_services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

String? _generateCompactImageThumb(Uint8List bytes) {
  try {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    const maxDim = 320;
    final resized = (decoded.width > maxDim || decoded.height > maxDim)
        ? img.copyResize(
            decoded,
            width: decoded.width >= decoded.height ? maxDim : null,
            height: decoded.height > decoded.width ? maxDim : null,
            interpolation: img.Interpolation.average,
          )
        : decoded;
    for (final quality in const [68, 52, 38]) {
      final jpg = img.encodeJpg(resized, quality: quality);
      if (jpg.length <= 24 * 1024) {
        return base64Encode(jpg);
      }
    }
    final tiny = img.copyResize(resized, width: 180);
    final fallback = img.encodeJpg(tiny, quality: 40);
    return fallback.length <= 26 * 1024 ? base64Encode(fallback) : null;
  } catch (_) {
    return null;
  }
}

/// Serviço responsável pelo gerenciamento, staging de mídia local, persistência
/// e disparo de mensagens agendadas (Texto, Imagem, Vídeo e Áudio) no Nexora.
class ScheduledMessageService extends ChangeNotifier {
  ScheduledMessageService({
    SharedPreferencesAsync? preferences,
    Future<Directory> Function()? stagingDirectoryProvider,
  }) : _providedPreferences = preferences,
       _stagingDirectoryProvider = stagingDirectoryProvider {
    _startTimer();
  }

  static final ScheduledMessageService instance = ScheduledMessageService();
  static const _storageKey = 'nexora.scheduled_messages.v1';

  final SharedPreferencesAsync? _providedPreferences;
  final Future<Directory> Function()? _stagingDirectoryProvider;

  SharedPreferencesAsync get _prefs =>
      _providedPreferences ?? SharedPreferencesAsync();

  final List<ScheduledMessage> _messages = [];
  final Set<String> _notifiedIds = <String>{};
  final Set<String> _inFlightIds = <String>{};
  Timer? _ticker;

  final StreamController<ScheduledMessage> _dueMessagesController =
      StreamController<ScheduledMessage>.broadcast();

  /// Stream que emite mensagens cujo horário agendado foi atingido.
  Stream<ScheduledMessage> get onDueMessage => _dueMessagesController.stream;

  /// Retorna cópia não-modificável de todas as mensagens agendadas ordenadas por horário.
  List<ScheduledMessage> get allMessages {
    final list = List<ScheduledMessage>.from(_messages);
    list.sort((a, b) => a.scheduledFor.compareTo(b.scheduledFor));
    return List.unmodifiable(list);
  }

  /// Retorna as mensagens agendadas para uma conversa específica ordenadas por horário.
  List<ScheduledMessage> getMessagesForConversation(String conversationId) {
    final list = _messages
        .where((m) => m.conversationId == conversationId)
        .toList();
    list.sort((a, b) => a.scheduledFor.compareTo(b.scheduledFor));
    return list;
  }

  /// Retorna as mensagens agendadas já vencidas para uma conversa (prontas para disparo).
  List<ScheduledMessage> getDueMessagesForConversation(String conversationId) {
    final now = DateTime.now();
    return getMessagesForConversation(conversationId)
        .where((m) => !m.scheduledFor.isAfter(now) && !_inFlightIds.contains(m.id))
        .toList();
  }

  bool isInFlight(String id) => _inFlightIds.contains(id);

  void markInFlight(String id, bool active) {
    if (active) {
      _inFlightIds.add(id);
    } else {
      _inFlightIds.remove(id);
    }
  }

  Future<Directory> _resolveStagingDir() async {
    final provider = _stagingDirectoryProvider;
    if (provider != null) {
      return provider();
    }
    final base = await getApplicationSupportDirectory();
    final dir = Directory(
      '${base.path}${Platform.pathSeparator}nexora_scheduled_media',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Copia um stream de mídia selecionada para o diretório seguro de staging local
  /// para garantir disponibilidade no horário futuro de disparo, mesmo após reiniciar o app.
  Future<({String stagedPath, int size, String? inlinePreviewBase64})>
  stageMediaStream({
    required String scheduleId,
    required String originalName,
    required Stream<List<int>> byteStream,
    required ScheduledMediaKind kind,
  }) async {
    final dir = await _resolveStagingDir();
    final safeName = originalName
        .split(RegExp(r'[/\\]'))
        .last
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final file = File(
      '${dir.path}${Platform.pathSeparator}${scheduleId}_$safeName',
    );
    final sink = file.openWrite();
    var written = 0;
    try {
      await for (final chunk in byteStream) {
        sink.add(chunk);
        written += chunk.length;
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    String? previewBase64;
    if (kind == ScheduledMediaKind.image && written > 0 && written <= 25 * 1024 * 1024) {
      try {
        final rawBytes = await file.readAsBytes();
        previewBase64 = await compute(_generateCompactImageThumb, rawBytes);
      } catch (_) {}
    }

    return (
      stagedPath: file.path,
      size: written,
      inlinePreviewBase64: previewBase64,
    );
  }

  /// Carrega as mensagens salvas no disco.
  Future<void> load() async {
    try {
      final raw = await _prefs.getString(_storageKey);
      _messages.clear();
      _notifiedIds.clear();
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map<String, dynamic>) {
              _messages.add(ScheduledMessage.fromMap(item));
            } else if (item is Map) {
              _messages.add(
                ScheduledMessage.fromMap(Map<String, dynamic>.from(item)),
              );
            }
          }
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Erro ao carregar mensagens agendadas: $e');
    }
  }

  Future<void> _save() async {
    try {
      final list = _messages.map((m) => m.toMap()).toList();
      await _prefs.setString(_storageKey, jsonEncode(list));
      notifyListeners();
    } catch (e) {
      debugPrint('Erro ao salvar mensagens agendadas: $e');
    }
  }

  /// Agenda uma nova mensagem (Texto, Imagem, Vídeo ou Áudio).
  Future<void> scheduleMessage(ScheduledMessage message) async {
    _messages.removeWhere((m) => m.id == message.id);
    _notifiedIds.remove(message.id);
    _messages.add(message);
    await _save();
  }

  /// Cancela o agendamento e remove arquivo temporário se não utilizado.
  Future<void> cancelMessage(String id, {bool deleteStagedFile = true}) async {
    final index = _messages.indexWhere((m) => m.id == id);
    if (index == -1) return;
    final removed = _messages.removeAt(index);
    _notifiedIds.remove(id);
    _inFlightIds.remove(id);
    await _save();

    if (deleteStagedFile && removed.hasStagedFile) {
      try {
        final f = File(removed.mediaFilePath!);
        if (await f.exists()) await f.delete();
      } catch (_) {}
    }
  }

  /// Altera o horário agendado de uma mensagem (e limpa estado de espera).
  Future<void> rescheduleMessage(String id, DateTime newTime) async {
    final index = _messages.indexWhere((m) => m.id == id);
    if (index != -1) {
      _notifiedIds.remove(id);
      _messages[index] = _messages[index].copyWith(
        scheduledFor: newTime,
        waitingForPeer: false,
      );
      await _save();
    }
  }

  /// Atualiza o estado para aguardando conexão P2P quando o horário chega offline.
  Future<void> markWaitingForPeer(String id) async {
    final index = _messages.indexWhere((m) => m.id == id);
    if (index != -1 && !_messages[index].waitingForPeer) {
      _messages[index] = _messages[index].copyWith(waitingForPeer: true);
      await _save();
    }
  }

  /// Marca uma mensagem agendada como enviada/concluída, preservando o arquivo local
  /// para pré-visualização no histórico local / cofre da conversa.
  Future<void> markAsSent(String id) async {
    await cancelMessage(id, deleteStagedFile: false);
  }

  void _startTimer() {
    _ticker?.cancel();
    _ticker = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _checkDueMessages(),
    );
  }

  void _checkDueMessages() {
    if (_messages.isEmpty) return;
    final now = DateTime.now();
    final due = _messages
        .where((m) => !m.scheduledFor.isAfter(now) && !_inFlightIds.contains(m.id))
        .toList();

    for (final message in due) {
      if (!message.waitingForPeer) {
        _dueMessagesController.add(message);
      }

      // Dispara notificação apenas uma vez por agendamento vencido
      if (_notifiedIds.add(message.id)) {
        final s = SettingsService.instance.settings;
        if (s.scheduledMessagesNotification && s.notificationsEnabled) {
          NotificationService.instance.pushNotification(
            PushNotificationItem(
              id: 'sched_${message.id}',
              title: '🕒 Agendamento Pronto (${message.mediaKind.label})',
              body: message.summaryLabel,
              type: NotificationType.message,
              createdAt: DateTime.now(),
              conversationId: message.conversationId,
            ),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _dueMessagesController.close();
    super.dispose();
  }
}
