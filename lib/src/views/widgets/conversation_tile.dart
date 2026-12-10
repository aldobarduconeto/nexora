import 'package:flutter/material.dart';
import 'package:nexora/src/models/conversation.dart';
import 'package:nexora/src/models/user.dart';
import 'package:nexora/src/views/widgets/app_theme.dart';
import 'package:nexora/src/views/widgets/crypto_avatar.dart';
import 'package:nexora/src/views/widgets/stealth_blur.dart';

class ConversationTile extends StatefulWidget {
  const ConversationTile({
    super.key,
    required this.conversation,
    required this.displayName,
    required this.currentUser,
    required this.onOpen,
    this.isBlocked = false,
    this.stealthMode = false,
    this.isCompact = false,
    this.onManage,
  });

  final Conversation conversation;
  final String displayName;
  final User currentUser;
  final VoidCallback onOpen;
  final bool isBlocked;
  final bool stealthMode;
  final bool isCompact;
  final ValueChanged<String>? onManage;

  @override
  State<ConversationTile> createState() => _ConversationTileState();
}

class _ConversationTileState extends State<ConversationTile> {
  bool _hovered = false;

  String _formatRelativeTime(DateTime dateTime) {
    final now = DateTime.now();
    final local = dateTime.toLocal();
    final diff = now.difference(local);
    if (diff.inMinutes < 1) return 'Agora';
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    }
    if (diff.inDays == 1) return 'Ontem';
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}';
  }

  IconData _previewIcon() {
    if (widget.isBlocked) return Icons.block_rounded;
    if (widget.conversation.isSavedMessages &&
        widget.conversation.messages.isEmpty) {
      return Icons.bookmark_rounded;
    }
    if (widget.conversation.messages.isNotEmpty) {
      final last = widget.conversation.messages.last;
      if (last.isViewOnce) return Icons.local_fire_department_rounded;
      return switch (last.mediaType) {
        'image' => Icons.image_rounded,
        'video' => Icons.videocam_rounded,
        'audio_file' => Icons.audiotrack_rounded,
        'audio' => Icons.mic_rounded,
        'poll' => Icons.poll_rounded,
        'checklist' => Icons.checklist_rtl_rounded,
        'sketch' => Icons.draw_rounded,
        'file' => Icons.attach_file_rounded,
        _ => Icons.lock_outline_rounded,
      };
    }
    return Icons.lock_outline_rounded;
  }

  String _subtitlePreview() {
    final conversation = widget.conversation;
    if (widget.isBlocked) return 'Contato bloqueado neste dispositivo';
    if (conversation.isSavedMessages) {
      if (conversation.messages.isNotEmpty) {
        return _cleanMessageText(conversation.messages.last.textMsg);
      }
      return 'Cofre seguro para notas, checklists e rascunhos';
    }
    if (conversation.isCommunity) {
      if (conversation.messages.isNotEmpty) {
        final last = conversation.messages.last;
        final isMe = last.senderId == widget.currentUser.id;
        final prefix = isMe ? 'Você: ' : '';
        final ch = last.channel != null ? '#${last.channel}: ' : '';
        return '$prefix$ch${_cleanMessageText(last.textMsg)}';
      }
      return 'Comunidade P2P • ${conversation.channels.length} canais tópicos';
    }
    if (conversation.messages.isNotEmpty) {
      final last = conversation.messages.last;
      final isMe = last.senderId == widget.currentUser.id;
      final prefix = isMe ? 'Você: ' : '';
      if (last.isViewOnce) {
        return '${prefix}Mensagem de visualização única';
      }
      return '$prefix${_cleanMessageText(last.textMsg)}';
    }
    if (conversation.isGroup) {
      return 'Grupo P2P • ${conversation.participantIds.length} participantes';
    }
    final peerKey = conversation.participantIds.firstWhere(
      (id) => id != widget.currentUser.id,
      orElse: () => '',
    );
    return 'Chave ${AppTheme.formatKeyPreview(peerKey)} • E2EE Ativo';
  }

  String _cleanMessageText(String raw) =>
      raw.replaceAll('\n', ' ').trim();

  @override
  Widget build(BuildContext context) {
    final conversation = widget.conversation;
    final title = widget.displayName;
    final colors = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final lastTime = conversation.messages.isNotEmpty
        ? conversation.messages.last.sentAt
        : conversation.updatedAt;

    final seedKey = conversation.participantIds.firstWhere(
      (id) => id != widget.currentUser.id,
      orElse: () => conversation.id,
    );

    final hasUnread = conversation.unreadCount > 0;

    final cardBg = isDark
        ? (conversation.isPinned
            ? colors.surfaceContainerHighest.withValues(alpha: _hovered ? 0.62 : 0.48)
            : colors.surface.withValues(alpha: _hovered ? 0.96 : 0.82))
        : (conversation.isPinned
            ? colors.primary.withValues(alpha: _hovered ? 0.09 : 0.055)
            : (_hovered
                ? Color.lerp(colors.surface, colors.primary, 0.03)!
                : colors.surface));

    final borderColor = _hovered
        ? colors.primary.withValues(alpha: 0.48)
        : (conversation.isPinned
            ? colors.primary.withValues(alpha: 0.36)
            : colors.outlineVariant.withValues(alpha: isDark ? 0.44 : 0.68));

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: borderColor, width: 1.1),
          boxShadow: _hovered
              ? [
                  BoxShadow(
                    color: isDark
                        ? Colors.black.withValues(alpha: 0.25)
                        : colors.primary.withValues(alpha: 0.07),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(17),
          child: InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: widget.onOpen,
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 14,
                vertical: widget.isCompact ? 9.5 : 12.5,
              ),
              child: Row(
                children: [
                  Stack(
                    children: [
                      CryptoAvatar(
                        seedKey: seedKey,
                        title: title,
                        isGroup: conversation.isGroup,
                        isCommunity: conversation.isCommunity,
                        isSavedMessages: conversation.isSavedMessages,
                        size: widget.isCompact ? 43 : 48,
                        isBlocked: widget.isBlocked,
                      ),
                      if (conversation.isPinned)
                        Positioned(
                          right: -1,
                          bottom: -1,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: colors.primary,
                              shape: BoxShape.circle,
                              border: Border.all(color: colors.surface, width: 1.8),
                            ),
                            child: Icon(
                              Icons.push_pin_rounded,
                              size: 9,
                              color: colors.onPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (conversation.isMuted) ...[
                              Icon(
                                Icons.volume_off_rounded,
                                size: 13.5,
                                color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                              ),
                              const SizedBox(width: 4),
                            ],
                            if (!conversation.isGroup &&
                                conversation.isSafetyVerified) ...[
                              const Icon(
                                Icons.verified_user_rounded,
                                size: 13.5,
                                color: Color(0xFF00DC82),
                              ),
                              const SizedBox(width: 4),
                            ],
                            if (conversation.isCommunity) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6.5,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primary.withValues(alpha: .15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'COMUNIDADE',
                                  style: TextStyle(
                                    fontSize: 9.0,
                                    fontWeight: FontWeight.w800,
                                    color: colors.primary,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: hasUnread ? FontWeight.w800 : FontWeight.w700,
                                  fontSize: widget.isCompact ? 13.8 : 14.8,
                                  letterSpacing: -0.25,
                                ),
                              ),
                            ),
                            if (conversation.category.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primary.withValues(alpha: 0.11),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: colors.primary.withValues(alpha: 0.24),
                                  ),
                                ),
                                child: Text(
                                  conversation.category,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: 8),
                            Text(
                              _formatRelativeTime(lastTime),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w500,
                                color: hasUnread
                                    ? colors.primary
                                    : colors.onSurfaceVariant.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              _previewIcon(),
                              size: 13,
                              color: widget.isBlocked
                                  ? colors.error
                                  : colors.primary.withValues(alpha: 0.85),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: StealthBlur(
                                enabled: widget.stealthMode &&
                                    conversation.messages.isNotEmpty,
                                child: Text(
                                  _subtitlePreview(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: hasUnread
                                        ? colors.onSurface
                                        : colors.onSurfaceVariant.withValues(alpha: 0.88),
                                    fontWeight: hasUnread
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    fontSize: widget.isCompact ? 11.8 : 12.4,
                                    height: 1.25,
                                  ),
                                ),
                              ),
                            ),
                            if (hasUnread) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7.5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primary,
                                  borderRadius: BorderRadius.circular(999),
                                  boxShadow: [
                                    BoxShadow(
                                      color: colors.primary.withValues(alpha: 0.35),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                                child: Text(
                                  '${conversation.unreadCount}',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: colors.onPrimary,
                                  ),
                                ),
                              ),
                            ] else if (conversation.messages.isNotEmpty) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primary.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: colors.primary.withValues(alpha: 0.18),
                                  ),
                                ),
                                child: Text(
                                  '${conversation.messages.length}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  if (widget.onManage == null)
                    Icon(
                      widget.isBlocked ? Icons.block : Icons.chevron_right_rounded,
                      color: colors.onSurfaceVariant.withValues(alpha: 0.5),
                      size: 18,
                    )
                  else
                    PopupMenuButton<String>(
                      tooltip: 'Gerenciar conversa',
                      icon: Icon(
                        widget.isBlocked ? Icons.block : Icons.more_vert_rounded,
                        size: 20,
                        color: colors.onSurfaceVariant,
                      ),
                      onSelected: widget.onManage,
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'pin',
                          child: Row(
                            children: [
                              Icon(
                                conversation.isPinned
                                    ? Icons.push_pin_rounded
                                    : Icons.push_pin_outlined,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                conversation.isPinned
                                    ? 'Desafixar conversa'
                                    : 'Fixar conversa',
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'mute',
                          child: Row(
                            children: [
                              Icon(
                                conversation.isMuted
                                    ? Icons.volume_up_outlined
                                    : Icons.volume_off_outlined,
                                size: 18,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                conversation.isMuted
                                    ? 'Reativar notificações'
                                    : 'Silenciar conversa',
                              ),
                            ],
                          ),
                        ),
                        if (conversation.isGroup)
                          const PopupMenuItem(
                            value: 'share',
                            child: Text('Copiar convite do grupo'),
                          ),
                        if (conversation.isGroup)
                          const PopupMenuItem(
                            value: 'rename',
                            child: Text('Renomear grupo'),
                          ),
                        if (!conversation.isCommunity)
                          PopupMenuItem(
                            value: 'category',
                            child: Text(
                              conversation.category.isEmpty
                                  ? 'Definir categoria'
                                  : 'Alterar categoria',
                            ),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Excluir conversa local'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
