import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nexora/src/models/community_template.dart';
import 'package:nexora/src/models/conversation.dart';
import 'package:nexora/src/services/conversation_tabs_service.dart';
import 'package:nexora/src/services/group_invitation_service.dart';
import 'package:nexora/src/services/identity_protocol.dart';
import 'package:nexora/src/services/local_data_service.dart';
import 'package:nexora/src/services/settings_services.dart';
import 'package:nexora/src/utils/qr_code.dart';
import 'package:nexora/src/views/widgets/app_theme.dart';
import 'package:nexora/src/views/widgets/category_chip_strip.dart';
import 'package:nexora/src/views/widgets/conversation_tile.dart';
import 'package:nexora/src/views/widgets/crypto_avatar.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final _searchController = TextEditingController();
  String _query = '';
  String _chatFilter = 'all';
  String? _categoryFilter;
  final _service = LocalDataService.instance;
  final _settings = SettingsService.instance;

  @override
  void initState() {
    super.initState();
    _service.addListener(_refresh);
    _settings.addListener(_refresh);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _service.removeListener(_refresh);
    _settings.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {
      final selected = _categoryFilter;
      if (selected != null && !_service.conversations.any((chat) =>
          !chat.isCommunity && chat.category.isNotEmpty &&
          (selected.isEmpty || chat.category.toLowerCase() == selected))) {
        _categoryFilter = null;
      }
    });
  }

  Future<void> _copyMyKey() async {
    final key = _service.currentUser.publicKey;
    if (key.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: key));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Seu código de contato foi copiado.',
          ),
        ),
      );
    }
  }

  void _showMyIdentityQrDialog() {
    final user = _service.currentUser;
    if (user.publicKey.isEmpty) return;
    final colors = Theme.of(context).colorScheme;

    showDialog<void>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.qr_code_2_rounded, color: colors.primary, size: 24),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Seu Cartão de Contato P2P',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 310,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: CustomPaint(
                    size: const Size(195, 195),
                    painter: QrCodePainter(
                      data: user.publicKey,
                      color: const Color(0xFF0A0E17),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  user.nickname.isEmpty ? 'Identidade Local' : user.nickname,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Compartilhe este QR Code ou chave pública Ed25519 para iniciar conversas criptografadas.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  child: SelectableText(
                    user.publicKey,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () {
              Navigator.pop(dlgCtx);
              _copyMyKey();
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copiar Chave'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dlgCtx),
            child: const Text('Fechar'),
          ),
        ],
      ),
    );
  }

  void _open(Conversation conversation) {
    if (conversation.participantIds.any(_service.isBlocked)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Contato bloqueado. Desbloqueie nas configurações.'),
        ),
      );
      return;
    }
    ConversationTabsService.instance.openConversation(
      conversation,
      title: _service.conversationName(conversation),
    );
  }

  Future<void> _manage(Conversation conversation, String action) async {
    if (action == 'category') {
      await _editCategory(conversation);
      return;
    }
    if (action == 'pin') {
      await _service.togglePinConversation(conversation.id);
      return;
    }
    if (action == 'mute') {
      await _service.toggleMuteConversation(conversation.id);
      return;
    }
    if (action == 'share') {
      try {
        final code = await GroupInvitationService.export(
          conversation,
          _service,
        );
        await Clipboard.setData(ClipboardData(text: code));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Convite de grupo copiado. Compartilhe com os membros por um canal confiável.',
              ),
            ),
          );
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Não foi possível copiar o convite.')),
          );
        }
      }
      return;
    }
    String name = conversation.title;
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          action == 'delete' ? 'Excluir conversa local?' : 'Renomear grupo',
        ),
        content: action == 'delete'
            ? const Text(
                'Remove o contato e o histórico salvo deste dispositivo. Cópias da outra pessoa permanecem.',
              )
            : Form(
                key: form,
                child: TextFormField(
                  initialValue: name,
                  maxLength: 48,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Nome do grupo'),
                  onChanged: (value) => name = value,
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Informe um nome.'
                      : null,
                ),
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (action == 'delete' || form.currentState!.validate()) {
                Navigator.pop(context, true);
              }
            },
            child: Text(action == 'delete' ? 'Excluir' : 'Salvar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      if (action == 'delete') {
        await _service.deleteConversation(conversation.id);
      } else {
        await _service.renameConversation(conversation.id, name);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível salvar a alteração.')),
        );
      }
    }
  }

  Future<void> _editCategory(Conversation conversation) async {
    final categories = <String, String>{
      for (final template in CommunityTemplate.values)
        if (template != CommunityTemplate.general)
          template.label.toLowerCase(): template.label,
      for (final chat in _service.conversations)
        if (!chat.isCommunity && chat.category.isNotEmpty)
          chat.category.toLowerCase(): chat.category,
    }.values.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    var name = conversation.category;
    final category = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Categoria da conversa'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final label in categories)
                      ActionChip(
                        label: Text(label),
                        onPressed: () => Navigator.pop(context, label),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: name,
                  maxLength: 32,
                  decoration: const InputDecoration(labelText: 'Categoria personalizada'),
                  onChanged: (value) => name = value,
                  onFieldSubmitted: (value) => Navigator.pop(context, value),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (conversation.category.isNotEmpty)
            TextButton(
              onPressed: () => Navigator.pop(context, ''),
              child: const Text('Remover categoria'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
    if (category == null || !mounted) return;
    try {
      await _service.setConversationCategory(conversation.id, category);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível salvar a categoria.')),
        );
      }
    }
  }

  bool conversationBlocked(Conversation c) =>
      c.participantIds.any(_service.isBlocked);

  Future<void> _create() async {
    final form = GlobalKey<FormState>();
    final controller = TextEditingController();
    final result = await showDialog<({String key, String name})>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nova conversa'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Peça à pessoa que copie o código de contato dela no Nexora e cole aqui.',
                  ),
                  const SizedBox(height: 18),
                  TextFormField(
                    controller: controller,
                    autofocus: true,
                    maxLength: 100,
                    minLines: 2,
                    maxLines: 3,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Código de contato',
                      hintText: 'Cole o código compartilhado com você',
                      suffixIcon: IconButton(
                        tooltip: 'Colar da área de transferência',
                        icon: const Icon(Icons.content_paste_rounded),
                        onPressed: () async {
                          final data = await Clipboard.getData('text/plain');
                          final text = data?.text?.trim();
                          if (text != null && text.isNotEmpty) {
                            controller.text = text;
                          }
                        },
                      ),
                    ),
                    validator: (value) {
                      try {
                        final normalized = IdentityProtocol.normalize(
                          value ?? '',
                        );
                        if (normalized == _service.currentUser.publicKey) {
                          return 'Insira o código de outra pessoa.';
                        }
                        return null;
                      } catch (_) {
                        return 'Informe um código de contato válido.';
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton.icon(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(
                  context,
                  (key: controller.text.trim(), name: ''),
                );
              }
            },
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: const Text('Iniciar conversa'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || !mounted) return;
    try {
      final conversation = await _service.createConversation(
        title: result.name,
        participantIds: [_service.currentUser.id, result.key],
      );
      if (mounted) _open(conversation);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível criar a conversa. Confira o código de contato.',
          ),
        ),
      );
    }
  }

  Future<void> _createGroup() async {
    final contacts = _service.conversations
        .where((c) => !c.isGroup)
        .expand((c) => c.participantIds)
        .where(
          (key) =>
              key != _service.currentUser.id &&
              !_service.isBlocked(key) &&
              _service.hasContactName(key),
        )
        .toSet()
        .toList();
    final selected = <String>{};
    var name = '';
    final form = GlobalKey<FormState>();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Criar grupo'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Form(
                key: form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      maxLength: 48,
                      decoration: const InputDecoration(
                        labelText: 'Nome do grupo',
                        prefixIcon: Icon(Icons.groups_outlined),
                      ),
                      onChanged: (value) => name = value,
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Informe um nome.'
                          : null,
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Escolha pelo menos dois contatos da sua lista para criar o grupo.',
                    ),
                    if (contacts.length < 2) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Text(
                          'Conecte-se individualmente com pelo menos dois contatos primeiro para receber seus apelidos.',
                          style: TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    for (final key in contacts)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(_service.contactName(key)),
                        subtitle: Text(
                          AppTheme.formatKeyPreview(key),
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                          ),
                        ),
                        value: selected.contains(key),
                        onChanged: (value) => update(() {
                          if (value == true) {
                            selected.add(key);
                          } else {
                            selected.remove(key);
                          }
                        }),
                      ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: selected.length < 2
                  ? null
                  : () {
                      if (form.currentState!.validate()) {
                        Navigator.pop(dialogContext, true);
                      }
                    },
              child: const Text('Criar grupo'),
            ),
          ],
        ),
      ),
    );
    if (accepted != true || !mounted) return;
    try {
      final group = await _service.createConversation(
        title: name,
        participantIds: [_service.currentUser.id, ...selected],
        isGroup: true,
      );
      if (mounted) {
        await _manage(group, 'share');
      }
      if (mounted) _open(group);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível criar o grupo.')),
        );
      }
    }
  }

  Future<void> _joinGroup() async {
    final controller = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Entrar em grupo'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Cole o convite assinado recebido de um contato confiável.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                enableIMEPersonalizedLearning: false,
                decoration: InputDecoration(
                  labelText: 'Convite do grupo',
                  suffixIcon: IconButton(
                    tooltip: 'Colar convite',
                    icon: const Icon(Icons.content_paste_rounded),
                    onPressed: () async {
                      final data = await Clipboard.getData('text/plain');
                      final text = data?.text?.trim();
                      if (text != null && text.isNotEmpty) {
                        controller.text = text;
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Entrar'),
          ),
        ],
      ),
    );
    final code = controller.text.trim();
    controller.dispose();
    if (accepted != true || !mounted) return;
    try {
      final group = await GroupInvitationService.import(code, _service);
      if (mounted) _open(group);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Convite inválido, contato bloqueado ou você não está entre os participantes.',
            ),
          ),
        );
      }
    }
  }

  Widget _buildFilterChip(String id, String label, IconData icon, int count) =>
      FilterPill(
        label: label,
        icon: icon,
        count: count,
        selected: _chatFilter == id,
        onTap: () => setState(() => _chatFilter = id),
      );

  Widget _categoryChip(String? id, String label) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: _categoryFilter == id,
      onSelected: (selected) =>
          setState(() => _categoryFilter = selected ? id : null),
    ),
  );

  Future<void> _openVault() async {
    final vault = await _service.getOrCreateSavedMessages();
    if (mounted) _open(vault);
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => _buildConversations(
      context,
      PageFrame.gutter(constraints.maxWidth),
    ),
  );

  Widget _buildIdentityStrip(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final user = _service.currentUser;
    return FrostedCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Row(
        children: [
          CryptoAvatar(
            seedKey: user.publicKey,
            title: user.nickname.isEmpty ? 'N' : user.nickname,
            size: 36,
            isOnline: true,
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
                        user.nickname.isEmpty
                            ? 'Sua identidade'
                            : user.nickname,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    const StatusPill(
                      label: 'E2EE',
                      icon: Icons.lock_rounded,
                      color: AppTheme.success,
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xxs),
                Text(
                  AppTheme.formatKeyPreview(user.publicKey),
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copiar código',
            onPressed: _copyMyKey,
            icon: const Icon(Icons.copy_rounded, size: 18),
          ),
          IconButton(
            tooltip: 'QR Code',
            onPressed: _showMyIdentityQrDialog,
            icon: const Icon(Icons.qr_code_2_rounded, size: 20),
          ),
          IconButton(
            tooltip: 'Cofre (mensagens salvas)',
            onPressed: _openVault,
            icon: const Icon(Icons.bookmark_outline_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    final IconData icon;
    final String title;
    final String message;
    final List<Widget> actions;
    if (_query.isNotEmpty) {
      icon = Icons.search_off_rounded;
      title = 'Nenhum resultado encontrado';
      message = 'Verifique se digitou o nome corretamente ou limpe a busca.';
      actions = [
        OutlinedButton(onPressed: _clearSearch, child: const Text('Limpar busca')),
      ];
    } else if (_categoryFilter != null) {
      icon = Icons.filter_alt_off_outlined;
      title = 'Nenhuma conversa neste filtro';
      message = 'Selecione outra categoria ou limpe os filtros.';
      actions = [
        OutlinedButton(
          onPressed: () => setState(() => _categoryFilter = null),
          child: const Text('Mostrar todas as categorias'),
        ),
      ];
    } else if (_chatFilter == 'groups') {
      icon = Icons.groups_outlined;
      title = 'Nenhum grupo ativo';
      message = 'Crie um grupo ou entre com um convite criptografado.';
      actions = [
        FilledButton.icon(
          onPressed: _createGroup,
          icon: const Icon(Icons.add_rounded, size: 17),
          label: const Text('Criar grupo'),
        ),
        OutlinedButton(onPressed: _joinGroup, child: const Text('Usar convite')),
      ];
    } else {
      icon = Icons.forum_outlined;
      title = 'Nenhuma conversa ainda';
      message =
          'Adicione um contato com o código P2P dele para iniciar um chat privado.';
      actions = [
        FilledButton.icon(
          onPressed: _create,
          icon: const Icon(Icons.add_rounded, size: 17),
          label: const Text('Nova conversa'),
        ),
        OutlinedButton(onPressed: _joinGroup, child: const Text('Entrar em grupo')),
      ];
    }
    return EmptyState(
      icon: icon,
      title: title,
      message: message,
      actions: actions,
    );
  }

  Widget _buildConversations(BuildContext context, double gutter) {
    final user = _service.currentUser;
    final nonCommunity = _service.conversations.where((c) => !c.isCommunity).toList();
    final totalCount = nonCommunity.length;
    final directCount = nonCommunity.where((c) => !c.isGroup && !c.isSavedMessages).length;
    final groupsCount = nonCommunity.where((c) => c.isGroup).length;
    final pinnedCount = nonCommunity.where((c) => c.isPinned || c.unreadCount > 0).length;
    final categories = <String, String>{
      for (final chat in nonCommunity)
        if (chat.category.isNotEmpty) chat.category.toLowerCase(): chat.category,
    };
    final categoryKeys = categories.keys.toList()..sort();

    final filteredByTab = nonCommunity.where((c) {
      if (_chatFilter == 'direct') {
        return !c.isGroup && !c.isSavedMessages;
      }
      if (_chatFilter == 'groups') {
        return c.isGroup;
      }
      if (_chatFilter == 'pinned') {
        return c.isPinned || c.unreadCount > 0;
      }
      return true;
    });

    final conversations =
        filteredByTab
            .where(
              (c) =>
                  (_categoryFilter == null ||
                      c.category.toLowerCase() == _categoryFilter) &&
                  _service.conversationName(c).toLowerCase().contains(_query),
            )
            .toList()
          ..sort((a, b) {
            if (a.isPinned != b.isPinned) {
              return a.isPinned ? -1 : 1;
            }
            return b.updatedAt.compareTo(a.updatedAt);
          });

    return PageFrame(
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(gutter, AppSpace.xl, gutter, 0),
            sliver: SliverList.list(
              children: [
                PageHeading(
                  title: 'Conversas',
                  description: 'Mensagens P2P com criptografia de ponta a ponta.',
                  actions: [
                    FilledButton.icon(
                      onPressed: _create,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Nova conversa'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _createGroup,
                      icon: const Icon(Icons.group_add_outlined, size: 18),
                      label: const Text('Grupo'),
                    ),
                    PopupMenuButton<VoidCallback>(
                      tooltip: 'Mais ações',
                      onSelected: (action) => action(),
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: _joinGroup,
                          child: const ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.login_rounded, size: 18),
                            title: Text('Entrar em grupo com convite'),
                          ),
                        ),
                        PopupMenuItem(
                          value: _openVault,
                          child: const ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.bookmark_outline_rounded, size: 18),
                            title: Text('Mensagens salvas (Cofre)'),
                          ),
                        ),
                        if (user.publicKey.isNotEmpty) ...[
                          const PopupMenuDivider(),
                          PopupMenuItem(
                            value: _showMyIdentityQrDialog,
                            child: const ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.qr_code_2_rounded, size: 18),
                              title: Text('Meu QR Code de contato'),
                            ),
                          ),
                          PopupMenuItem(
                            value: _copyMyKey,
                            child: const ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.copy_rounded, size: 18),
                              title: Text('Copiar meu código P2P'),
                            ),
                          ),
                        ],
                      ],
                      child: const SizedBox.square(
                        dimension: 40,
                        child: Icon(Icons.more_horiz_rounded, size: 20),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpace.xl - 4),
                if (user.publicKey.isNotEmpty) ...[
                  _buildIdentityStrip(context),
                  const SizedBox(height: AppSpace.md),
                ],
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Buscar conversas',
                    prefixIcon: const Icon(Icons.search_rounded, size: 19),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 17),
                            tooltip: 'Limpar busca',
                            onPressed: _clearSearch,
                          )
                        : null,
                  ),
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                ),
                const SizedBox(height: AppSpace.md),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip('all', 'Todas', Icons.inbox_outlined, totalCount),
                      const SizedBox(width: AppSpace.xs),
                      _buildFilterChip(
                        'direct',
                        'Contatos',
                        Icons.person_outline_rounded,
                        directCount,
                      ),
                      const SizedBox(width: AppSpace.xs),
                      _buildFilterChip(
                        'groups',
                        'Grupos',
                        Icons.groups_outlined,
                        groupsCount,
                      ),
                      const SizedBox(width: AppSpace.xs),
                      _buildFilterChip(
                        'pinned',
                        'Fixadas e novas',
                        Icons.push_pin_outlined,
                        pinnedCount,
                      ),
                    ],
                  ),
                ),
                if (categoryKeys.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.sm),
                  CategoryChipStrip(
                    children: [
                      _categoryChip(null, 'Todas as categorias'),
                      _categoryChip('', 'Sem categoria'),
                      for (final key in categoryKeys)
                        _categoryChip(key, categories[key]!),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpace.md),
              ],
            ),
          ),
          if (conversations.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
                child: Center(child: _buildEmptyState()),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 32),
              sliver: SliverList.builder(
                itemCount: conversations.length,
                findChildIndexCallback: (Key key) {
                  if (key is ValueKey<String>) {
                    final id = key.value;
                    final idx = conversations.indexWhere((c) => 'conv_${c.id}' == id);
                    return idx != -1 ? idx : null;
                  }
                  return null;
                },
                itemBuilder: (context, index) {
                  final isCompact =
                      _settings.settings.layoutDensity == 'compact';
                  return Padding(
                    key: ValueKey('conv_${conversations[index].id}'),
                    padding: EdgeInsets.only(bottom: isCompact ? 1 : 2),
                    child: ConversationTile(
                      conversation: conversations[index],
                      displayName: _service.conversationName(
                        conversations[index],
                      ),
                      currentUser: _service.currentUser,
                      isBlocked: conversationBlocked(conversations[index]),
                      stealthMode: _settings.settings.stealthMode,
                      isCompact: isCompact,
                      onManage: (action) =>
                          _manage(conversations[index], action),
                      onOpen: () => _open(conversations[index]),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
