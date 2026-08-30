import 'package:localsend_app/model/persistence/chat_message.dart';
import 'package:localsend_app/provider/persistence_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';

const _maxMessagesPerChat = 1000;

/// This provider stores the chat history of all devices.
///
/// State: `Map<chatId, List<ChatMessage>>` where [ChatMessage.chatId] is the
/// device fingerprint. Messages are stored in chronological order.
/// It automatically saves the history to the device's storage.
final chatHistoryProvider = ReduxProvider<ChatHistoryService, Map<String, List<ChatMessage>>>((ref) {
  return ChatHistoryService(ref.read(persistenceProvider));
});

class ChatHistoryService extends ReduxNotifier<Map<String, List<ChatMessage>>> {
  final PersistenceService _persistence;

  ChatHistoryService(this._persistence);

  @override
  Map<String, List<ChatMessage>> init() => _persistence.getChatHistoryMap();

  Future<void> _persist(Map<String, List<ChatMessage>> value) async {
    await _persistence.setChatHistoryMap(value);
  }
}

/// Adds a message to a chat.
class AddChatMessageAction extends AsyncReduxAction<ChatHistoryService, Map<String, List<ChatMessage>>> {
  final ChatMessage message;

  AddChatMessageAction(this.message);

  @override
  Future<Map<String, List<ChatMessage>>> reduce() async {
    final existing = state[message.chatId] ?? <ChatMessage>[];
    final updated = [...existing, message].take(_maxMessagesPerChat).toList();
    final newState = {...state, message.chatId: updated};
    await notifier._persist(newState);
    return newState;
  }
}

/// Adds multiple messages to a chat (used when forwarding multiple files).
class AddChatMessagesAction extends AsyncReduxAction<ChatHistoryService, Map<String, List<ChatMessage>>> {
  final List<ChatMessage> messages;

  AddChatMessagesAction(this.messages);

  @override
  Future<Map<String, List<ChatMessage>>> reduce() async {
    if (messages.isEmpty) {
      return state;
    }
    var newState = state;
    for (final group in _groupByChat(messages).entries) {
      final existing = newState[group.key] ?? <ChatMessage>[];
      newState = {...newState, group.key: [...existing, ...group.value].take(_maxMessagesPerChat).toList()};
    }
    await notifier._persist(newState);
    return newState;
  }

  static Map<String, List<ChatMessage>> _groupByChat(List<ChatMessage> messages) {
    final map = <String, List<ChatMessage>>{};
    for (final message in messages) {
      (map[message.chatId] ??= []).add(message);
    }
    return map;
  }
}

/// Updates the delivery status of a message by its id.
class UpdateChatMessageStatusAction extends AsyncReduxAction<ChatHistoryService, Map<String, List<ChatMessage>>> {
  final String chatId;
  final String messageId;
  final String status;

  UpdateChatMessageStatusAction({
    required this.chatId,
    required this.messageId,
    required this.status,
  });

  @override
  Future<Map<String, List<ChatMessage>>> reduce() async {
    final existing = state[chatId];
    if (existing == null) {
      return state;
    }
    final newMessages = existing.map((m) => m.id == messageId ? m.copyWith(status: status) : m).toList();
    final newState = Map<String, List<ChatMessage>>.from(state);
    newState[chatId] = newMessages;
    await notifier._persist(newState);
    return newState;
  }
}

/// Updates the delivery status of all messages belonging to a transfer session.
class UpdateChatMessageStatusBySessionAction extends AsyncReduxAction<ChatHistoryService, Map<String, List<ChatMessage>>> {
  final String sessionId;
  final String status;

  UpdateChatMessageStatusBySessionAction({
    required this.sessionId,
    required this.status,
  });

  @override
  Future<Map<String, List<ChatMessage>>> reduce() async {
    var changed = false;
    final newState = state.map<String, List<ChatMessage>>((chatId, messages) {
      final updated = messages.map((m) {
        if (m.sessionId == sessionId && m.status != status) {
          changed = true;
          return m.copyWith(status: status);
        }
        return m;
      }).toList();
      return MapEntry(chatId, updated);
    });
    if (!changed) {
      return state;
    }
    await notifier._persist(newState);
    return newState;
  }
}

/// Removes a single message from a chat.
class RemoveChatMessageAction extends AsyncReduxAction<ChatHistoryService, Map<String, List<ChatMessage>>> {
  final String chatId;
  final String messageId;

  RemoveChatMessageAction({
    required this.chatId,
    required this.messageId,
  });

  @override
  Future<Map<String, List<ChatMessage>>> reduce() async {
    final existing = state[chatId];
    if (existing == null) {
      return state;
    }
    final updated = existing.where((m) => m.id != messageId).toList();
    final newState = {...state};
    if (updated.isEmpty) {
      newState.remove(chatId);
    } else {
      newState[chatId] = updated;
    }
    await notifier._persist(newState);
    return newState;
  }
}

/// Clears all messages of a chat.
class ClearChatAction extends AsyncReduxAction<ChatHistoryService, Map<String, List<ChatMessage>>> {
  final String chatId;

  ClearChatAction(this.chatId);

  @override
  Future<Map<String, List<ChatMessage>>> reduce() async {
    if (!state.containsKey(chatId)) {
      return state;
    }
    final newState = {...state}..remove(chatId);
    await notifier._persist(newState);
    return newState;
  }
}
