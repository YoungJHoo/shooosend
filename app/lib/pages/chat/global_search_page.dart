import 'package:flutter/material.dart';
import 'package:localsend_app/model/persistence/chat_message.dart';
import 'package:localsend_app/pages/chat/chat_page.dart';
import 'package:localsend_app/provider/chat_history_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/util/device_type_ext.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

/// Global search across chats and messages ("搜索").
class GlobalSearchPage extends StatefulWidget {
  const GlobalSearchPage({super.key});

  @override
  State<GlobalSearchPage> createState() => _GlobalSearchPageState();
}

class _GlobalSearchPageState extends State<GlobalSearchPage> with Refena {
  final TextEditingController _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatHistory = context.watch(chatHistoryProvider);
    final nearby = context.watch(nearbyDevicesProvider);
    final query = _query.trim().toLowerCase();

    final matchedChats = <({String chatId, String title, ChatMessage? last})>[];
    final matchedMessages = <({String chatId, ChatMessage message})>[];

    if (query.isNotEmpty) {
      // Chat titles
      for (final entry in chatHistory.entries) {
        final device = nearby.allDevices[entry.key];
        final title = device?.alias ?? '';
        if (title.toLowerCase().contains(query)) {
          matchedChats.add((chatId: entry.key, title: title, last: entry.value.isEmpty ? null : entry.value.last));
        }
      }
      for (final device in nearby.allDevices.values) {
        if (device.alias.toLowerCase().contains(query) && !matchedChats.any((c) => c.chatId == device.fingerprint)) {
          matchedChats.add((chatId: device.fingerprint, title: device.alias, last: null));
        }
      }

      // Messages
      for (final entry in chatHistory.entries) {
        for (final message in entry.value) {
          final haystack = switch (message.kind) {
            ChatMessageKind.text => (message.text ?? '').toLowerCase(),
            ChatMessageKind.image => '[图片]',
            ChatMessageKind.file => (message.fileName ?? '').toLowerCase(),
          };
          if (haystack.contains(query)) {
            matchedMessages.add((chatId: entry.key, message: message));
          }
        }
      }
      matchedMessages.sort((a, b) => b.message.timestamp.compareTo(a.message.timestamp));
      if (matchedMessages.length > 200) {
        matchedMessages.removeRange(200, matchedMessages.length);
      }
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0.5,
        titleSpacing: 0,
        title: Container(
          height: 36,
          margin: const EdgeInsets.only(right: 12),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).brightness == Brightness.light ? const Color(0xFFF2F2F2) : Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(8),
          ),
          child: TextField(
            controller: _controller,
            autofocus: true,
            decoration: InputDecoration(
              hintText: '搜索聊天、文件、文字',
              hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 14),
              border: InputBorder.none,
              isDense: true,
              icon: Icon(Icons.search, color: Colors.grey.shade500, size: 20),
            ),
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
      ),
      body: query.isEmpty
          ? Center(
              child: Text('搜索本地聊天记录中的文件与文字', style: TextStyle(color: Colors.grey.shade500)),
            )
          : ListView(
              children: [
                if (matchedChats.isNotEmpty) ...[
                  _sectionHeader('聊天'),
                  for (final chat in matchedChats) _buildChatRow(context, chat),
                ],
                if (matchedMessages.isNotEmpty) ...[
                  _sectionHeader('消息'),
                  for (final item in matchedMessages) _buildMessageRow(context, item),
                ],
                if (matchedChats.isEmpty && matchedMessages.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Center(child: Text('未找到相关内容', style: TextStyle(color: Colors.grey.shade500))),
                  ),
              ],
            ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Text(title, style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
    );
  }

  Widget _buildChatRow(BuildContext context, ({String chatId, String title, ChatMessage? last}) chat) {
    final device = context.ref.watch(nearbyDevicesProvider).allDevices[chat.chatId];
    return ListTile(
      leading: Icon(device?.deviceType.icon ?? Icons.devices_other, color: Colors.teal),
      title: Text(chat.title),
      subtitle: Text(
        chat.last != null ? _preview(chat.last!) : '无消息',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: Colors.grey.shade500, fontSize: 12),
      ),
      onTap: () => context.push(() => ChatPage(chatId: chat.chatId, device: device)),
    );
  }

  Widget _buildMessageRow(BuildContext context, ({String chatId, ChatMessage message}) item) {
    final device = context.ref.watch(nearbyDevicesProvider).allDevices[item.chatId];
    final title = device?.alias ?? '未知设备';
    return ListTile(
      dense: true,
      leading: Icon(item.message.kind == ChatMessageKind.text ? Icons.subject : (item.message.kind == ChatMessageKind.image ? Icons.image : Icons.insert_drive_file), color: Colors.teal, size: 22),
      title: Text(
        _preview(item.message),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14),
      ),
      subtitle: Text(title, style: TextStyle(color: Colors.grey.shade500, fontSize: 12)),
      onTap: () => context.push(() => ChatPage(chatId: item.chatId, device: device)),
    );
  }

  String _preview(ChatMessage message) {
    return switch (message.kind) {
      ChatMessageKind.text => message.text ?? '',
      ChatMessageKind.image => '[图片]',
      ChatMessageKind.file => '[文件] ${message.fileName ?? ''}',
    };
  }
}
