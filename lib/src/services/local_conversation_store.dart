import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:nexora/src/models/conversation.dart';

typedef ConversationPayload = ({Map<String, String> contacts, List<Conversation> conversations});

class LocalConversationStore {
  LocalConversationStore({FlutterSecureStorage? storage}) : _storage = storage ?? const FlutterSecureStorage();
  final FlutterSecureStorage _storage;
  String keyFor(String ownerId) => 'nexora.conversations.v2.${base64UrlEncode(utf8.encode(ownerId))}';

  Future<ConversationPayload?> load(String ownerId) async {
    final raw = await _storage.read(key: keyFor(ownerId));
    if (raw == null) return null;
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    if (decoded['v'] != 2 || decoded['owner'] != ownerId) {
      throw const FormatException('Dados de conversas inválidos.');
    }
    final contacts = <String, String>{};
    final rawContacts = decoded['contacts'] as Map<String, dynamic>? ?? {};
    for (final entry in rawContacts.entries) {
      final name = entry.value;
      if (name is String) contacts[entry.key] = name;
    }
    final rawConversations = decoded['conversations'];
    if (rawConversations is! List) {
      throw const FormatException('Dados de conversas inválidos.');
    }
    return (
      contacts: contacts,
      conversations: rawConversations
          .map((value) => Conversation.fromMap(value as Map<String, dynamic>))
          .toList(growable: false),
    );
  }

  Future<void> persist({
    required String ownerId,
    required Map<String, String> contacts,
    required List<Conversation> conversations,
  }) async {
    final payload = {
      'v': 2,
      'owner': ownerId,
      'contacts': Map<String, String>.from(contacts),
      'conversations': conversations.map((chat) => chat.toMap()).toList(),
    };
    final serialized =
        (conversations.length > 5 ||
            conversations.any((chat) => chat.messages.length > 20))
        ? await compute(_serialize, payload)
        : jsonEncode(payload);
    await _storage.write(key: keyFor(ownerId), value: serialized);
  }
  static String _serialize(Map<String, dynamic> payload) => jsonEncode(payload);
}