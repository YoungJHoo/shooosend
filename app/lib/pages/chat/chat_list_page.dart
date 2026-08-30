import 'package:flutter/material.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/persistence/chat_message.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/pages/chat/chat_constants.dart';
import 'package:localsend_app/pages/chat/chat_page.dart';
import 'package:localsend_app/pages/chat/global_search_page.dart';
import 'package:localsend_app/pages/chat/web_version_page.dart';
import 'package:localsend_app/provider/chat_history_provider.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/util/device_type_ext.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

/// A single conversation shown in the chat list.
class ChatListEntry {
  final String chatId;
  final String title;
  final IconData icon;
  final Color? iconColor;
  final String? subtitle;
  final int lastTime; // epoch millis; 0 = none
  final int unread;
  final bool online;
  final bool isWeb;
  final bool trusted;
  final Device? device;

  const ChatListEntry({
    required this.chatId,
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.subtitle,
    required this.lastTime,
    required this.unread,
    required this.online,
    required this.isWeb,
    required this.trusted,
    required this.device,
  });
}

/// Builds the list of conversations shown on the home page:
/// the pinned web version, then chats with history, then nearby devices.
List<ChatListEntry> buildChatListEntries({
  required Map<String, List<ChatMessage>> chatHistory,
  required Map<String, Device> nearbyDevices,
  required List<FavoriteDevice> favorites,
  required bool webVersionActive,
}) {
  final entries = <ChatListEntry>[];
  final favoriteFingerprints = favorites.map((f) => f.fingerprint).toSet();
  final trustedAliases = {for (final f in favorites) f.fingerprint: f.alias};

  // 1. Pinned web version
  final webMessages = chatHistory[webChatId] ?? const [];
  final webLast = webMessages.isEmpty ? null : webMessages.last;
  entries.add(
    ChatListEntry(
      chatId: webChatId,
      title: '网页版',
      icon: Icons.language,
      iconColor: const Color(0xFF07C160),
      subtitle: webVersionActive
          ? (webLast != null ? _messagePreview(webLast) : '在浏览器中打开此设备')
          : '点击开启网页版（手机作为临时服务器）',
      lastTime: webLast?.timestamp ?? 0,
      unread: 0,
      online: webVersionActive,
      isWeb: true,
      trusted: false,
      device: null,
    ),
  );

  final handled = <String>{webChatId};

  // 2. Chats with history (matched to a discovered device when possible)
  final historyChats = chatHistory.entries.toList()
    ..sort((a, b) {
      final aTime = a.value.isEmpty ? 0 : a.value.last.timestamp;
      final bTime = b.value.isEmpty ? 0 : b.value.last.timestamp;
      return bTime.compareTo(aTime);
    });

  for (final entry in historyChats) {
    if (handled.contains(entry.key)) {
      continue;
    }
    handled.add(entry.key);
    final messages = entry.value;
    final last = messages.isEmpty ? null : messages.last;
    final device = nearbyDevices[entry.key];
    final favorite = favorites.firstWhereOrNull((f) => f.fingerprint == entry.key);
    final alias = favorite?.alias ?? device?.alias ?? last?.chatId ?? '未知设备';
    entries.add(
      ChatListEntry(
        chatId: entry.key,
        title: alias,
        icon: device?.deviceType.icon ?? Icons.devices_other,
        iconColor: null,
        subtitle: last != null ? _messagePreview(last) : null,
        lastTime: last?.timestamp ?? 0,
        unread: 0,
        online: device != null,
        isWeb: false,
        trusted: favoriteFingerprints.contains(entry.key),
        device: device,
      ),
    );
  }

  // 3. Nearby devices without history yet
  for (final device in nearbyDevices.values) {
    if (handled.contains(device.fingerprint)) {
      continue;
    }
    handled.add(device.fingerprint);
    entries.add(
      ChatListEntry(
        chatId: device.fingerprint,
        title: trustedAliases[device.fingerprint] ?? device.alias,
        icon: device.deviceType.icon,
        iconColor: null,
        subtitle: '在线 · 可发送文件',
        lastTime: 0,
        unread: 0,
        online: true,
        isWeb: false,
        trusted: favoriteFingerprints.contains(device.fingerprint),
        device: device,
      ),
    );
  }

  return entries;
}

String _messagePreview(ChatMessage message) {
  switch (message.kind) {
    case ChatMessageKind.text:
      return message.text ?? '';
    case ChatMessageKind.image:
      return '[图片]';
    case ChatMessageKind.file:
      return '[文件] ${message.fileName ?? ''}';
  }
}

String formatChatTime(int timestamp) {
  if (timestamp <= 0) {
    return '';
  }
  final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(date.year, date.month, date.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) {
    final h = date.hour.toString().padLeft(2, '0');
    final m = date.minute.toString().padLeft(2, '0');
    return '$h:$m';
  } else if (diff == 1) {
    return '昨天';
  } else if (date.year == now.year) {
    return '${date.month}月${date.day}日';
  }
  return '${date.year}/${date.month}/${date.day}';
}

extension on List<FavoriteDevice> {
  FavoriteDevice? firstWhereOrNull(bool Function(FavoriteDevice) test) {
    for (final e in this) {
      if (test(e)) {
        return e;
      }
    }
    return null;
  }
}

/// The WeChat-style conversation list shown on the home page.
class ChatListPage extends StatefulWidget {
  const ChatListPage({super.key});

  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage> with Refena {
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Translations.of(context);
    final chatHistory = context.watch(chatHistoryProvider);
    final nearby = context.watch(nearbyDevicesProvider);
    final favorites = context.watch(favoritesProvider);
    final serverState = context.watch(serverProvider);
    final webVersionActive = serverState?.web != null;

    final entries = buildChatListEntries(
      chatHistory: chatHistory,
      nearbyDevices: nearby.allDevices,
      favorites: favorites,
      webVersionActive: webVersionActive,
    );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        titleSpacing: 16,
        title: const Text(
          'shooosend',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 24),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => context.push(() => const GlobalSearchPage()),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // Search field (WeChat style)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: GestureDetector(
              onTap: () => context.push(() => const GlobalSearchPage()),
              child: Container(
                height: 38,
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.light ? const Color(0xFFF2F2F2) : Colors.white.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 10),
                    Icon(Icons.search, color: Colors.grey.shade500, size: 20),
                    const SizedBox(width: 6),
                    Text('搜索', style: TextStyle(color: Colors.grey.shade500, fontSize: 14)),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: entries.isEmpty
                ? _buildEmpty(context)
                : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 12),
                    itemCount: entries.length,
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return _ConversationTile(entry: entry);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.wifi_tethering, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 16),
          Text('正在发现附近设备…', style: TextStyle(color: Colors.grey.shade500)),
        ],
      ),
    );
  }
}

class _ConversationTile extends StatelessWidget {
  final ChatListEntry entry;

  const _ConversationTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      onTap: () {
        if (entry.isWeb) {
          context.push(() => const WebVersionPage());
        } else if (entry.device != null) {
          context.push(() => ChatPage(chatId: entry.chatId, device: entry.device!));
        } else {
          // The device is offline but has history: open the chat in offline mode.
          context.push(() => ChatPage(chatId: entry.chatId, device: entry.device));
        }
      },
      leading: _Avatar(entry: entry),
      title: Row(
        children: [
          Flexible(
            child: Text(
              entry.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 16),
            ),
          ),
          if (entry.trusted) ...[
            const SizedBox(width: 4),
            Icon(Icons.verified_user, size: 14, color: theme.colorScheme.primary),
          ],
        ],
      ),
      subtitle: Text(
        entry.subtitle ?? '',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            formatChatTime(entry.lastTime),
            style: TextStyle(color: Colors.grey.shade500, fontSize: 11),
          ),
          const SizedBox(height: 4),
          if (entry.unread > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(10)),
              child: Text(
                entry.unread > 99 ? '99+' : '$entry.unread',
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
            )
          else if (!entry.online)
            Text('离线', style: TextStyle(color: Colors.grey.shade400, fontSize: 10)),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final ChatListEntry entry;

  const _Avatar({required this.entry});

  @override
  Widget build(BuildContext context) {
    final color = entry.isWeb
        ? const Color(0xFF07C160)
        : entry.iconColor ??
            (Theme.of(context).brightness == Brightness.light ? Colors.teal : Colors.teal.shade300);
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(entry.icon, color: color, size: 26),
    );
  }
}
