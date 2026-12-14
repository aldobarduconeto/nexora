import 'package:flutter/material.dart';
import 'package:nexora/src/models/conversation.dart';
import 'package:nexora/src/services/app_lock_service.dart';
import 'package:nexora/src/services/conversation_tabs_service.dart';
import 'package:nexora/src/services/local_data_service.dart';
import 'package:nexora/src/services/notification_service.dart';
import 'package:nexora/src/services/settings_services.dart';
import 'package:nexora/src/utils/app_text.dart';
import 'package:nexora/src/views/communities.dart';
import 'package:nexora/src/views/home.dart';
import 'package:nexora/src/views/p2p_chat.dart';
import 'package:nexora/src/views/settings.dart';
import 'package:nexora/src/views/widgets/adaptive_workspace.dart';
import 'package:nexora/src/views/widgets/app_theme.dart';
import 'package:nexora/src/views/widgets/integrated_header_bar.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final _settings = SettingsService.instance;
  final _user = LocalDataService.instance;
  final _tabs = ConversationTabsService.instance;
  final _appLock = AppLockService.instance;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _settings.addListener(_refresh);
    _tabs.addListener(_refresh);
  }

  @override
  void dispose() {
    _settings.removeListener(_refresh);
    _tabs.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _selectDestination(int value) {
    setState(() => _index = value);
    _tabs.openHome();
  }

  Future<void> _openVault() async {
    final vault = await _user.getOrCreateSavedMessages();
    if (!mounted) return;
    _tabs.openConversation(vault, title: 'Mensagens Salvas');
  }

  void _showNotifications() {
    final notifications = NotificationService.instance;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => DraggableScrollableSheet(
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) {
          final history = notifications.history;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Central de notificações',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    if (history.isNotEmpty)
                      TextButton(
                        onPressed: () async {
                          await notifications.clearHistory();
                          if (sheetContext.mounted) setState(() {});
                        },
                        child: const Text('Limpar'),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: history.isEmpty
                    ? const Center(child: Text('Nenhuma notificação recente'))
                    : ListView.builder(
                        controller: scrollController,
                        itemCount: history.length,
                        itemBuilder: (context, index) {
                          final item = history[index];
                          return ListTile(
                            leading: const Icon(Icons.notifications_outlined),
                            title: Text(item.title),
                            subtitle: Text(item.body),
                            trailing: Text(
                              '${item.createdAt.hour.toString().padLeft(2, '0')}:${item.createdAt.minute.toString().padLeft(2, '0')}',
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showQuickSearch() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => _QuickSearchDialog(
        onConversationSelected: (conversation) {
          Navigator.pop(dialogContext);
          _tabs.openConversation(
            conversation,
            title: _user.conversationName(conversation),
          );
        },
        onOpenChats: () {
          Navigator.pop(dialogContext);
          _selectDestination(0);
        },
        onOpenCommunities: () {
          Navigator.pop(dialogContext);
          _selectDestination(1);
        },
        onOpenSettings: () {
          Navigator.pop(dialogContext);
          _selectDestination(2);
        },
        onOpenVault: () async {
          Navigator.pop(dialogContext);
          await _openVault();
        },
      ),
    );
  }

  void _showNewConversationActions() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.person_add_alt_1_rounded),
                title: const Text('Nova conversa P2P'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _selectDestination(0);
                },
              ),
              ListTile(
                leading: const Icon(Icons.group_add_rounded),
                title: const Text('Criar ou entrar em grupo'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _selectDestination(0);
                },
              ),
              ListTile(
                leading: const Icon(Icons.bookmark_outline_rounded),
                title: const Text('Mensagens salvas'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openVault();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final settings = _settings.settings;
        final wide = AdaptiveWorkspace.useSideNavigation(
          constraints.maxWidth,
          settings.navigationStyle,
        );
        final splitView =
            _index != 2 &&
            AdaptiveWorkspace.supportsSplitView(constraints.maxWidth);
        final conversationTabs = _tabs.tabs
            .where((tab) => !tab.isHome)
            .toList(growable: false);
        final activeDetail = conversationTabs.indexWhere(
          (tab) => tab.id == _tabs.activeTab.id,
        );

        final homeContent = IndexedStack(
          index: _index,
          children: const [HomePage(), CommunitiesPage(), SettingsPage()],
        );
        final detail = IndexedStack(
          index: activeDetail < 0 ? null : activeDetail,
          children: [
            for (final tab in conversationTabs)
              KeyedSubtree(
                key: ValueKey('tab_${tab.id}'),
                child: TickerMode(
                  enabled: tab.id == _tabs.activeTab.id,
                  child: P2PChatPage(
                    conversation: tab.conversation!,
                    conversationTitle: tab.title,
                    isTabMode: true,
                  ),
                ),
              ),
          ],
        );

        return Scaffold(
          body: Column(
            children: [
              IntegratedHeaderBar(
                onNewConversation: _showNewConversationActions,
                onSearchPressed: _showQuickSearch,
                onNotificationsPressed: _showNotifications,
                onToggleTheme: () => _settings.updateSetting(
                  (state) => state.copyWith(isDarkMode: !state.isDarkMode),
                ),
                onOpenSettings: () => _selectDestination(2),
                onOpenVault: _openVault,
              ),
              Expanded(
                child: SafeArea(
                  top: false,
                  bottom: false,
                  child: Row(
                    children: [
                      if (wide)
                        _ModernActivityRail(
                          selectedIndex: _index,
                          onDestinationSelected: _selectDestination,
                          extended: constraints.maxWidth >= 1240,
                          onOpenVault: _openVault,
                          onToggleTheme: () => _settings.updateSetting(
                            (state) =>
                                state.copyWith(isDarkMode: !state.isDarkMode),
                          ),
                          onLockApp: _appLock.hasPin ? _appLock.lockNow : null,
                          isDarkMode: settings.isDarkMode,
                        ),
                      Expanded(
                        child: AdaptiveWorkspace(
                          home: homeContent,
                          detail: detail,
                          detailOpen: activeDetail >= 0,
                          splitView: splitView,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: (wide || (activeDetail >= 0 && !splitView))
              ? null
              : DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant
                            .withValues(alpha: 0.4),
                      ),
                    ),
                  ),
                  child: NavigationBar(
                    height: 68,
                    selectedIndex: _index,
                    onDestinationSelected: _selectDestination,
                    labelBehavior:
                        NavigationDestinationLabelBehavior.alwaysShow,
                    destinations: [
                      NavigationDestination(
                        icon: const Icon(Icons.chat_bubble_outline_rounded),
                        selectedIcon: const Icon(Icons.chat_bubble_rounded),
                        label: AppText.chats.of(context),
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.hub_outlined),
                        selectedIcon: const Icon(Icons.hub_rounded),
                        label: AppText.communities.of(context),
                      ),
                      NavigationDestination(
                        icon: const Icon(Icons.settings_outlined),
                        selectedIcon: const Icon(Icons.settings_rounded),
                        label: AppText.settings.of(context),
                      ),
                    ],
                  ),
                ),
        );
      },
    );
  }
}

class _QuickSearchDialog extends StatefulWidget {
  const _QuickSearchDialog({
    required this.onConversationSelected,
    required this.onOpenChats,
    required this.onOpenCommunities,
    required this.onOpenSettings,
    required this.onOpenVault,
  });

  final ValueChanged<Conversation> onConversationSelected;
  final VoidCallback onOpenChats;
  final VoidCallback onOpenCommunities;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenVault;

  @override
  State<_QuickSearchDialog> createState() => _QuickSearchDialogState();
}

class _QuickSearchDialogState extends State<_QuickSearchDialog> {
  final _query = TextEditingController();
  final _user = LocalDataService.instance;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final normalized = _query.text.trim().toLowerCase();
    final conversations = _user.conversations
        .where((conversation) {
          if (normalized.isEmpty) return true;
          final name = _user.conversationName(conversation).toLowerCase();
          final lastMessage = conversation.messages.isEmpty
              ? ''
              : conversation.messages.last.textMsg.toLowerCase();
          return name.contains(normalized) || lastMessage.contains(normalized);
        })
        .take(normalized.isEmpty ? 5 : 20)
        .toList(growable: false);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540, maxHeight: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: TextField(
                controller: _query,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Buscar conversas e ações',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView(
                padding: const EdgeInsets.all(8),
                shrinkWrap: true,
                children: [
                  if (conversations.isNotEmpty)
                    SectionLabel(
                      'Conversas',
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                    ),
                  for (final conversation in conversations)
                    ListTile(
                      leading: const Icon(Icons.chat_bubble_outline_rounded),
                      title: Text(_user.conversationName(conversation)),
                      subtitle: conversation.messages.isEmpty
                          ? null
                          : Text(
                              conversation.messages.last.textMsg,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                      onTap: () => widget.onConversationSelected(conversation),
                    ),
                  SectionLabel(
                    'Ações',
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
                  ),
                  _searchAction(
                    icon: Icons.chat_rounded,
                    title: 'Abrir conversas',
                    onTap: widget.onOpenChats,
                  ),
                  _searchAction(
                    icon: Icons.hub_outlined,
                    title: 'Abrir comunidades',
                    onTap: widget.onOpenCommunities,
                  ),
                  _searchAction(
                    icon: Icons.tune_rounded,
                    title: 'Abrir configurações',
                    onTap: widget.onOpenSettings,
                  ),
                  _searchAction(
                    icon: Icons.bookmark_outline_rounded,
                    title: 'Abrir mensagens salvas',
                    onTap: widget.onOpenVault,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _searchAction({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    final normalized = _query.text.trim().toLowerCase();
    if (normalized.isNotEmpty && !title.toLowerCase().contains(normalized)) {
      return const SizedBox.shrink();
    }
    return ListTile(leading: Icon(icon), title: Text(title), onTap: onTap);
  }
}

class _ModernActivityRail extends StatelessWidget {
  const _ModernActivityRail({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.extended,
    required this.onOpenVault,
    required this.onToggleTheme,
    required this.isDarkMode,
    this.onLockApp,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final bool extended;
  final VoidCallback onOpenVault;
  final VoidCallback onToggleTheme;
  final VoidCallback? onLockApp;
  final bool isDarkMode;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: BorderDirectional(
          end: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.6)),
        ),
      ),
      child: NavigationRail(
        selectedIndex: selectedIndex,
        onDestinationSelected: onDestinationSelected,
        extended: extended,
        scrollable: true,
        minWidth: 68,
        minExtendedWidth: 184,
        destinations: [
          NavigationRailDestination(
            icon: const Icon(Icons.chat_bubble_outline_rounded),
            selectedIcon: const Icon(Icons.chat_bubble_rounded),
            label: Text(AppText.chats.of(context)),
          ),
          NavigationRailDestination(
            icon: const Icon(Icons.hub_outlined),
            selectedIcon: const Icon(Icons.hub_rounded),
            label: Text(AppText.communities.of(context)),
          ),
          NavigationRailDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings_rounded),
            label: Text(AppText.settings.of(context)),
          ),
        ],
        trailing: Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Wrap(
            direction: extended ? Axis.horizontal : Axis.vertical,
            spacing: 4,
            children: [
              IconButton(
                tooltip: 'Mensagens salvas',
                icon: const Icon(Icons.bookmark_outline_rounded),
                onPressed: onOpenVault,
              ),
              if (onLockApp != null)
                IconButton(
                  tooltip: 'Bloquear cofre',
                  icon: const Icon(Icons.lock_outline_rounded),
                  onPressed: onLockApp,
                ),
              IconButton(
                tooltip: isDarkMode ? 'Tema claro' : 'Tema escuro',
                icon: Icon(
                  isDarkMode
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                ),
                onPressed: onToggleTheme,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
