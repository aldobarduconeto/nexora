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
    final theme = Theme.of(context);
    final conversation = widget.conversation;
    final title = widget.displayName;
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final lastTime = conversation.messages.isNotEmpty
        ? conversation.messages.last.sentAt
        : conversation.updatedAt;

    final seedKey = conversation.participantIds.firstWhere(
      (id) => id != widget.currentUser.id,
      orElse: () => conversation.id,
    );

    final hasUnread = conversation.unreadCount > 0;
    final radius = BorderRadius.circular(AppRadius.lg - 2);
    final background = _hovered
        ? colors.onSurface.withValues(alpha: isDark ? 0.05 : 0.035)
        : (conversation.isPinned
              ? colors.onSurface.withValues(alpha: isDark ? 0.025 : 0.018)
              : Colors.transparent);
    final muted = colors.onSurfaceVariant;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        decoration: BoxDecoration(color: background, borderRadius: radius),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: widget.onOpen,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                10,
                widget.isCompact ? 7 : 10,
                4,
                widget.isCompact ? 7 : 10,
              ),
              child: Row(
                children: [
                  CryptoAvatar(
                    seedKey: seedKey,
                    title: title,
                    isGroup: conversation.isGroup,
                    isCommunity: conversation.isCommunity,
                    isSavedMessages: conversation.isSavedMessages,
                    size: widget.isCompact ? 38 : 44,
                    isBlocked: widget.isBlocked,
                  ),
                  const SizedBox(width: AppSpace.md),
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
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: widget.isCompact ? 13.5 : 14.5,
                                  fontWeight: hasUnread
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                ),
                              ),
                            ),
                            if (!conversation.isGroup &&
                                conversation.isSafetyVerified) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.verified_rounded,
                                size: 14,
                                color: AppTheme.success,
                              ),
                            ],
                            if (conversation.isPinned) ...[
                              const SizedBox(width: 4),
                              Icon(Icons.push_pin_rounded, size: 13, color: muted),
                            ],
                            if (conversation.isMuted) ...[
                              const SizedBox(width: 4),
                              Icon(Icons.volume_off_rounded, size: 13, color: muted),
                            ],
                            if (conversation.isCommunity) ...[
                              const SizedBox(width: 6),
                              const StatusPill(label: 'Comunidade'),
                            ],
                            if (conversation.category.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              StatusPill(
                                label: conversation.category,
                                color: muted,
                              ),
                            ],
                            const Spacer(),
                            const SizedBox(width: AppSpace.sm),
                            Text(
                              _formatRelativeTime(lastTime),
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: hasUnread
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: hasUnread ? colors.primary : muted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              _previewIcon(),
                              size: 13,
                              color: widget.isBlocked
                                  ? colors.error
                                  : muted.withValues(alpha: 0.8),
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
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontSize: widget.isCompact ? 12 : 12.5,
                                    height: 1.3,
                                    color: hasUnread ? colors.onSurface : muted,
                                    fontWeight: hasUnread
                                        ? FontWeight.w500
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                            ),
                            if (hasUnread) ...[
                              const SizedBox(width: AppSpace.sm),
                              Container(
                                constraints: const BoxConstraints(minWidth: 20),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: conversation.isMuted
                                      ? muted.withValues(alpha: 0.5)
                                      : colors.primary,
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.pill,
                                  ),
                                ),
                                child: Text(
                                  conversation.unreadCount > 99
                                      ? '99+'
                                      : '${conversation.unreadCount}',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: colors.onPrimary,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (widget.onManage == null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(
                        widget.isBlocked
                            ? Icons.block
                            : Icons.chevron_right_rounded,
                        color: muted.withValues(alpha: 0.5),
                        size: 18,
                      ),
                    )
                  else
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 120),
                      opacity: _hovered || widget.isBlocked ? 1 : 0.55,
                      child: PopupMenuButton<String>(
                        tooltip: 'Gerenciar conversa',
                        icon: Icon(
                          widget.isBlocked
                              ? Icons.block
                              : Icons.more_horiz_rounded,
                          size: 19,
                          color: muted,
                        ),
                        onSelected: widget.onManage,
                        itemBuilder: (_) => [
                          _menuItem(
                            'pin',
                            conversation.isPinned
                                ? Icons.push_pin_rounded
                                : Icons.push_pin_outlined,
                            conversation.isPinned
                                ? 'Desafixar conversa'
                                : 'Fixar conversa',
                          ),
                          _menuItem(
                            'mute',
                            conversation.isMuted
                                ? Icons.volume_up_outlined
                                : Icons.volume_off_outlined,
                            conversation.isMuted
                                ? 'Reativar notificações'
                                : 'Silenciar conversa',
                          ),
                          if (conversation.isGroup)
                            _menuItem(
                              'share',
                              Icons.link_rounded,
                              'Copiar convite do grupo',
                            ),
                          if (conversation.isGroup)
                            _menuItem(
                              'rename',
                              Icons.edit_outlined,
                              'Renomear grupo',
                            ),
                          if (!conversation.isCommunity)
                            _menuItem(
                              'category',
                              Icons.label_outline_rounded,
                              conversation.category.isEmpty
                                  ? 'Definir categoria'
                                  : 'Alterar categoria',
                            ),
                          const PopupMenuDivider(),
                          _menuItem(
                            'delete',
                            Icons.delete_outline_rounded,
                            'Excluir conversa local',
                            color: colors.error,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _menuItem(
    String value,
    IconData icon,
    String label, {
    Color? color,
  }) => PopupMenuItem(
    value: value,
    child: Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 10),
        Text(label, style: color == null ? null : TextStyle(color: color)),
      ],
    ),
  );
}
