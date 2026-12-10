import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexora/src/models/conversation.dart';
import 'package:nexora/src/models/community_room.dart' show CommunityRoomChange;
import 'package:nexora/src/models/message.dart' as stored;
import 'package:nexora/src/models/protected_content.dart';
import 'package:nexora/src/models/scheduled_message.dart';
import 'package:nexora/src/services/background_connection_service.dart';
import 'package:nexora/src/services/conversation_connection_service.dart';
import 'package:nexora/src/services/conversation_tabs_service.dart';
import 'package:nexora/src/services/file_transfer_service.dart';
import 'package:nexora/src/services/group_invitation_service.dart';
import 'package:nexora/src/services/local_data_service.dart';
import 'package:nexora/src/services/message_service.dart';
import 'package:nexora/src/services/p2p_connection_service.dart';
import 'package:nexora/src/services/permission_service.dart';
import 'package:nexora/src/services/scheduled_message_service.dart';
import 'package:nexora/src/services/settings_services.dart';
import 'package:nexora/src/utils/qr_code.dart';
import 'package:nexora/src/views/widgets/app_theme.dart';
import 'package:nexora/src/views/widgets/call_panel.dart';
import 'package:nexora/src/views/widgets/chat_wallpaper.dart';
import 'package:nexora/src/views/widgets/community_channels_bar.dart';
import 'package:nexora/src/views/widgets/community_room_editor.dart';
import 'package:nexora/src/views/widgets/confirmation_dialog.dart';
import 'package:nexora/src/views/widgets/connection_assistant_card.dart';
import 'package:nexora/src/views/widgets/crypto_avatar.dart';
import 'package:nexora/src/views/widgets/message_reactions_view.dart';
import 'package:nexora/src/views/widgets/pinned_messages_bar.dart';
import 'package:nexora/src/views/widgets/poll_widget.dart';
import 'package:nexora/src/views/widgets/protected_content_bubble.dart';
import 'package:nexora/src/views/widgets/reply_snippet_widget.dart';
import 'package:nexora/src/views/widgets/safety_numbers_dialog.dart';
import 'package:nexora/src/views/widgets/security_hud.dart';
import 'package:nexora/src/views/widgets/stealth_blur.dart';
import 'package:nexora/src/views/widgets/view_once_bubble.dart';
import 'package:nexora/src/views/widgets/voice_message_bubble.dart';
import 'package:nexora/src/views/widgets/checklist_widget.dart';
import 'package:nexora/src/views/widgets/media_message_bubble.dart';
import 'package:nexora/src/views/widgets/rich_message_text.dart';
import 'package:nexora/src/views/widgets/schedule_composer_sheet.dart';
import 'package:nexora/src/views/widgets/sketch_canvas_widget.dart';
import 'package:uuid/uuid.dart';

class P2PChatPage extends StatefulWidget {
  const P2PChatPage({
    super.key,
    required this.conversationTitle,
    required this.conversation,
    this.isTabMode = false,
  });
  final String conversationTitle;
  final Conversation conversation;
  final bool isTabMode;

  @override
  State<P2PChatPage> createState() => _P2PChatPageState();
}

class _P2PChatPageState extends State<P2PChatPage> {
  final _background = BackgroundConnectionService();
  final _user = LocalDataService.instance;
  final _settings = SettingsService.instance;
  final _scheduledService = ScheduledMessageService.instance;

  bool _busy = false;
  late bool _wasBlocked;
  bool _searching = false;
  bool _obscureSignaling = true;
  String _query = '';
  bool _clearAfterAction = false;
  bool _showConnection = true;
  bool _sending = false;
  bool _sendingFile = false;
  DecryptedMessage? _replyingTo;
  String _activeChannel = 'geral';
  bool _viewOnceMode = false;
  ContentWarning? _contentWarning;
  int? _ephemeralTimerSeconds;
  DateTime? _lastCommunitySentAt;

  Timer? _retentionTimer;
  Timer? _persistDebounceTimer;
  final List<DecryptedMessage> _messages = [];
  final _historyRecords = <String, String>{};
  final _historyDeletions = <String, DecryptedMessage>{};
  List<DecryptedMessage>? _pinnedMessages;
  List<DecryptedMessage>? _filteredMessages;
  List<CommunityRoomChange>? _seenRoomChanges;
  (String, String?)? _messageFilter;
  bool _scrollPending = false;
  ProtectedTransfer? _latestProtected;
  late final ConversationConnectionService _connection;
  final ScrollController _scrollController = ScrollController();
  late final StreamSubscription<DecryptedMessage> _messageSubscription;
  StreamSubscription<ScheduledMessage>? _scheduledSub;
  StreamSubscription<
      ({String checklistId, int itemIndex, String actorId, bool checked})>?
  _checklistSub;
  bool _showJumpToBottom = false;
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _signalingController = TextEditingController();

  bool get _isBlocked => widget.conversation.isSavedMessages
      ? false
      : (widget.conversation.isGroup
          ? _connection.peerKeys.any(_user.isBlocked)
          : _user.isBlocked(_connection.remotePublicKey));

  String? get _sendChannel =>
      widget.conversation.isCommunity || widget.conversation.channels.isNotEmpty
      ? _activeChannel
      : null;

  Conversation? get _currentConversation => _user.conversations
      .where((item) => item.id == widget.conversation.id)
      .firstOrNull;

  @override
  void initState() {
    super.initState();
    _activeChannel = widget.conversation.channels.isNotEmpty
        ? widget.conversation.channels.first
        : 'geral';
    _ephemeralTimerSeconds = widget.conversation.ephemeralRetentionSeconds;
    _settings.addListener(_preferencesChanged);
    _scheduledService.addListener(_refreshScheduled);
    _scheduledSub = _scheduledService.onDueMessage.listen((dueMsg) {
      if (mounted && dueMsg.conversationId == widget.conversation.id) {
        _dispatchScheduledMessage(dueMsg);
      }
    });
    _retentionTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _pruneMessages(),
    );
    if (widget.conversation.isSavedMessages) {
      _showConnection = false;
    }
    _connection = ConversationConnectionService(
      conversation: widget.conversation,
      connectionTimeoutSeconds: _settings.settings.connectionTimeoutSeconds,
      localUserId: _user.currentUser.id,
      historySnapshot: () => _historyRecords,
      currentConversation: () => _currentConversation,
      onRoomChange: (change) => _user.applyCommunityRoomChange(
        widget.conversation.id, change,
      ),
      onNotice: (text) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(text)));
        }
      },
    );
    _connection.addListener(_refresh);
    _scrollController.addListener(_onScrollChanged);
    _checklistSub = _connection.checklistUpdates.listen(_applyChecklistUpdate);
    _wasBlocked = _isBlocked;
    _user.addListener(_contactChanged);
    for (final saved in widget.conversation.messages) {
      final message = DecryptedMessage(
        id: saved.historyId ?? saved.messageId.toString(),
        historyRecord: saved.historyRecord,
        historyDeleted: saved.historyDeleted,
        conversationId: saved.sessionId,
        senderId: saved.senderId,
        content: saved.textMsg,
        sentAt: saved.sentAt,
        receivedAt: saved.receivedAt,
        replyToId: saved.replyToId,
        replySnippet: saved.replySnippet,
        replySender: saved.replySender,
        mediaType: saved.mediaType,
        audioDurationSeconds: saved.audioDurationSeconds,
        audioWaveform: saved.audioWaveform,
        reactions: saved.reactions,
        isPinned: saved.isPinned,
        isStarred: saved.isStarred,
        channel: saved.channel,
        pollQuestion: saved.pollQuestion,
        pollOptions: saved.pollOptions,
        pollVotes: saved.pollVotes,
        isViewOnce: saved.isViewOnce,
        viewedAt: saved.viewedAt,
        ephemeralSeconds: saved.ephemeralSeconds,
        checklistId: saved.checklistId,
        checklistTitle: saved.checklistTitle,
        checklistItems: saved.checklistItems,
        checklistDone: saved.checklistDone,
        sketchData: saved.sketchData,
        mediaFilePath: saved.mediaFilePath,
        mediaFileName: saved.mediaFileName,
        mediaFileSize: saved.mediaFileSize,
        mediaPreviewBase64: saved.mediaPreviewBase64,
      );
      final record = message.historyRecord;
      if (message.historyDeleted && record != null) {
        final key = ConversationConnectionService.historyDeletionKey(
          message.senderId, message.id,
        );
        _historyDeletions[key] = message;
        _historyRecords[key] = record;
        continue;
      }
      if (record != null) _historyRecords[message.id] = record;
      _messages.add(message);
    }
    _messages.sort((left, right) => left.sentAt.compareTo(right.sentAt));
    final loadedCount = _messages.length;
    _trimMessages();
    if (_messages.length != loadedCount) _schedulePersistHistory();
    _messageSubscription = _connection.messages.listen(
      (message) {
        if (!mounted) return;
        final record = message.historyRecord;
        final deletionKey = ConversationConnectionService.historyDeletionKey(
          message.senderId, message.id,
        );
        if (_historyDeletions.containsKey(deletionKey)) return;
        if (message.historyDeleted && record != null) {
          _historyDeletions[deletionKey] = message;
          _historyRecords[deletionKey] = record;
          setState(() {
            _messages.removeWhere((item) {
              if (item.id != message.id || item.senderId != message.senderId) {
                return false;
              }
              _historyRecords.remove(item.id);
              if (_replyingTo?.id == item.id) _replyingTo = null;
              return true;
            });
          });
          _schedulePersistHistory();
          return;
        }
        if (record != null) {
          if (_historyRecords.containsKey(message.id)) return;
          final minutes = _settings.settings.localRetentionMinutes;
          if (minutes > 0 &&
              message.receivedAt.isBefore(DateTime.now().subtract(Duration(minutes: minutes)))) {
            return;
          }
          _historyRecords[message.id] = record;
        }
        final fromMe = message.senderId == _user.currentUser.id;
        final followLatest = fromMe ||
            !_scrollController.hasClients ||
            _scrollController.position.extentAfter <= 96;
        setState(() {
          _insertMessage(message);
          _trimMessages();
        });
        _schedulePersistHistory();
        if (widget.isTabMode && !fromMe && !message.replayed) {
          ConversationTabsService.instance.incrementTabUnread(widget.conversation.id);
        }
        if (followLatest && !message.replayed) _scrollToLatest();
      },
        onError: (Object error) {
        if (mounted) _showError(error);
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _flushDueScheduledIfReady();
    });
  }

  @override
  void dispose() {
    _settings.removeListener(_preferencesChanged);
    _scheduledService.removeListener(_refreshScheduled);
    _scheduledSub?.cancel();
    _checklistSub?.cancel();
    _scrollController.removeListener(_onScrollChanged);
    _retentionTimer?.cancel();
    if (_persistDebounceTimer?.isActive ?? false) {
      _persistDebounceTimer!.cancel();
      unawaited(_persistHistory());
    }
    unawaited(_stopBackground());
    _user.removeListener(_contactChanged);
    _connection.removeListener(_refresh);
    unawaited(_messageSubscription.cancel());
    unawaited(_connection.close());
    _signalingController.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _stopBackground() async {
    try {
      await _background.stop();
    } catch (_) {
      if (mounted) {
        _showError(
          StateError('Não foi possível encerrar o serviço de conexão.'),
        );
      }
    }
  }

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final shouldShow = _scrollController.position.extentAfter > 260;
    if (shouldShow != _showJumpToBottom && mounted) {
      setState(() => _showJumpToBottom = shouldShow);
    }
  }

  void _scrollToLatest() {
    if (_scrollPending) return;
    _scrollPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollPending = false;
      if (!mounted || !_scrollController.hasClients) return;
      if (widget.isTabMode &&
          ConversationTabsService.instance.activeTab.id != widget.conversation.id) {
        return;
      }
      final target = _scrollController.position.maxScrollExtent;
      if (!_settings.settings.animationsEnabled ||
          MediaQuery.disableAnimationsOf(context)) {
        _scrollController.jumpTo(target);
        return;
      }
      unawaited(_scrollController.animateTo(
        target,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      ));
    });
  }

  void _refreshScheduled() {
    if (mounted) setState(() {});
  }

  void _invalidateMessageLists() {
    _pinnedMessages = null;
    _filteredMessages = null;
  }

  List<DecryptedMessage> _visibleMessages(String? channel) {
    if (_query.isEmpty && channel == null) return _messages;
    final filter = (_query, channel);
    if (_messageFilter != filter) {
      _messageFilter = filter;
      _filteredMessages = null;
    }
    return _filteredMessages ??= [
      for (final message in _messages)
        if ((channel == null ||
                _textChannelFor(message.channel) == channel) &&
            (_query.isEmpty || message.content.toLowerCase().contains(_query)))
          message,
    ];
  }

  void _refresh() {
    if (!_busy &&
        !_connection.hasConnectedPeers &&
        (_connection.status == P2PConnectionStatus.disconnected ||
            _connection.status == P2PConnectionStatus.failed)) {
      unawaited(_stopBackground());
      unawaited(_connection.abortFiles());
    }
    if (mounted) {
      final latest = _connection.protectedTransfers.lastOrNull?.key;
      if (latest != null && !identical(_latestProtected, latest)) {
        if (!_scrollController.hasClients ||
            _scrollController.position.extentAfter <= 96 ||
            latest.outgoing) {
          _scrollToLatest();
        }
        if (widget.isTabMode && !latest.outgoing) {
          ConversationTabsService.instance.incrementTabUnread(widget.conversation.id);
        }
      }
      _latestProtected = latest;
      setState(() {
        if (_connection.isConnected) _showConnection = false;
      });
      ConversationTabsService.instance.setTabCallState(
        widget.conversation.id,
        _connection.isInCall,
      );
      _flushDueScheduledIfReady();
    }
  }

  void _flushDueScheduledIfReady() {
    if (_isBlocked || (!widget.conversation.isSavedMessages && !_connection.canSend)) {
      return;
    }
    final dueList = _scheduledService.getDueMessagesForConversation(
      widget.conversation.id,
    );
    if (dueList.isEmpty) return;
    for (final item in dueList) {
      unawaited(_dispatchScheduledMessage(item));
    }
  }

  void _insertMessage(DecryptedMessage message) {
    var start = 0;
    var end = _messages.length;
    while (start < end) {
      final middle = (start + end) ~/ 2;
      if (_messages[middle].sentAt.isAfter(message.sentAt)) {
        end = middle;
      } else {
        start = middle + 1;
      }
    }
    _messages.insert(start, message);
  }

  void _trimMessages() {
    final minutes = _settings.settings.localRetentionMinutes;
    if (minutes <= 0) return;
    final cutoff = DateTime.now().subtract(Duration(minutes: minutes));
    _messages.removeWhere((message) {
      if (!message.receivedAt.isBefore(cutoff)) return false;
      if (message.historyRecord != null) _historyRecords.remove(message.id);
      return true;
    });
  }

  void _pruneMessages() {
    if (!mounted || _settings.settings.localRetentionMinutes <= 0) return;
    final before = _messages.length;
    _trimMessages();
    if (_messages.length != before) {
      setState(() {});
      _schedulePersistHistory();
    }
  }

  void _preferencesChanged() {
    if (!mounted) return;
    final before = _messages.length;
    _trimMessages();
    setState(() {});
    if (_messages.length != before) _schedulePersistHistory();
  }

  void _contactChanged() {
    if (!mounted) return;
    _connection.refreshVoiceMembership();
    final current = _currentConversation;
    final resolved = current?.resolveTextChannel(_activeChannel);
    setState(() {
      if (resolved != null) _activeChannel = resolved;
      if (current != null && !identical(_seenRoomChanges, current.roomChanges)) {
        _seenRoomChanges = current.roomChanges;
        for (var index = 0; index < _messages.length; index++) {
          final message = _messages[index];
          final room = message.channel ?? 'geral';
          final activeName = current.resolveTextChannel(room);
          if (activeName != null && activeName != room) {
            _messages[index] = message.copyWith(channel: activeName);
          }
        }
        _pinnedMessages = null;
      }
      _filteredMessages = null;
    });
    if (_wasBlocked == _isBlocked) return;
    _wasBlocked = _isBlocked;
    setState(() {});
    if (!_isBlocked) return;
    unawaited(_clearLocal());
    if (_busy) {
      _clearAfterAction = true;
    } else {
      unawaited(_runConnectionAction(_connection.disconnect));
    }
  }

  String _textChannelFor(String? channel) =>
      (_currentConversation?.resolveTextChannel(channel ?? 'geral') ??
          channel ?? 'geral').toLowerCase();

  Future<void> _blockContact() async {
    final confirmed = await confirmAction(
      context,
      title: 'Bloquear contato?',
      description:
          'Encerra a conversa, limpa o histórico local e impede novas mensagens desta pessoa neste dispositivo.',
      action: 'Bloquear',
    );
    if (confirmed != true || !mounted) return;
    try {
      await _user.setBlocked(_connection.remotePublicKey, true);
    } catch (_) {
      if (mounted) {
        _showError(StateError('Não foi possível salvar o bloqueio.'));
      }
    }
  }

  void _schedulePersistHistory() {
    _invalidateMessageLists();
    _persistDebounceTimer?.cancel();
    _persistDebounceTimer = Timer(
      const Duration(milliseconds: 250),
      () => unawaited(_persistHistory()),
    );
  }

  Future<void> _persistHistory() async {
    _persistDebounceTimer?.cancel();
    final messages = [..._messages, ..._historyDeletions.values].asMap().entries
        .map(
          (entry) {
            final m = entry.value;
            return stored.Message(
              messageId: int.tryParse(m.id) ?? (entry.key + 1),
              historyId: m.historyRecord == null ? null : m.id,
              historyRecord: m.historyRecord,
              historyDeleted: m.historyDeleted,
              sentAt: m.sentAt,
              textMsg: m.content,
              senderId: m.senderId,
              sessionId: m.conversationId,
              receivedAt: m.receivedAt,
              replyToId: m.replyToId,
              replySnippet: m.replySnippet,
              replySender: m.replySender,
              mediaType: m.mediaType,
              audioDurationSeconds: m.audioDurationSeconds,
              audioWaveform: m.audioWaveform,
              reactions: m.reactions,
              isPinned: m.isPinned,
              isStarred: m.isStarred,
              channel: m.channel == null ? null : _textChannelFor(m.channel),
              pollQuestion: m.pollQuestion,
              pollOptions: m.pollOptions,
              pollVotes: m.pollVotes,
              isViewOnce: m.isViewOnce,
              viewedAt: m.viewedAt,
              ephemeralSeconds: m.ephemeralSeconds,
              checklistId: m.checklistId,
              checklistTitle: m.checklistTitle,
              checklistItems: m.checklistItems,
              checklistDone: m.checklistDone,
              sketchData: m.sketchData,
              mediaFilePath: m.mediaFilePath,
              mediaFileName: m.mediaFileName,
              mediaFileSize: m.mediaFileSize,
              mediaPreviewBase64: m.mediaPreviewBase64,
            );
          },
        )
        .toList(growable: false);
    try {
      await _user.updateHistory(widget.conversation.id, messages);
    } catch (_) {
      if (mounted) {
        _showError(
          StateError(
            'Não foi possível atualizar o histórico no armazenamento seguro.',
          ),
        );
      }
    }
  }

  Future<void> _clearLocal() async {
    setState(() {
      _messages.clear();
      _historyRecords.removeWhere((key, _) => !_historyDeletions.containsKey(key));
      _invalidateMessageLists();
      _query = '';
      _searching = false;
      _messageController.clear();
      _signalingController.clear();
    });
    await _persistHistory();
    await _connection.clearProtectedTransfers();
  }

  Future<void> _confirmClear() async {
    final clear = await confirmAction(
      context,
      title: 'Limpar mensagens locais?',
      description:
          'Remove o histórico deste aparelho. Mensagens compartilhadas podem reaparecer quando você se conectar a quem ainda tem uma cópia.',
      action: 'Limpar',
    );
    if (clear == true && mounted) await _clearLocal();
  }

  Future<void> _runConnectionAction(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on Object catch (error) {
      await _connection.disconnect();
      if (mounted) _showError(error);
    } finally {
      if (_clearAfterAction) {
        await _connection.disconnect();
        if (mounted) await _clearLocal();
        _clearAfterAction = false;
      }
      if (!_connection.hasConnectedPeers &&
          (_connection.status == P2PConnectionStatus.disconnected ||
              _connection.status == P2PConnectionStatus.failed)) {
        await _connection.abortFiles();
        await _stopBackground();
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _prepareSignaling(
    Future<String> Function() prepare, {
    required String copiedNotice,
  }) => _runConnectionAction(() async {
    await _background.start();
    final signaling = await prepare();
    await Clipboard.setData(ClipboardData(text: signaling));
    if (mounted) {
      _signalingController.text = signaling;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(copiedNotice)));
    }
  });

  Future<void> _createOffer() => _prepareSignaling(
    _connection.createOffer,
    copiedNotice:
        'Convite gerado e copiado! Envie ao contato e aguarde a resposta.',
  );

  Future<void> _acceptOffer() => _prepareSignaling(
    () => _connection.acceptOffer(_signalingController.text.trim()),
    copiedNotice:
        'Resposta gerada e copiada! Envie de volta ao contato para conectar.',
  );

  Future<void> _acceptAnswer() => _runConnectionAction(
    () => _connection.acceptAnswer(_signalingController.text.trim()),
  );

  Future<void> _copySignalingData() async {
    if (_signalingController.text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _signalingController.text));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Dados de conexão copiados para a área de transferência.',
          ),
        ),
      );
    }
  }

  Future<void> _pasteSignalingData() async {
    final data = await Clipboard.getData('text/plain');
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) return;
    setState(() {
      _signalingController.text = text;
    });
  }

  Future<void> _startCall({required bool video}) async {
    if (!_connection.canStartCall || _busy || _isBlocked) return;
    try {
      Set<String>? targets;
      if (_isGroupChat) {
        targets = await _showGroupMembers(pickForCall: true);
        if (targets == null || !mounted) return;
      }
      final perm = PermissionService.instance.state;
      if (!perm.microphone || (video && !perm.camera)) {
        final updated = await PermissionService.instance.requestPermissions();
        if (!updated.microphone || (video && !updated.camera)) {
          if (mounted) {
            _showError('Permissões de microfone e câmera são necessárias para chamadas.');
          }
          return;
        }
      }
      if (!mounted) return;
      VideoStreamPreset? preset;
      if (video) {
        preset = await pickVideoStreamPreset(
          context,
          current: VideoStreamPreset.fromId(
            SettingsService.instance.settings.videoStreamingPreset,
          ),
          forScreenShare: false,
          title: 'Resolução da Transmissão de Vídeo',
        );
        if (preset == null) return;
      }
      if (!mounted) return;
      await _connection.startCall(
        video: video,
        preset: preset,
        targetPeers: targets,
      );
    } on Object catch (error) {
      if (mounted) _showError(error);
    }
  }

  bool get _isGroupChat =>
      widget.conversation.isGroup && !widget.conversation.isCommunity;

  Future<Set<String>?> _showGroupMembers({bool pickForCall = false}) {
    final peers = _connection.peerKeys;
    final selected = peers.where(_connection.peerConnected).toSet();
    return showDialog<Set<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => ListenableBuilder(
          listenable: _connection,
          builder: (context, _) {
            final reachable = selected.where(_connection.peerConnected).toSet();
            return AlertDialog(
              title: Text(pickForCall ? 'Quem você quer chamar?' : 'Participantes do grupo'),
              content: SizedBox(
                width: 420,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!pickForCall)
                        const ListTile(
                          leading: Icon(Icons.person_outline_rounded),
                          title: Text('Você'),
                          subtitle: Text('Neste dispositivo'),
                        ),
                      for (final key in peers)
                        if (pickForCall)
                          CheckboxListTile(
                            title: Text(_user.contactName(key)),
                            subtitle: Text(_connection.peerConnected(key)
                                ? 'Conectado' : 'Desconectado'),
                            value: reachable.contains(key),
                            onChanged: !_connection.peerConnected(key) ? null
                                : (checked) => update(() {
                                    if (checked == true) {
                                      selected.add(key);
                                    } else {
                                      selected.remove(key);
                                    }
                                  }),
                          )
                        else
                          ListTile(
                            leading: Icon(_connection.peerConnected(key)
                                ? Icons.link_rounded : Icons.link_off_rounded),
                            title: Text(_user.contactName(key)),
                            subtitle: Text(_connection.peerConnected(key)
                                ? 'Conectado' : 'Desconectado'),
                          ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(pickForCall ? 'Cancelar' : 'Fechar'),
                ),
                if (pickForCall)
                  FilledButton(
                    onPressed: reachable.isEmpty ? null
                        : () => Navigator.of(dialogContext).pop(reachable),
                    child: const Text('Chamar selecionados'),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _showVoiceRooms() async {
    final room = await showDialog<CommunityVoiceRoom>(
      context: context,
      builder: (dialogContext) => ListenableBuilder(
        listenable: _connection,
        builder: (context, _) => AlertDialog(
          title: const Text('Salas de voz'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final room in (_currentConversation ?? widget.conversation).voiceRooms)
                    ListTile(
                      leading: const Icon(Icons.headset_mic_outlined),
                      title: Text(room.label),
                      subtitle: Text(
                        _voiceRoomMembersLabel(room),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      selected: _connection.voiceRoom == room,
                      trailing: IconButton(
                        tooltip: 'Renomear sala de áudio',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: _isBlocked ? null : () => _editVoiceRoom(context, room),
                      ),
                      onTap: _connection.voiceRoom != null ||
                          _connection.isInCall || _isBlocked
                          ? null : () => Navigator.of(dialogContext).pop(room),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: _isBlocked ? null : () => _editVoiceRoom(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Nova sala de áudio'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Fechar'),
            ),
          ],
        ),
      ),
    );
    if (room == null || !mounted || _isBlocked) return;
    try {
      final permissions = PermissionService.instance;
      if (!permissions.state.microphone) {
        final result = await permissions.requestPermissions();
        if (!mounted) return;
        if (!result.microphone) {
          _showError('Permita o uso do microfone para entrar na sala de voz.');
          return;
        }
      }
      if (!_isBlocked) _connection.joinVoiceRoom(room);
    } on Object catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _editVoiceRoom(BuildContext context, [CommunityVoiceRoom? room]) async {
    await showCommunityRoomEditor(
      context,
      voice: true,
      initialName: room?.label,
      save: (name) => _user.editCommunityVoiceRoom(
        widget.conversation.id, name, roomId: room?.name,
      ),
    );
  }

  String _voiceRoomMembersLabel(CommunityVoiceRoom room) {
    final names = _connection.voiceMembers(room).map((key) {
      if (key == _user.currentUser.id) return 'Você';
      final name = _user.contactName(key);
      if (_connection.voiceRoom == room && !_connection.voicePeerActive(key)) {
        return '$name (áudio pendente)';
      }
      return name;
    }).toList();
    return names.isEmpty ? 'Sala vazia' : names.join(', ');
  }

  Widget _buildVoiceRoomBar() {
    final room = _connection.voiceRoom;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        children: [
          if (room == null)
            OutlinedButton.icon(
              onPressed: _isBlocked ? null : _showVoiceRooms,
              icon: const Icon(Icons.headset_mic_outlined, size: 18),
              label: const Text('Salas de voz'),
            )
          else ...[
            IconButton(
              onPressed: _isBlocked ? null : _showVoiceRooms,
              tooltip: 'Salas de voz',
              icon: const Icon(Icons.headset_mic_outlined),
            ),
            Expanded(
              child: Text(
                '${room.label} · ${_connection.voiceMembers(room).length} na sala',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              onPressed: () => _runChatAction(_connection.toggleVoiceRoomMute),
              tooltip: _connection.voiceMuted ? 'Ativar microfone' : 'Silenciar microfone',
              icon: Icon(_connection.voiceMuted ? Icons.mic_off_outlined : Icons.mic_outlined),
            ),
            IconButton(
              onPressed: () => _runChatAction(_connection.leaveVoiceRoom),
              tooltip: 'Sair da sala de voz',
              icon: const Icon(Icons.call_end_rounded),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _runChatAction(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _startOrToggleScreenShare() async {
    if (_busy || _isBlocked || !_connection.hasConnectedPeers ||
        _connection.voiceRoom != null || _connection.hasVoiceRoomCall) return;
    try {
      if (_connection.isInCall) {
        if (_connection.isScreenSharing) {
          await _connection.stopScreenShare();
        } else {
          final picked = await pickScreenShareSource(context);
          if (!picked.proceed || !mounted) return;
          final preset = await pickVideoStreamPreset(
            context,
            current: _connection.currentVideoPreset,
            forScreenShare: true,
            title: 'Resolução do Compartilhamento de Tela',
          );
          if (preset == null) return;
          await _connection.setVideoQuality(preset);
          await _connection.toggleScreenShare(source: picked.source);
        }
        return;
      }
      final picked = await pickScreenShareSource(context);
      if (!picked.proceed || !mounted) return;
      final preset = await pickVideoStreamPreset(
        context,
        current: VideoStreamPreset.fromId(
          SettingsService.instance.settings.videoStreamingPreset,
        ),
        forScreenShare: true,
        title: 'Resolução da Transmissão de Tela',
      );
      if (preset == null) return;
      await _connection.startCall(
        video: true,
        screenShare: true,
        screenSource: picked.source,
        preset: preset,
      );
    } on Object catch (error) {
      if (mounted) _showError(error);
    }
  }

  Future<void> _sendFile() async {
    if (_sendingFile || _busy || _isBlocked || !_connection.hasConnectedPeers) {
      return;
    }
    final warning = _contentWarning;
    final channel = _sendChannel;
    final proceed = await confirmAction(
      context,
      title: widget.conversation.isGroup
          ? 'Enviar arquivo ao grupo'
          : 'Enviar arquivo',
      description: warning == null
          ? 'Recomendamos enviar apenas arquivos .safe para ajudar a preservar sua privacidade. Qualquer formato é aceito, sem limite de tamanho imposto pelo app; o envio depende do espaço disponível e da conexão. Cada destinatário conectado escolherá onde salvar.'
          : 'O arquivo receberá a marcação ${warning.label}. Cada destinatário precisará aceitar o download.',
      action: 'Escolher arquivo',
    );
    if (proceed != true || !mounted) return;
    setState(() => _sendingFile = true);
    try {
      final sent = await _connection.pickAndSendFile(warning: warning, channel: channel);
      if (sent && mounted && warning != null && _contentWarning == warning) {
        setState(() => _contentWarning = null);
      }
    } on Object catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _sendingFile = false);
    }
  }

  Future<void> _sendMessage() async {
    if (_sending || _busy) return;
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    if (widget.conversation.isCommunity && _settings.settings.communitySlowModeSeconds > 0) {
      if (_lastCommunitySentAt != null) {
        final elapsed = DateTime.now().difference(_lastCommunitySentAt!).inSeconds;
        final waitSeconds = _settings.settings.communitySlowModeSeconds;
        if (elapsed < waitSeconds) {
          final remaining = waitSeconds - elapsed;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('⏳ Modo lento ativo nesta comunidade: aguarde ${remaining}s para enviar outra mensagem.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
      }
      _lastCommunitySentAt = DateTime.now();
    }

    if (_settings.settings.hapticFeedback) {
      HapticFeedback.lightImpact();
    }

    setState(() => _sending = true);
    final reply = _replyingTo;
    final ch = _sendChannel;
    final warning = _contentWarning;
    final isViewOnce = _viewOnceMode;
    final ephSeconds = _ephemeralTimerSeconds;

    try {
      final replySender = reply != null
          ? (reply.senderId == _user.currentUser.id
              ? 'Você'
              : _user.contactName(reply.senderId))
          : null;

      if (warning != null) {
        _connection.sendProtectedText(text: text, warning: warning, channel: ch);
      } else {
        await _dispatchTextMessage(
          text: text,
          replyToId: reply?.id,
          replySnippet: reply?.content,
          replySender: replySender,
          channel: ch,
          isViewOnce: isViewOnce,
          ephemeralSeconds: ephSeconds,
        );
      }

      if (mounted) {
        _messageController.clear();
        setState(() {
          _replyingTo = null;
          _viewOnceMode = false;
          if (_contentWarning == warning) _contentWarning = null;
        });
      }
    } on Object catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _dispatchTextMessage({
    required String text,
    String? replyToId,
    String? replySnippet,
    String? replySender,
    String? channel,
    bool isViewOnce = false,
    int? ephemeralSeconds,
  }) async {
    if (widget.conversation.isSavedMessages) {
      final id = '${DateTime.now().millisecondsSinceEpoch}';
      final now = DateTime.now();
      final msg = DecryptedMessage(
        id: id,
        conversationId: widget.conversation.id,
        senderId: _user.currentUser.id,
        content: text,
        sentAt: now,
        replyToId: replyToId,
        replySnippet: replySnippet,
        replySender: replySender,
        channel: channel,
        isViewOnce: isViewOnce,
        ephemeralSeconds: ephemeralSeconds,
      );
      if (mounted) {
        setState(() {
          _insertMessage(msg);
        });
      }
      _schedulePersistHistory();
    } else {
      final richPayload = jsonEncode({
        'nx_type': 'rich',
        'text': text,
        if (replyToId != null) 'replyToId': replyToId,
        if (replySnippet != null) 'replySnippet': replySnippet,
        if (replySender != null) 'replySender': replySender,
        if (channel != null) 'channel': channel,
        if (isViewOnce) 'isViewOnce': true,
        if (ephemeralSeconds != null) 'ephemeralSeconds': ephemeralSeconds,
      });
      await _connection.sendMessage(richPayload);
    }
  }

  Future<void> _dispatchScheduledMessage(
    ScheduledMessage dueMsg, {
    bool fromQueue = true,
  }) async {
    if (_scheduledService.isInFlight(dueMsg.id)) return;
    if (_isBlocked) return;

    final canDeliver =
        widget.conversation.isSavedMessages || _connection.canSend;
    if (!canDeliver) {
      if (fromQueue) {
        await _scheduledService.markWaitingForPeer(dueMsg.id);
      } else if (mounted) {
        _showError(
          StateError('Conecte-se ao participante para enviar esta mídia agora.'),
        );
      }
      return;
    }

    _scheduledService.markInFlight(dueMsg.id, true);
    try {
      switch (dueMsg.mediaKind) {
        case ScheduledMediaKind.text:
          await _dispatchTextMessage(
            text: dueMsg.content,
            replyToId: dueMsg.replyToId,
            replySnippet: dueMsg.replySnippet,
            replySender: dueMsg.replySender,
            channel: dueMsg.channel,
            isViewOnce: dueMsg.isViewOnce,
            ephemeralSeconds: dueMsg.ephemeralSeconds,
          );
        case ScheduledMediaKind.audio when dueMsg.isVoiceNote:
          await _dispatchScheduledVoiceNote(dueMsg);
        case ScheduledMediaKind.image:
        case ScheduledMediaKind.video:
        case ScheduledMediaKind.audio:
          await _dispatchScheduledMediaFile(dueMsg);
      }

      if (fromQueue) {
        await _scheduledService.markAsSent(dueMsg.id);
      }
      if (mounted) {
        if (_settings.settings.hapticFeedback) {
          HapticFeedback.lightImpact();
        }
        _scrollToLatest();
        if (fromQueue) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '🕒 Agendamento enviado (${dueMsg.mediaKind.label}): ${dueMsg.summaryLabel}',
              ),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      debugPrint('Falha ao disparar agendamento (${dueMsg.mediaKind.id}): $e');
      if (fromQueue) {
        await _scheduledService.markWaitingForPeer(dueMsg.id);
      } else if (mounted) {
        _showError(e);
      }
    } finally {
      _scheduledService.markInFlight(dueMsg.id, false);
    }
  }

  Future<void> _dispatchScheduledVoiceNote(ScheduledMessage item) async {
    final now = DateTime.now();
    final duration = item.audioDurationSeconds ?? 12;
    final waveform = item.audioWaveform ??
        const [0.3, 0.6, 0.9, 0.4, 0.7, 1.0, 0.5, 0.8, 0.4, 0.7, 0.9, 0.5];

    if (widget.conversation.isSavedMessages) {
      final msg = DecryptedMessage(
        id: '${now.millisecondsSinceEpoch}',
        conversationId: widget.conversation.id,
        senderId: _user.currentUser.id,
        content: item.content,
        sentAt: now,
        mediaType: 'audio',
        audioDurationSeconds: duration,
        audioWaveform: waveform,
        channel: item.channel,
      );
      if (mounted) setState(() => _insertMessage(msg));
      _schedulePersistHistory();
    } else {
      final payload = jsonEncode({
        'nx_type': 'rich',
        'text': item.content,
        'mediaType': 'audio',
        'audioDurationSeconds': duration,
        'audioWaveform': waveform,
        if (item.channel != null) 'channel': item.channel,
      });
      await _connection.sendMessage(payload);
    }
  }

  Future<void> _dispatchScheduledMediaFile(ScheduledMessage item) async {
    final path = item.mediaFilePath;
    if (path == null || path.trim().isEmpty) {
      throw StateError('Arquivo de mídia agendado ausente.');
    }
    final file = File(path);
    if (!await file.exists()) {
      throw StateError('O arquivo agendado não existe mais no dispositivo.');
    }
    final wireMediaType = switch (item.mediaKind) {
      ScheduledMediaKind.image => 'image',
      ScheduledMediaKind.video => 'video',
      ScheduledMediaKind.audio => 'audio_file',
      ScheduledMediaKind.text => 'file',
    };
    final now = DateTime.now();
    final fileSize = item.mediaFileSize ?? await file.length();
    final fileName = item.mediaFileName ?? file.uri.pathSegments.last;

    if (widget.conversation.isSavedMessages) {
      final msg = DecryptedMessage(
        id: '${now.millisecondsSinceEpoch}',
        conversationId: widget.conversation.id,
        senderId: _user.currentUser.id,
        content: item.content,
        sentAt: now,
        mediaType: wireMediaType,
        mediaFilePath: path,
        mediaFileName: fileName,
        mediaFileSize: fileSize,
        mediaPreviewBase64: item.inlinePreviewBase64,
        channel: item.channel,
      );
      if (mounted) setState(() => _insertMessage(msg));
      _schedulePersistHistory();
      return;
    }

    // 1) Transfere o arquivo original completo via FileTransferService P2P
    await _connection.sendLocalFile(file, fileName: fileName);

    // 2) Envia o cartão rico / miniatura no chat criptografado
    final richPayload = jsonEncode({
      'nx_type': 'rich',
      'text': item.content,
      'mediaType': wireMediaType,
      'mediaFileName': fileName,
      'mediaFileSize': fileSize,
      if (item.inlinePreviewBase64 != null)
        'mediaPreviewBase64': item.inlinePreviewBase64,
      if (item.channel != null) 'channel': item.channel,
    });
    await _connection.sendMessage(richPayload);

    // Anexa o caminho local na última mensagem emitida por nós para reprodução local imediata
    if (mounted) {
      final idx = _messages.lastIndexWhere(
        (m) =>
            m.senderId == _user.currentUser.id &&
            m.mediaType == wireMediaType &&
            m.mediaFileName == fileName,
      );
      if (idx != -1) {
        setState(() {
          _messages[idx] = _messages[idx].copyWith(mediaFilePath: path);
        });
        _schedulePersistHistory();
      }
    }
  }

  Future<void> _showScheduleSendDialog({
    ScheduledMediaKind initialKind = ScheduledMediaKind.text,
  }) async {
    if (_settings.settings.hapticFeedback) {
      HapticFeedback.selectionClick();
    }
    final reply = _replyingTo;
    final isComm =
        widget.conversation.isCommunity || widget.conversation.channels.isNotEmpty;
    final ch = isComm ? _activeChannel : null;
    final replySender = reply != null
        ? (reply.senderId == _user.currentUser.id
            ? 'Você'
            : _user.contactName(reply.senderId))
        : null;
    final canSendNow =
        (widget.conversation.isSavedMessages || _connection.canSend) &&
        !_busy &&
        !_isBlocked;

    final draftText = _messageController.text.trim();
    final outcome = await showScheduleMessageComposer(
      context,
      conversationId: widget.conversation.id,
      initialText: draftText,
      initialKind: initialKind,
      replyToId: reply?.id,
      replySnippet: reply?.content,
      replySender: replySender,
      channel: ch,
      isViewOnce: _viewOnceMode,
      ephemeralSeconds: _ephemeralTimerSeconds,
      allowSendNow: canSendNow,
      hapticFeedback: _settings.settings.hapticFeedback,
    );

    if (outcome == null || !mounted) return;
    if (draftText.isNotEmpty) {
      _messageController.clear();
    }
    setState(() {
      _replyingTo = null;
      _viewOnceMode = false;
    });

    if (outcome.sendNow && outcome.message != null) {
      await _dispatchScheduledMessage(outcome.message!, fromQueue: false);
      return;
    }

    if (outcome.scheduled && outcome.message != null) {
      final dt = outcome.message!.scheduledFor;
      final timeStr =
          '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')} às ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '🕒 ${outcome.message!.mediaKind.label} agendado(a) para $timeStr!',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showScheduledMessagesSheet() {
    final canDispatch =
        (widget.conversation.isSavedMessages || _connection.canSend) &&
        !_isBlocked;
    unawaited(
      showScheduledQueueSheet(
        context,
        conversationId: widget.conversation.id,
        onDispatchNow: canDispatch
            ? (item) => _dispatchScheduledMessage(item, fromQueue: true)
            : null,
        onCreateNew: _isBlocked ? null : _showScheduleSendDialog,
      ),
    );
  }

  Widget _buildScheduledMessagesBar() {
    final scheduled = _scheduledService.getMessagesForConversation(
      widget.conversation.id,
    );
    if (scheduled.isEmpty) return const SizedBox.shrink();

    final colors = Theme.of(context).colorScheme;
    final hasWaiting = scheduled.any((m) => m.waitingForPeer);
    final next = scheduled.first;
    final nextDt = next.scheduledFor;
    final nextStr =
        '${nextDt.hour.toString().padLeft(2, '0')}:${nextDt.minute.toString().padLeft(2, '0')}';
    final kinds = scheduled.map((m) => m.mediaKind.label).toSet().join(', ');
    final accent = hasWaiting ? Colors.amber : colors.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .12),
        border: Border(
          bottom: BorderSide(color: accent.withValues(alpha: .28)),
        ),
      ),
      child: Row(
        children: [
          Icon(
            hasWaiting
                ? Icons.hourglass_top_rounded
                : Icons.schedule_send_rounded,
            size: 17,
            color: accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              hasWaiting
                  ? '${scheduled.length} agendamento(s) ($kinds) • Aguardando conexão P2P'
                  : '${scheduled.length} agendado(s) ($kinds) • Próximo: $nextStr',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ),
          TextButton(
            onPressed: _showScheduledMessagesSheet,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Fila / Editar', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Future<void> _sendVoiceMemo() async {
    if (_sending || _busy) return;
    if (!PermissionService.instance.state.microphone) {
      final updated = await PermissionService.instance.requestPermissions();
      if (!updated.microphone) {
        if (mounted) _showError('Permissão de microfone necessária para enviar áudios.');
        return;
      }
    }
    setState(() => _sending = true);

    try {
      final now = DateTime.now();
      const duration = 12;
      const waveform = [0.3, 0.6, 0.9, 0.4, 0.7, 1.0, 0.5, 0.8, 0.4, 0.7, 0.9, 0.5];

      if (widget.conversation.isSavedMessages) {
        final id = '${now.millisecondsSinceEpoch}';
        final msg = DecryptedMessage(
          id: id,
          conversationId: widget.conversation.id,
          senderId: _user.currentUser.id,
          content: 'Nota de áudio (${duration}s)',
          sentAt: now,
          mediaType: 'audio',
          audioDurationSeconds: duration,
          audioWaveform: waveform,
        );
        setState(() => _insertMessage(msg));
        _schedulePersistHistory();
      } else {
        final payload = jsonEncode({
          'nx_type': 'rich',
          'text': 'Nota de áudio (${duration}s)',
          'mediaType': 'audio',
          'audioDurationSeconds': duration,
          'audioWaveform': waveform,
        });
        await _connection.sendMessage(payload);
      }
    } on Object catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _toggleReaction(DecryptedMessage msg, String emoji) async {
    final msgId = int.tryParse(msg.id);
    if (msgId == null) return;
    final currentUserId = _user.currentUser.id;

    final currentReactions = Map<String, List<String>>.from(
      msg.reactions.map((k, v) => MapEntry(k, List<String>.from(v))),
    );
    final users = currentReactions[emoji] ?? [];
    if (users.contains(currentUserId)) {
      users.remove(currentUserId);
      if (users.isEmpty) {
        currentReactions.remove(emoji);
      } else {
        currentReactions[emoji] = users;
      }
    } else {
      users.add(currentUserId);
      currentReactions[emoji] = users;
    }

    final index = _messages.indexWhere((m) => m.id == msg.id);
    if (index != -1) {
      setState(() {
        _messages[index] = msg.copyWith(reactions: currentReactions);
      });
      _schedulePersistHistory();
    }
    await _user.toggleMessageReaction(
      widget.conversation.id,
      msgId,
      emoji,
      currentUserId,
    );
  }

  Future<void> _togglePinMessage(DecryptedMessage msg) async {
    final msgId = int.tryParse(msg.id);
    if (msgId == null) return;

    final index = _messages.indexWhere((m) => m.id == msg.id);
    if (index != -1) {
      setState(() {
        _messages[index] = msg.copyWith(isPinned: !msg.isPinned);
      });
      _schedulePersistHistory();
    }
    await _user.togglePinMessage(widget.conversation.id, msgId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg.isPinned ? 'Mensagem desafixada.' : 'Mensagem fixada no topo.'),
        ),
      );
    }
  }

  Future<void> _toggleStarMessage(DecryptedMessage msg) async {
    final msgId = int.tryParse(msg.id);
    if (msgId == null) return;

    final index = _messages.indexWhere((m) => m.id == msg.id);
    if (index != -1) {
      setState(() {
        _messages[index] = msg.copyWith(isStarred: !msg.isStarred);
      });
      _schedulePersistHistory();
    }
    await _user.toggleStarMessage(widget.conversation.id, msgId);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg.isStarred ? 'Removida dos favoritos.' : 'Mensagem salva com estrela!'),
        ),
      );
    }
  }

  void _showMessageActions(DecryptedMessage msg) {
    final colors = Theme.of(context).colorScheme;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => SafeArea(
        child: Container(
          margin: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final emoji in MessageReactionsView.quickEmojis)
                      InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () {
                          Navigator.pop(sheetCtx);
                          _toggleReaction(msg, emoji);
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Text(emoji, style: const TextStyle(fontSize: 24)),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.reply_rounded),
                title: const Text('Responder'),
                onTap: _contentWarning != null ? null : () {
                  Navigator.pop(sheetCtx);
                  setState(() => _replyingTo = msg);
                },
              ),
              ListTile(
                leading: Icon(msg.isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined),
                title: Text(msg.isPinned ? 'Desafixar mensagem' : 'Fixar no topo'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _togglePinMessage(msg);
                },
              ),
              ListTile(
                leading: Icon(
                  msg.isStarred ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: msg.isStarred ? Colors.amber : null,
                ),
                title: Text(msg.isStarred ? 'Remover estrela' : 'Favoritar mensagem'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _toggleStarMessage(msg);
                },
              ),
              if (msg.senderId == _user.currentUser.id && msg.historyRecord != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded),
                  title: const Text('Apagar para todos'),
                  onTap: () async {
                    Navigator.pop(sheetCtx);
                    final confirmed = await confirmAction(
                      context,
                      title: 'Apagar para todos?',
                      description: 'A exclusão será sincronizada quando os participantes se conectarem.',
                      action: 'Apagar',
                    );
                    if (confirmed != true || !mounted) return;
                    try {
                      await _connection.deleteSharedMessage(msg.id);
                    } catch (error) {
                      if (mounted) _showError(error);
                    }
                  },
                ),
              ListTile(
                leading: const Icon(Icons.copy_rounded),
                title: const Text('Copiar texto'),
                onTap: () async {
                  Navigator.pop(sheetCtx);
                  await Clipboard.setData(ClipboardData(text: msg.content));
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Mensagem copiada.')),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showStarredMessagesDialog() {
    final starred = _messages.where((m) => m.isStarred).toList();
    final colors = Theme.of(context).colorScheme;

    showDialog<void>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.star_rounded, color: Colors.amber, size: 22),
            SizedBox(width: 8),
            Text('Mensagens com Estrela'),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: starred.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'Nenhuma mensagem com estrela nesta conversa.\nToque e segure em uma mensagem para favoritá-la.',
                    textAlign: TextAlign.center,
                  ),
                )
              : ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.55,
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: starred.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (ctx, idx) {
                      final m = starred[idx];
                      final isMe = m.senderId == _user.currentUser.id;
                      final senderName = isMe ? 'Você' : _user.contactName(m.senderId);
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          senderName,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                        subtitle: Text(m.content),
                        trailing: IconButton(
                          icon: const Icon(Icons.star_rounded, color: Colors.amber, size: 20),
                          tooltip: 'Remover estrela',
                          onPressed: () {
                            _toggleStarMessage(m);
                            Navigator.pop(dlgCtx);
                          },
                        ),
                      );
                    },
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportChatDialog() async {
    final text = _user.exportConversationToText(widget.conversation.id);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.download_rounded, size: 22),
            SizedBox(width: 8),
            Text('Exportar Conversa'),
          ],
        ),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'O backup textual da conversa inclui mensagens, remetentes e reações com data e hora.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              Container(
                constraints: const BoxConstraints(maxHeight: 200),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    text,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Fechar'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (ctx.mounted) {
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Backup copiado para a área de transferência!')),
                );
              }
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copiar Backup'),
          ),
        ],
      ),
    );
  }

  void _showSafetyNumbersDialog() {
    showDialog<void>(
      context: context,
      builder: (_) => SafetyNumbersDialog(
        contactName: widget.conversationTitle,
        myPublicKey: _user.currentUser.publicKey,
        peerPublicKey: _connection.remotePublicKey,
        isVerified: widget.conversation.isSafetyVerified,
        onToggleVerified: (val) async {
          await _user.setSafetyVerified(widget.conversation.id, val);
          if (mounted) setState(() {});
        },
      ),
    );
  }

  Future<void> _showContactNotesDialog() async {
    final controller = TextEditingController(
      text: widget.conversation.privateContactNotes ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.note_alt_outlined),
            const SizedBox(width: 8),
            Text('Anotações sobre ${widget.conversationTitle}'),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Estas anotações são salvas somente neste dispositivo e nunca são transmitidas para o contato.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 4,
                maxLength: 500,
                decoration: const InputDecoration(
                  hintText: 'Ex: Colega de trabalho, mora em SP...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      await _user.setPrivateContactNotes(
        widget.conversation.id,
        controller.text.trim(),
      );
    }
  }

  Future<void> _showEphemeralTimerDialog() async {
    final options = [
      (0, 'Desativado'),
      (30, '30 segundos'),
      (300, '5 minutos'),
      (3600, '1 hora'),
      (86400, '24 horas'),
      (604800, '7 dias'),
    ];
    final selected = await showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Mensagens efêmeras (Temporizador)'),
        children: options.map((opt) {
          final isCurr = (_ephemeralTimerSeconds ?? 0) == opt.$1;
          return SimpleDialogOption(
            onPressed: () => Navigator.pop(context, opt.$1),
            child: Row(
              children: [
                Icon(
                  isCurr ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: isCurr ? Theme.of(context).colorScheme.primary : null,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Text(opt.$2),
              ],
            ),
          );
        }).toList(),
      ),
    );
    if (selected != null && mounted) {
      final seconds = selected == 0 ? null : selected;
      setState(() => _ephemeralTimerSeconds = seconds);
      await _user.setEphemeralRetention(widget.conversation.id, seconds);
    }
  }

  void _showCommunityInfo() {
    final colors = Theme.of(context).colorScheme;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final conv = _user.conversations.where((c) => c.id == widget.conversation.id).firstOrNull ??
              widget.conversation;
          final channels = conv.channels.isNotEmpty ? conv.channels : ['geral'];
          final isOwner = conv.creatorId == _user.currentUser.id || conv.adminIds.contains(_user.currentUser.id);

          return DraggableScrollableSheet(
            initialChildSize: 0.85,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            expand: false,
            builder: (context, scrollController) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: ListView(
                controller: scrollController,
                children: [
                  const SizedBox(height: 12),
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Header da Comunidade
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.primary.withValues(alpha: .15),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(Icons.hub_rounded, color: colors.primary, size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              conv.title,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${conv.participantIds.length} participantes • ${channels.length} canais',
                              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (conv.description != null && conv.description!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        conv.description!,
                        style: TextStyle(color: colors.onSurfaceVariant, height: 1.4, fontSize: 13),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Divider(),

                  // Seção: Canais de Tópicos
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.tag_rounded, color: colors.primary, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            'Canais de Tópicos (${channels.length})',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () async {
                          Navigator.pop(sheetCtx);
                          await _showAddChannelDialog();
                        },
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Novo Canal'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.4)),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: channels.map((ch) {
                        final isActive = ch.toLowerCase() == _activeChannel.toLowerCase();
                        final isOnly = channels.length <= 1;

                        return ListTile(
                          dense: true,
                          leading: Icon(
                            Icons.tag_rounded,
                            size: 18,
                            color: isActive ? colors.primary : colors.onSurfaceVariant,
                          ),
                          title: Text(
                            '#$ch',
                            style: TextStyle(
                              fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                              color: isActive ? colors.primary : null,
                            ),
                          ),
                          subtitle: isActive ? const Text('Canal ativo atualmente', style: TextStyle(fontSize: 11)) : null,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!isActive)
                                TextButton(
                                  onPressed: () {
                                    setState(() => _activeChannel = ch);
                                    Navigator.pop(sheetCtx);
                                  },
                                  child: const Text('Entrar'),
                                ),
                              if (isOwner && !isOnly)
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.redAccent),
                                  tooltip: 'Excluir canal',
                                  onPressed: () async {
                                    final confirmed = await confirmAction(
                                      context,
                                      title: 'Excluir canal #$ch?',
                                      description: 'O canal #$ch será removido da comunidade.',
                                      action: 'Excluir',
                                    );
                                    if (confirmed) {
                                      await _user.removeChannelFromConversation(conv.id, ch);
                                      if (_activeChannel.toLowerCase() == ch.toLowerCase()) {
                                        setState(() => _activeChannel = 'geral');
                                      }
                                      setSheetState(() {});
                                    }
                                  },
                                ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),

                  const SizedBox(height: 20),
                  const Divider(),

                  // Seção: Membros e Administradores
                  Row(
                    children: [
                      Icon(Icons.people_outline_rounded, color: colors.primary, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        'Membros da Comunidade (${conv.participantIds.length})',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.4)),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      children: conv.participantIds.map((key) {
                        final isMe = key == _user.currentUser.id;
                        final isCreator = conv.creatorId == key;
                        final isAdmin = conv.adminIds.contains(key);
                        final name = isMe ? 'Você' : _user.contactName(key);

                        return ListTile(
                          dense: true,
                          leading: CryptoAvatar(seedKey: key, title: name, size: 32),
                          title: Row(
                            children: [
                              Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                              const SizedBox(width: 6),
                              if (isCreator)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: Colors.amber.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text('Criador', style: TextStyle(fontSize: 10, color: Colors.amber, fontWeight: FontWeight.bold)),
                                )
                              else if (isAdmin)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF00DC82).withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text('Admin', style: TextStyle(fontSize: 10, color: Color(0xFF00DC82), fontWeight: FontWeight.bold)),
                                ),
                            ],
                          ),
                          subtitle: Text(AppTheme.formatKeyPreview(key), style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
                        );
                      }).toList(),
                    ),
                  ),

                  const SizedBox(height: 20),
                  const Divider(),

                  // Ações de Convite e Limpeza
                  ListTile(
                    leading: const Icon(Icons.qr_code_2_rounded, color: Colors.tealAccent),
                    title: const Text('Código de Convite & QR Code'),
                    subtitle: const Text('Exibir QR Code e código para convidar pessoas'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () async {
                      try {
                        final code = await GroupInvitationService.export(conv, _user);
                        if (!context.mounted) return;
                        showDialog<void>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: Text('Convite: ${conv.title}'),
                            content: SizedBox(
                              width: 320,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: CustomPaint(
                                      size: const Size(190, 190),
                                      painter: QrCodePainter(data: code, color: Colors.black),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  const Text(
                                    'Compartilhe este código de convite para permitir a entrada nesta comunidade:',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 12, color: Colors.grey),
                                  ),
                                ],
                              ),
                            ),
                            actions: [
                              TextButton.icon(
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: code));
                                  Navigator.pop(context);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Convite copiado para a área de transferência!')),
                                  );
                                },
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                label: const Text('Copiar Código'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Fechar'),
                              ),
                            ],
                          ),
                        );
                      } catch (_) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Não foi possível gerar o convite.')),
                        );
                      }
                    },
                  ),
                  SwitchListTile(
                    secondary: Icon(conv.isMuted ? Icons.volume_off_outlined : Icons.volume_up_outlined),
                    title: const Text('Silenciar Notificações desta Comunidade'),
                    subtitle: const Text('Desativar avisos sonoros e notificações de mensagens'),
                    value: conv.isMuted,
                    onChanged: (val) async {
                      await _user.toggleMuteConversation(conv.id);
                      setSheetState(() {});
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.cleaning_services_outlined, color: Colors.amber),
                    title: const Text('Limpar Mensagens Locais'),
                    subtitle: const Text('Apaga todas as mensagens salvas de todos os canais deste aparelho'),
                    onTap: () async {
                      final confirmed = await confirmAction(
                        context,
                        title: 'Limpar histórico local?',
                        description: 'Remove o histórico dos canais deste aparelho. Mensagens compartilhadas podem reaparecer durante a sincronização.',
                        action: 'Limpar',
                      );
                      if (confirmed) {
                        await _user.clearCommunityMessages(conv.id);
                        setState(() {
                          _messages.clear();
                          _historyRecords.removeWhere((key, _) => !_historyDeletions.containsKey(key));
                          _invalidateMessageLists();
                        });
                        _schedulePersistHistory();
                        setSheetState(() {});
                      }
                    },
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showAddChannelDialog({String? oldName}) async {
    final name = await showCommunityRoomEditor(
      context,
      voice: false,
      initialName: oldName,
      save: (name) => oldName == null
          ? _user.addChannelToConversation(widget.conversation.id, name)
          : _user.renameChannelInConversation(widget.conversation.id, oldName, name),
    );
    if (name != null && mounted) {
      setState(() => _activeChannel = CommunityRoomChange.normalizeName(name, voice: false));
    }
  }

  Future<void> _showCreatePollDialog() async {
    final questionCtrl = TextEditingController();
    final opt1Ctrl = TextEditingController();
    final opt2Ctrl = TextEditingController();
    final opt3Ctrl = TextEditingController();
    final form = GlobalKey<FormState>();

    final created = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.poll_rounded),
            SizedBox(width: 8),
            Text('Criar Enquete'),
          ],
        ),
        content: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: questionCtrl,
                    decoration: const InputDecoration(labelText: 'Pergunta da enquete'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Informe a pergunta' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: opt1Ctrl,
                    decoration: const InputDecoration(labelText: 'Opção 1'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Opção 1 obrigatória' : null,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: opt2Ctrl,
                    decoration: const InputDecoration(labelText: 'Opção 2'),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Opção 2 obrigatória' : null,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: opt3Ctrl,
                    decoration: const InputDecoration(labelText: 'Opção 3 (opcional)'),
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(context, true);
            },
            child: const Text('Publicar enquete'),
          ),
        ],
      ),
    );
    if (created == true && mounted) {
      final opts = [opt1Ctrl.text.trim(), opt2Ctrl.text.trim()];
      if (opt3Ctrl.text.trim().isNotEmpty) opts.add(opt3Ctrl.text.trim());
      await _sendPoll(questionCtrl.text.trim(), opts);
    }
  }

  Future<void> _sendPoll(String question, List<String> options) async {
    final now = DateTime.now();
    final isComm = widget.conversation.isCommunity || widget.conversation.channels.isNotEmpty;
    final ch = isComm ? _activeChannel : null;

    if (widget.conversation.isSavedMessages) {
      final id = '${now.millisecondsSinceEpoch}';
      final msg = DecryptedMessage(
        id: id,
        conversationId: widget.conversation.id,
        senderId: _user.currentUser.id,
        content: '📊 Enquete: $question',
        sentAt: now,
        mediaType: 'poll',
        pollQuestion: question,
        pollOptions: options,
        pollVotes: const {},
        channel: ch,
      );
      setState(() => _insertMessage(msg));
      _schedulePersistHistory();
    } else {
      final payload = jsonEncode({
        'nx_type': 'rich',
        'text': '📊 Enquete: $question',
        'mediaType': 'poll',
        'pollQuestion': question,
        'pollOptions': options,
        'pollVotes': <String, List<String>>{},
        if (ch != null) 'channel': ch,
      });
      await _connection.sendMessage(payload);
    }
  }

  Future<void> _votePoll(DecryptedMessage msg, int optionIndex) async {
    final msgId = int.tryParse(msg.id);
    if (msgId == null) return;
    final currentUserId = _user.currentUser.id;

    final currentVotes = Map<String, List<String>>.from(
      msg.pollVotes.map((k, v) => MapEntry(k, List<String>.from(v))),
    );
    for (final k in currentVotes.keys.toList()) {
      currentVotes[k]?.remove(currentUserId);
    }
    final key = optionIndex.toString();
    final list = currentVotes[key] ?? [];
    list.add(currentUserId);
    currentVotes[key] = list;

    final index = _messages.indexWhere((m) => m.id == msg.id);
    if (index != -1) {
      setState(() {
        _messages[index] = msg.copyWith(pollVotes: currentVotes);
      });
      _schedulePersistHistory();
    }
    await _user.votePoll(widget.conversation.id, msgId, optionIndex, currentUserId);
  }

  Future<void> _createAndSendChecklist() async {
    final created = await showCreateChecklistDialog(context);
    if (created == null || !mounted) return;

    final now = DateTime.now();
    final cid = const Uuid().v4();
    final isComm =
        widget.conversation.isCommunity || widget.conversation.channels.isNotEmpty;
    final ch = isComm ? _activeChannel : null;

    try {
      if (widget.conversation.isSavedMessages) {
        final msg = DecryptedMessage(
          id: '${now.millisecondsSinceEpoch}',
          conversationId: widget.conversation.id,
          senderId: _user.currentUser.id,
          content: '☑️ Checklist: ${created.title}',
          sentAt: now,
          mediaType: 'checklist',
          checklistId: cid,
          checklistTitle: created.title,
          checklistItems: created.items,
          checklistDone: const {},
          channel: ch,
        );
        setState(() => _insertMessage(msg));
        _schedulePersistHistory();
        _scrollToLatest();
      } else {
        final payload = jsonEncode({
          'nx_type': 'rich',
          'text': '☑️ Checklist: ${created.title}',
          'mediaType': 'checklist',
          'checklistId': cid,
          'checklistTitle': created.title,
          'checklistItems': created.items,
          'checklistDone': <String, List<String>>{},
          if (ch != null) 'channel': ch,
        });
        await _connection.sendMessage(payload);
      }
    } on Object catch (error) {
      if (mounted) _showError(error);
    }
  }

  void _applyChecklistUpdate(
    ({String checklistId, int itemIndex, String actorId, bool checked}) update,
  ) {
    if (!mounted) return;
    final idx = _messages.indexWhere((m) => m.checklistId == update.checklistId);
    if (idx == -1) return;
    final msg = _messages[idx];
    final items = msg.checklistItems ?? const [];
    if (update.itemIndex < 0 || update.itemIndex >= items.length) return;

    final currentDone = Map<String, List<String>>.from(
      msg.checklistDone.map((k, v) => MapEntry(k, List<String>.from(v))),
    );
    final key = '${update.itemIndex}';
    if (update.checked) {
      final list = currentDone[key] ?? [];
      if (!list.contains(update.actorId)) list.add(update.actorId);
      currentDone[key] = list;
    } else {
      currentDone.remove(key);
    }

    setState(() {
      _messages[idx] = msg.copyWith(checklistDone: currentDone);
    });
    _schedulePersistHistory();
    unawaited(
      _user.updateChecklistItem(
        widget.conversation.id,
        update.checklistId,
        update.itemIndex,
        update.actorId,
        update.checked,
      ),
    );
  }

  Future<void> _toggleChecklistItem(
    DecryptedMessage msg,
    int itemIndex,
    bool nextChecked,
  ) async {
    final cid = msg.checklistId;
    if (cid == null || cid.isEmpty) return;
    if (_settings.settings.hapticFeedback) {
      HapticFeedback.selectionClick();
    }
    _applyChecklistUpdate((
      checklistId: cid,
      itemIndex: itemIndex,
      actorId: _user.currentUser.id,
      checked: nextChecked,
    ));
    await _connection.sendChecklistToggle(
      checklistId: cid,
      itemIndex: itemIndex,
      checked: nextChecked,
    );
  }

  Future<void> _createAndSendSketch() async {
    final created = await showP2PSketchDialog(context);
    if (created == null || !mounted) return;

    final now = DateTime.now();
    final isComm =
        widget.conversation.isCommunity || widget.conversation.channels.isNotEmpty;
    final ch = isComm ? _activeChannel : null;

    try {
      if (widget.conversation.isSavedMessages) {
        final msg = DecryptedMessage(
          id: '${now.millisecondsSinceEpoch}',
          conversationId: widget.conversation.id,
          senderId: _user.currentUser.id,
          content: created.caption,
          sentAt: now,
          mediaType: 'sketch',
          sketchData: created.sketchJson,
          channel: ch,
        );
        setState(() => _insertMessage(msg));
        _schedulePersistHistory();
        _scrollToLatest();
      } else {
        final payload = jsonEncode({
          'nx_type': 'rich',
          'text': created.caption,
          'mediaType': 'sketch',
          'sketchData': created.sketchJson,
          if (ch != null) 'channel': ch,
        });
        await _connection.sendMessage(payload);
      }
    } on Object catch (error) {
      if (mounted) _showError(error);
    }
  }

  void _insertCodeSnippetTemplate() {
    final current = _messageController.text;
    final snippet = current.isEmpty
        ? '```dart\n// Cole ou digite seu código aqui\n```'
        : '$current\n```\n\n```';
    _messageController.value = TextEditingValue(
      text: snippet,
      selection: TextSelection.collapsed(
        offset: snippet.length - 4,
      ),
    );
  }

  Future<void> _markViewOnceAsViewed(DecryptedMessage msg) async {
    final msgId = int.tryParse(msg.id);
    if (msgId == null) return;
    final now = DateTime.now();
    final index = _messages.indexWhere((m) => m.id == msg.id);
    if (index != -1) {
      setState(() {
        _messages[index] = msg.copyWith(viewedAt: now);
      });
      _schedulePersistHistory();
    }
    await _user.markViewOnceAsViewed(widget.conversation.id, msgId);
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Não foi possível concluir a operação. Verifique a conexão ou permissões de mídia e tente novamente.',
        ),
      ),
    );
  }

  String get _statusLabel => widget.conversation.isSavedMessages
      ? 'Anotações privadas'
      : widget.conversation.isGroup
      ? '${_connection.connectedCount}/${_connection.peerKeys.length} participantes conectados'
      : _isBlocked
      ? 'Contato bloqueado'
      : switch (_connection.status) {
          P2PConnectionStatus.disconnected => 'Desconectado',
          P2PConnectionStatus.negotiating => 'Iniciando conexão segura...',
          P2PConnectionStatus.waitingForAnswer =>
            'Aguardando contato...',
          P2PConnectionStatus.connecting => 'Conectando...',
          P2PConnectionStatus.connected => 'Conectado • Protegido',
          P2PConnectionStatus.failed => 'Conexão indisponível',
        };

  Color _statusDotColor(ColorScheme colors) {
    if (widget.conversation.isSavedMessages) return const Color(0xFF36D399);
    if (_isBlocked) return colors.error;
    if (_connection.hasConnectedPeers) return const Color(0xFF36D399);
    return switch (_connection.status) {
      P2PConnectionStatus.negotiating ||
      P2PConnectionStatus.waitingForAnswer ||
      P2PConnectionStatus.connecting => const Color(0xFFFFC857),
      P2PConnectionStatus.failed => colors.error,
      _ => colors.outline,
    };
  }

  String _formatDayHeader(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'Hoje';
    if (diff == 1) return 'Ontem';
    return '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _buildChat(context, constraints.maxWidth),
  );

  Widget _buildChat(BuildContext context, double width) {
    final colors = Theme.of(context).colorScheme;
    final title = _user.conversationName(widget.conversation);
    final compact = width < 560 || MediaQuery.textScalerOf(context).scale(14) >= 20;
    final showCallActions = !widget.conversation.isSavedMessages &&
        _connection.voiceRoom == null && !_connection.hasVoiceRoomCall;
    final canCall = _connection.canStartCall && !_busy && !_isBlocked;
    final canScreenShare =
        _connection.hasConnectedPeers &&
        !_busy &&
        !_isBlocked &&
        (!_connection.isInCall ||
            _connection.callState == P2PCallState.active);

    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          leading: widget.isTabMode
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  tooltip: 'Voltar ao Início',
                  onPressed: () => ConversationTabsService.instance.openHome(),
                )
              : null,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Divider(height: 1, color: colors.outlineVariant),
          ),
          toolbarHeight: MediaQuery.textScalerOf(context).scale(14) >= 20 ? 68 : null,
          titleSpacing: widget.isTabMode ? 0 : 12,
          title: Row(
            children: [
              if (!compact) ...[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                alignment: Alignment.center,
                child: widget.conversation.isSavedMessages
                    ? Icon(
                        Icons.bookmark_rounded,
                        size: 20,
                        color: colors.onPrimaryContainer,
                      )
                    : (widget.conversation.isGroup
                        ? Icon(
                            Icons.groups_rounded,
                            size: 20,
                            color: colors.onPrimaryContainer,
                          )
                        : Text(
                            title.isEmpty
                                ? '?'
                                : title.substring(0, 1).toUpperCase(),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: colors.onPrimaryContainer,
                            ),
                          )),
              ),
              const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (!widget.conversation.isGroup &&
                            widget.conversation.isSafetyVerified) ...[
                          const SizedBox(width: 4),
                          const Tooltip(
                            message: 'Contato verificado e seguro',
                            child: Icon(
                              Icons.verified_user_rounded,
                              color: Colors.green,
                              size: 16,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: _statusDotColor(colors),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _statusLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: (widget.conversation.isSavedMessages ||
                                      _connection.hasConnectedPeers)
                                  ? colors.primary
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            if (!compact && showCallActions) ...[
              IconButton(
                icon: const Icon(Icons.call_outlined),
                tooltip: canCall
                    ? 'Iniciar ligação de voz'
                    : 'Conecte-se para ligar por voz',
                onPressed: canCall ? () => _startCall(video: false) : null,
              ),
              IconButton(
                icon: const Icon(Icons.videocam_outlined),
                tooltip: canCall
                    ? 'Iniciar videochamada'
                    : 'Conecte-se para iniciar videochamada',
                onPressed: canCall ? () => _startCall(video: true) : null,
              ),
              IconButton(
                icon: Icon(
                  _connection.isScreenSharing
                      ? Icons.stop_screen_share_outlined
                      : Icons.screen_share_outlined,
                  color: _connection.isScreenSharing ? colors.primary : null,
                ),
                tooltip: canScreenShare
                    ? (_connection.isScreenSharing
                          ? 'Parar transmissão de tela'
                          : 'Transmitir tela')
                    : 'Conecte-se para transmitir sua tela',
                onPressed: canScreenShare ? _startOrToggleScreenShare : null,
              ),
            ],
            IconButton(
              icon: Icon(
                _searching ? Icons.search_off_rounded : Icons.search_rounded,
              ),
              tooltip: 'Buscar na conversa',
              onPressed: () => setState(() {
                _searching = !_searching;
                if (!_searching) _query = '';
              }),
            ),
            if (!widget.conversation.isSavedMessages)
              IconButton(
                icon: Badge(
                  isLabelVisible: !_connection.isConnected,
                  smallSize: 7,
                  backgroundColor: colors.primary,
                  child: Icon(
                    _showConnection ? Icons.hub_rounded : Icons.hub_outlined,
                  ),
                ),
                tooltip: 'Status da conexão',
                onPressed: () =>
                    setState(() => _showConnection = !_showConnection),
              ),
            PopupMenuButton<String>(
              tooltip: 'Opções da conversa',
              onSelected: (value) {
                if (value == 'call_voice' || value == 'call_video') {
                  unawaited(_startCall(video: value == 'call_video'));
                } else if (value == 'call_screen') {
                  unawaited(_startOrToggleScreenShare());
                } else if (value == 'clear') {
                  unawaited(_confirmClear());
                } else if (value == 'block') {
                  unawaited(_blockContact());
                } else if (value == 'starred') {
                  _showStarredMessagesDialog();
                } else if (value == 'export') {
                  unawaited(_exportChatDialog());
                } else if (value == 'safety') {
                  _showSafetyNumbersDialog();
                } else if (value == 'notes') {
                  unawaited(_showContactNotesDialog());
                } else if (value == 'ephemeral') {
                  unawaited(_showEphemeralTimerDialog());
                } else if (value == 'comm_info') {
                  _showCommunityInfo();
                } else if (value == 'group_members') {
                  unawaited(_showGroupMembers());
                } else if (value == 'add_channel') {
                  unawaited(_showAddChannelDialog());
                } else if (value == 'poll') {
                  unawaited(_showCreatePollDialog());
                } else if (value == 'checklist') {
                  unawaited(_createAndSendChecklist());
                } else if (value == 'sketch') {
                  unawaited(_createAndSendSketch());
                } else {
                  unawaited(_runConnectionAction(_connection.disconnect));
                }
              },
              itemBuilder: (_) => [
                if (compact && showCallActions) ...[
                  PopupMenuItem(
                    value: 'call_voice',
                    enabled: canCall,
                    child: const Text('Chamada de voz'),
                  ),
                  PopupMenuItem(
                    value: 'call_video',
                    enabled: canCall,
                    child: const Text('Chamada de vídeo'),
                  ),
                  PopupMenuItem(
                    value: 'call_screen',
                    enabled: canScreenShare,
                    child: Text(_connection.isScreenSharing
                        ? 'Parar transmissão' : 'Compartilhar tela'),
                  ),
                  const PopupMenuDivider(),
                ],
                if (_isGroupChat)
                  const PopupMenuItem(
                    value: 'group_members',
                    child: ListTile(
                      dense: true,
                      leading: Icon(Icons.groups_outlined),
                      title: Text('Participantes do grupo'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                if (!widget.conversation.isGroup && !widget.conversation.isSavedMessages) ...[
                  const PopupMenuItem(
                    value: 'safety',
                    child: Row(
                      children: [
                        Icon(Icons.verified_user_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('Verificação de segurança (60 dígitos)'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'notes',
                    child: Row(
                      children: [
                        Icon(Icons.note_alt_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('Anotações privadas do contato'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'ephemeral',
                    child: Row(
                      children: [
                        Icon(Icons.timer_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('Mensagens efêmeras (Timer)'),
                      ],
                    ),
                  ),
                ],
                if (widget.conversation.isCommunity ||
                    widget.conversation.channels.isNotEmpty) ...[
                  const PopupMenuItem(
                    value: 'comm_info',
                    child: Row(
                      children: [
                        Icon(Icons.tune_rounded, size: 18, color: Colors.tealAccent),
                        SizedBox(width: 10),
                        Text('Opções da comunidade', style: TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'add_channel',
                    child: Row(
                      children: [
                        Icon(Icons.add_rounded, size: 18),
                        SizedBox(width: 10),
                        Text('Criar novo canal de tópico'),
                      ],
                    ),
                  ),
                ],
                if (widget.conversation.isGroup ||
                    widget.conversation.isCommunity)
                  const PopupMenuItem(
                    value: 'poll',
                    child: Row(
                      children: [
                        Icon(Icons.poll_outlined, size: 18),
                        SizedBox(width: 10),
                        Text('Criar enquete'),
                      ],
                    ),
                  ),
                const PopupMenuItem(
                  value: 'checklist',
                  child: Row(
                    children: [
                      Icon(Icons.checklist_rtl_rounded, size: 18),
                      SizedBox(width: 10),
                      Text('Novo checklist colaborativo P2P'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'sketch',
                  child: Row(
                    children: [
                      Icon(Icons.draw_rounded, size: 18),
                      SizedBox(width: 10),
                      Text('Quadro de rascunho vetorial P2P'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'starred',
                  child: Row(
                    children: [
                      Icon(Icons.star_rounded, color: Colors.amber, size: 18),
                      SizedBox(width: 10),
                      Text('Mensagens com estrela'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'export',
                  child: Row(
                    children: [
                      Icon(Icons.download_rounded, size: 18),
                      SizedBox(width: 10),
                      Text('Exportar conversa'),
                    ],
                  ),
                ),
                if (!widget.conversation.isSavedMessages)
                  PopupMenuItem(
                    value: 'block',
                    enabled: !_busy && !_isBlocked,
                    child: Text(
                      widget.conversation.isGroup
                          ? 'Bloquear participante selecionado'
                          : 'Bloquear contato',
                    ),
                  ),
                const PopupMenuItem(
                  value: 'clear',
                  child: Text('Limpar mensagens locais'),
                ),
                if (!widget.conversation.isSavedMessages)
                  PopupMenuItem(
                    value: 'disconnect',
                    enabled: !_busy,
                    child: const Text('Desconectar sessão'),
                  ),
              ],
            ),
          ],
        ),
        body: SafeArea(
          child: PageFrame(
            maxWidth: 1040,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final pinned = _pinnedMessages ??=
                    _messages.where((message) => message.isPinned).toList();
                final isComm = widget.conversation.isCommunity ||
                    widget.conversation.channels.isNotEmpty;
                final current = _currentConversation ?? widget.conversation;
                final visible = _visibleMessages(
                  isComm ? _activeChannel.toLowerCase() : null,
                );

                return Column(
                  children: [
                    if (isComm)
                      CommunityChannelsBar(
                        channels: current.channels,
                        activeChannel: _activeChannel,
                        onSelectChannel: (ch) =>
                            setState(() => _activeChannel = ch),
                        onAddChannel: _showAddChannelDialog,
                        onShowInfo: _showCommunityInfo,
                        onRenameChannel: widget.conversation.isCommunity && !_isBlocked
                            ? () => _showAddChannelDialog(oldName: _activeChannel)
                            : null,
                        activeChannelMuted: current.isChannelMuted(_activeChannel),
                        onToggleChannelMute: widget.conversation.isCommunity
                            ? () {
                                final channel = _activeChannel;
                                unawaited(_runChatAction(() =>
                                    _user.toggleCommunityChannelMute(
                                        widget.conversation.id, channel)));
                              }
                            : null,
                      ),
                    if (widget.conversation.isCommunity) _buildVoiceRoomBar(),
                    if (_connection.isInCall && !widget.conversation.isSavedMessages &&
                        !_connection.hasVoiceRoomCall && _connection.voiceRoom == null)
                      CallPanel(
                        connection: _connection,
                        peerName: _user.contactName(_connection.callPeerKey),
                        onError: _showError,
                      ),
                    if (_showConnection && !widget.conversation.isSavedMessages)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight: constraints.maxHeight * .48,
                        ),
                        child: SingleChildScrollView(
                          child: ConnectionAssistantCard(
                            connection: _connection,
                            userService: _user,
                            signalingController: _signalingController,
                            isGroup: widget.conversation.isGroup,
                            busy: _busy,
                            isBlocked: _isBlocked,
                            obscureSignaling: _obscureSignaling,
                            onToggleObscure: () => setState(
                              () => _obscureSignaling = !_obscureSignaling,
                            ),
                            onHidePanel: () =>
                                setState(() => _showConnection = false),
                            onPeerChanged: (key) {
                              _signalingController.clear();
                              _connection.selectPeer(key);
                              _contactChanged();
                            },
                            onSignalingTextChanged: (_) => setState(() {}),
                            onPasteSignaling: _pasteSignalingData,
                            onCreateOffer: _createOffer,
                            onAcceptOffer: _acceptOffer,
                            onAcceptAnswer: _acceptAnswer,
                            onCopySignaling: _copySignalingData,
                          ),
                        ),
                      ),
                    if (_settings.settings.showSecurityInspector &&
                        !widget.conversation.isSavedMessages)
                      SecurityHud(
                        connection: _connection,
                        isGroup: widget.conversation.isGroup,
                        localUserId: _user.currentUser.id,
                        peerName: widget.conversationTitle,
                      ),
                    if (pinned.isNotEmpty)
                      PinnedMessagesBar(
                        pinnedText: pinned.last.content,
                        authorName: pinned.last.senderId == _user.currentUser.id
                            ? 'Você'
                            : _user.contactName(pinned.last.senderId),
                        count: pinned.length,
                        onTap: () {
                          final idx = visible.indexWhere((m) => m.id == pinned.last.id);
                          if (idx != -1 && _scrollController.hasClients) {
                            _scrollController.animateTo(
                              (idx * 65.0).clamp(0, _scrollController.position.maxScrollExtent),
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOut,
                            );
                          }
                        },
                        onUnpin: () => _togglePinMessage(pinned.last),
                      ),
                    if (_searching)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                        child: TextField(
                          autofocus: true,
                          decoration: const InputDecoration(
                            hintText: 'Filtrar mensagens nesta conversa',
                            prefixIcon: Icon(Icons.search_rounded),
                            isDense: true,
                          ),
                          onChanged: (value) =>
                              setState(() => _query = value.trim().toLowerCase()),
                        ),
                      ),
                    Expanded(
                      child: ChatWallpaperBackground(
                        wallpaperStyle: _settings.settings.chatWallpaper,
                        child: Stack(
                          children: [
                            _buildMessages(constraints, visible),
                            if (_showJumpToBottom)
                              Positioned(
                                right: 18,
                                bottom: 14,
                                child: FloatingActionButton.small(
                                  heroTag: null,
                                  tooltip: 'Ir para as mensagens mais recentes',
                                  backgroundColor: colors.surfaceContainerHighest,
                                  foregroundColor: colors.primary,
                                  elevation: 3,
                                  onPressed: _scrollToLatest,
                                  child: const Icon(
                                    Icons.keyboard_double_arrow_down_rounded,
                                    size: 20,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    _buildComposer(),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessages(
    BoxConstraints constraints,
    List<DecryptedMessage> messages,
  ) {
    final colors = Theme.of(context).colorScheme;
    final protectedById = <String, MapEntry<ProtectedTransfer, String>>{};
    var visible = messages;
    if (!_isBlocked && _query.isEmpty && _connection.protectedTransfers.isNotEmpty) {
      visible = [...messages];
      final channel = _sendChannel?.toLowerCase();
      for (final entry in _connection.protectedTransfers) {
        final transfer = entry.key;
        if (channel != null &&
            _textChannelFor(transfer.channel) != channel) {
          continue;
        }
        final id = 'protected-${entry.value}-${transfer.outgoing}-${transfer.id}';
        protectedById[id] = entry;
        visible.add(DecryptedMessage(
          id: id,
          conversationId: widget.conversation.id,
          senderId: transfer.outgoing ? _user.currentUser.id : entry.value,
          content: '',
          sentAt: transfer.sentAt,
        ));
      }
      visible.sort((left, right) => left.sentAt.compareTo(right.sentAt));
    }
    if (visible.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: .35),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isBlocked
                        ? Icons.block_rounded
                        : (widget.conversation.isSavedMessages
                            ? Icons.bookmark_rounded
                            : Icons.shield_outlined),
                    color: colors.primary,
                    size: 26,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  _query.isNotEmpty
                      ? 'Nenhuma mensagem encontrada'
                      : _isBlocked
                      ? 'Contato bloqueado'
                      : widget.conversation.isSavedMessages
                      ? 'Mensagens Salvas'
                      : 'Canal Privado e Protegido',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _isBlocked
                      ? 'Desbloqueie nas configurações para conversar.'
                      : _query.isNotEmpty
                      ? 'Tente outro termo de busca.'
                      : widget.conversation.isSavedMessages
                      ? 'Guarde notas, ideias, links e lembretes aqui para consultá-los com privacidade neste dispositivo.'
                      : _connection.hasConnectedPeers
                      ? 'Conectado! Envie mensagens, arquivos ou inicie chamadas e transmissão de tela no topo.'
                      : 'Use o assistente acima para conectar com os participantes.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: EdgeInsets.symmetric(
        horizontal: PageFrame.gutter(constraints.maxWidth),
        vertical: 16,
      ),
      itemCount: visible.length,
      findChildIndexCallback: (Key key) {
        if (key is ValueKey<String>) {
          final id = key.value;
          final idx = visible.indexWhere((m) => 'msg_${m.id}' == id);
          return idx != -1 ? idx : null;
        }
        return null;
      },
      itemBuilder: (context, index) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final message = visible[index];
        final protected = protectedById[message.id];
        final local = message.senderId == _user.currentUser.id;
        final time = message.sentAt.toLocal();
        final prevTime = index > 0 ? visible[index - 1].sentAt.toLocal() : null;
        final showDateHeader =
            prevTime == null ||
            prevTime.year != time.year ||
            prevTime.month != time.month ||
            prevTime.day != time.day;

        final isCompact = _settings.settings.layoutDensity == 'compact';
        final bubbleStyle = _settings.settings.chatBubbleStyle;
        final bubbleBorderRadius = switch (bubbleStyle) {
          'minimal' => BorderRadius.circular(8),
          'bubble' => BorderRadius.only(
              topLeft: const Radius.circular(22),
              topRight: const Radius.circular(22),
              bottomLeft: Radius.circular(local ? 22 : 3),
              bottomRight: Radius.circular(local ? 3 : 22),
            ),
          _ => BorderRadius.only(
              topLeft: const Radius.circular(18),
              topRight: const Radius.circular(18),
              bottomLeft: Radius.circular(local ? 18 : 4),
              bottomRight: Radius.circular(local ? 4 : 18),
            ),
        };

        return Column(
          key: ValueKey('msg_${message.id}'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showDateHeader)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest.withValues(
                        alpha: .65,
                      ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _formatDayHeader(time),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            Align(
              alignment: local ? Alignment.centerRight : Alignment.centerLeft,
              child: GestureDetector(
                onLongPress: protected == null
                    ? () => _showMessageActions(message)
                    : null,
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: (constraints.maxWidth *
                        (constraints.maxWidth < 560 ? .88 : .76))
                        .clamp(180, 620)
                        .toDouble(),
                  ),
                  margin: EdgeInsets.only(bottom: isCompact ? 6 : 10),
                  padding: EdgeInsets.fromLTRB(15, isCompact ? 8 : 11, 15, isCompact ? 7 : 9),
                  decoration: BoxDecoration(
                    color: local
                        ? (isDark
                            ? colors.primary.withValues(alpha: 0.20)
                            : colors.primary.withValues(alpha: 0.12))
                        : (isDark
                            ? colors.surface.withValues(alpha: 0.88)
                            : colors.surface),
                    gradient: local
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              colors.primary.withValues(alpha: isDark ? 0.25 : 0.15),
                              colors.primary.withValues(alpha: isDark ? 0.14 : 0.08),
                            ],
                          )
                        : null,
                    border: Border.all(
                      color: local
                          ? colors.primary.withValues(alpha: isDark ? 0.42 : 0.3)
                          : colors.outlineVariant.withValues(alpha: isDark ? 0.42 : 0.6),
                      width: 1.1,
                    ),
                    borderRadius: bubbleBorderRadius,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.035),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.conversation.isGroup && !local)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            _user.contactName(message.senderId),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: colors.primary,
                            ),
                          ),
                        ),
                      if (message.replySnippet != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: ReplySnippetWidget(
                            senderName: message.replySender ?? 'Mensagem',
                            snippet: message.replySnippet!,
                            isEmbedded: true,
                          ),
                        ),
                      if (protected != null) ...[
                        if (widget.conversation.isGroup && local)
                          Text('Para ${_user.contactName(protected.value)}'),
                        ProtectedContentBubble(
                          key: ObjectKey(protected.key),
                          transfer: protected.key,
                          stealthMode: _settings.settings.stealthMode,
                          onDecision: (accept) {
                            if (!_isBlocked) {
                              _connection.decideProtected(protected.key, accept: accept);
                            }
                          },
                        ),
                      ] else if (message.isViewOnce)
                        ViewOnceBubble(
                          content: message.content,
                          isLocal: local,
                          viewedAt: message.viewedAt,
                          onOpen: () => _markViewOnceAsViewed(message),
                        )
                      else if (message.mediaType == 'poll' &&
                          message.pollQuestion != null)
                        PollWidget(
                          question: message.pollQuestion!,
                          options: message.pollOptions ?? const [],
                          votes: message.pollVotes,
                          currentUserId: _user.currentUser.id,
                          isLocal: local,
                          onVote: (idx) => _votePoll(message, idx),
                        )
                      else if (message.mediaType == 'checklist' &&
                          message.checklistTitle != null)
                        StealthBlur(
                          enabled: _settings.settings.stealthMode,
                          child: ChecklistWidget(
                            title: message.checklistTitle!,
                            items: message.checklistItems ?? const [],
                            doneMap: message.checklistDone,
                            currentUserId: _user.currentUser.id,
                            resolveAuthorName: _user.contactName,
                            isLocal: local,
                            onToggleItem: (idx, nextChecked) =>
                                _toggleChecklistItem(message, idx, nextChecked),
                          ),
                        )
                      else if (message.mediaType == 'sketch' &&
                          message.sketchData != null)
                        StealthBlur(
                          enabled: _settings.settings.stealthMode,
                          child: SketchMessageBubble(
                            sketchJson: message.sketchData!,
                            caption: message.content,
                          ),
                        )
                      else if (const ['image', 'video', 'audio_file']
                          .contains(message.mediaType))
                        StealthBlur(
                          enabled: _settings.settings.stealthMode,
                          child: MediaMessageBubble(
                            mediaType: message.mediaType,
                            caption: message.content,
                            textColor: local
                                ? colors.onPrimaryContainer
                                : colors.onSurface,
                            localFilePath: message.mediaFilePath,
                            fileName: message.mediaFileName,
                            fileSize: message.mediaFileSize,
                            previewBase64: message.mediaPreviewBase64,
                          ),
                        )
                      else if (message.mediaType == 'audio')
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            VoiceMessageBubble(
                              durationSeconds:
                                  message.audioDurationSeconds ?? 12,
                              waveform: message.audioWaveform,
                              isLocal: local,
                            ),
                            if (message.content.trim().isNotEmpty &&
                                !message.content
                                    .trim()
                                    .startsWith('Nota de áudio (')) ...[
                              const SizedBox(height: 6),
                              StealthBlur(
                                enabled: _settings.settings.stealthMode,
                                child: RichMessageText(
                                  text: message.content,
                                  textColor: local
                                      ? colors.onPrimaryContainer
                                      : colors.onSurface,
                                ),
                              ),
                            ],
                          ],
                        )
                      else
                        StealthBlur(
                          enabled: _settings.settings.stealthMode,
                          child: RichMessageText(
                            text: message.content,
                            textColor: local
                                ? colors.onPrimaryContainer
                                : colors.onSurface,
                          ),
                        ),
                      if (message.reactions.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: MessageReactionsView(
                            reactions: message.reactions,
                            currentUserId: _user.currentUser.id,
                            onReactionTap: (emoji) => _toggleReaction(message, emoji),
                          ),
                        ),
                      const SizedBox(height: 5),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (message.ephemeralSeconds != null) ...[
                            Icon(
                              Icons.local_fire_department_rounded,
                              size: 11.5,
                              color: Colors.amber.shade700,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '${message.ephemeralSeconds}s',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.amber.shade700,
                              ),
                            ),
                            const SizedBox(width: 4),
                          ],
                          if (message.isStarred) ...[
                            const Icon(
                              Icons.star_rounded,
                              size: 13,
                              color: Colors.amber,
                            ),
                            const SizedBox(width: 4),
                          ],
                          if (message.isPinned) ...[
                            Icon(
                              Icons.push_pin_rounded,
                              size: 11,
                              color: local
                                  ? colors.onPrimaryContainer.withValues(alpha: .75)
                                  : colors.primary,
                            ),
                            const SizedBox(width: 4),
                          ],
                          if (_settings.settings.showTimestamps) ...[
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 10.5,
                              color: local
                                  ? colors.onPrimaryContainer.withValues(alpha: .65)
                                  : colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: local
                                    ? colors.onPrimaryContainer.withValues(
                                        alpha: .72,
                                      )
                                    : colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildComposer() {
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final canSend = (widget.conversation.isSavedMessages || _connection.canSend) &&
        !_busy &&
        !_isBlocked;
    final warning = _contentWarning;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? colors.surface.withValues(alpha: 0.85) : colors.surface,
        border: Border(
          top: BorderSide(color: colors.outlineVariant.withValues(alpha: isDark ? 0.35 : 0.55)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildScheduledMessagesBar(),
          if (warning != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: InputChip(
                  avatar: const Icon(Icons.visibility_off_outlined, size: 16),
                  label: Text('${warning.label} · próximo texto ou anexo'),
                  onDeleted: () => setState(() => _contentWarning = null),
                  deleteButtonTooltipMessage: 'Remover marcação de conteúdo',
                ),
              ),
            ),
          if (_viewOnceMode)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              color: Colors.amber.withValues(alpha: .15),
              child: Row(
                children: [
                  const Icon(Icons.local_fire_department_rounded, size: 16, color: Colors.amber),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Visualização Única: a mensagem será destruída após 15s de abertura.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.amber,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 16),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () => setState(() => _viewOnceMode = false),
                  ),
                ],
              ),
            ),
          if (_replyingTo != null)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              color: colors.surfaceContainerHighest.withValues(alpha: .3),
              child: ReplySnippetWidget(
                senderName: _replyingTo!.senderId == _user.currentUser.id
                    ? 'Você'
                    : _user.contactName(_replyingTo!.senderId),
                snippet: _replyingTo!.content,
                onCancel: () => setState(() => _replyingTo = null),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                PopupMenuButton<VoidCallback>(
                  tooltip: 'Mais ações da mensagem',
                  icon: _sendingFile
                      ? const SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colors.outlineVariant.withValues(alpha: isDark ? 0.3 : 0.5),
                            ),
                          ),
                          child: Icon(Icons.add_rounded, size: 20, color: colors.onSurface),
                        ),
                  onSelected: (action) => action(),
                  itemBuilder: (context) => [
                    if (!widget.conversation.isSavedMessages)
                      PopupMenuItem(
                        enabled: canSend && !_sendingFile,
                        value: _sendFile,
                        child: const Row(
                          children: [
                            Icon(Icons.attach_file_rounded, size: 18),
                            SizedBox(width: 10),
                            Text('Anexar arquivo'),
                          ],
                        ),
                      ),
                    if (!widget.conversation.isSavedMessages)
                      for (final option in ContentWarning.values)
                        CheckedPopupMenuItem(
                          checked: warning == option,
                          enabled: !_sending && !_sendingFile,
                          value: () => setState(() {
                            _contentWarning = warning == option ? null : option;
                            if (_contentWarning != null) {
                              _viewOnceMode = false;
                              _replyingTo = null;
                            }
                          }),
                          child: Text('Marcar como ${option.label}'),
                        ),
                    if (!widget.conversation.isGroup &&
                        !widget.conversation.isSavedMessages)
                      CheckedPopupMenuItem(
                        checked: _viewOnceMode,
                        value: () => setState(() {
                          _viewOnceMode = !_viewOnceMode;
                          if (_viewOnceMode) _contentWarning = null;
                        }),
                        child: const Row(
                          children: [
                            Icon(Icons.local_fire_department_rounded, size: 18, color: Colors.amber),
                            SizedBox(width: 10),
                            Text('Visualização única'),
                          ],
                        ),
                      ),
                    if (widget.conversation.isGroup || widget.conversation.isCommunity)
                      PopupMenuItem(
                        enabled: canSend,
                        value: _showCreatePollDialog,
                        child: const Row(
                          children: [
                            Icon(Icons.poll_rounded, size: 18),
                            SizedBox(width: 10),
                            Text('Criar enquete'),
                          ],
                        ),
                      ),
                    PopupMenuItem(
                      enabled: canSend && !_sending && warning == null,
                      value: _createAndSendChecklist,
                      child: const Row(
                        children: [
                          Icon(Icons.checklist_rtl_rounded, size: 18),
                          SizedBox(width: 10),
                          Text('Checklist colaborativo P2P'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      enabled: canSend && !_sending && warning == null,
                      value: _createAndSendSketch,
                      child: const Row(
                        children: [
                          Icon(Icons.draw_rounded, size: 18),
                          SizedBox(width: 10),
                          Text('Quadro de rascunho vetorial'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      enabled: canSend && warning == null,
                      value: _insertCodeSnippetTemplate,
                      child: const Row(
                        children: [
                          Icon(Icons.terminal_rounded, size: 18),
                          SizedBox(width: 10),
                          Text('Inserir bloco de código'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      enabled: canSend && !_sending && warning == null,
                      value: _sendVoiceMemo,
                      child: const Row(
                        children: [
                          Icon(Icons.mic_rounded, size: 18),
                          SizedBox(width: 10),
                          Text('Gravar áudio'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      enabled: !_isBlocked && warning == null,
                      value: () => _showScheduleSendDialog(),
                      child: const Row(
                        children: [
                          Icon(Icons.schedule_send_rounded, size: 18),
                          SizedBox(width: 10),
                          Text('Agendar texto, foto, vídeo ou áudio'),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 4),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Agendar mensagem ou mídia (Texto, Imagem, Vídeo ou Áudio)',
                  onPressed: !_isBlocked && warning == null
                      ? () => _showScheduleSendDialog()
                      : null,
                  icon: Icon(
                    Icons.schedule_send_rounded,
                    size: 19.5,
                    color: !_isBlocked && warning == null
                        ? colors.primary
                        : colors.onSurfaceVariant.withValues(alpha: 0.35),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Novo checklist colaborativo P2P',
                  onPressed: canSend && !_sending && warning == null
                      ? _createAndSendChecklist
                      : null,
                  icon: Icon(
                    Icons.checklist_rtl_rounded,
                    size: 20,
                    color: canSend
                        ? colors.onSurfaceVariant
                        : colors.onSurfaceVariant.withValues(alpha: 0.35),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Desenhar rascunho vetorial P2P',
                  onPressed: canSend && !_sending && warning == null
                      ? _createAndSendSketch
                      : null,
                  icon: Icon(
                    Icons.draw_rounded,
                    size: 19,
                    color: canSend
                        ? colors.onSurfaceVariant
                        : colors.onSurfaceVariant.withValues(alpha: 0.35),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: isDark
                          ? colors.surfaceContainerHighest.withValues(alpha: 0.45)
                          : colors.surfaceContainerHighest.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: colors.outlineVariant.withValues(alpha: isDark ? 0.35 : 0.55),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                    child: TextField(
                      controller: _messageController,
                      enabled: canSend,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 16000,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: _settings.settings.enterIsSend
                          ? TextInputAction.send
                          : TextInputAction.newline,
                      style: const TextStyle(fontSize: 14),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                        hintText: widget.conversation.isSavedMessages
                            ? 'Escreva uma nota segura...'
                            : (_connection.canSend
                                ? 'Escreva uma mensagem...'
                                : 'Conecte-se para enviar mensagens'),
                        hintStyle: TextStyle(
                          color: colors.onSurfaceVariant.withValues(alpha: 0.65),
                          fontSize: 13.5,
                        ),
                        counterText: '',
                      ),
                      onSubmitted: (_) {
                        if (canSend && _settings.settings.enterIsSend) {
                          unawaited(_sendMessage());
                        }
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Enviar mensagem',
                  onPressed: canSend && !_sending ? _sendMessage : null,
                  icon: const Icon(Icons.arrow_upward_rounded, size: 19),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
