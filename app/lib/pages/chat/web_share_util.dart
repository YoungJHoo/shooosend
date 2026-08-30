import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/persistence/chat_message.dart';
import 'package:localsend_app/pages/chat/chat_constants.dart';
import 'package:localsend_app/pages/web_share_page.dart';
import 'package:localsend_app/provider/chat_history_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// Offers the given files for download on the web version ("网页版") and records
/// them as messages in the web chat.
Future<void> offerFilesToWeb(BuildContext context, List<CrossFile> files) async {
  if (files.isEmpty) {
    return;
  }
  final ref = context.ref;
  final settings = ref.read(settingsProvider);
  try {
    await ref.notifier(serverProvider).restartServerWithWebDownload(
          alias: settings.alias,
          port: settings.port,
          https: false,
          files: files,
        );
    final messages = files.map((file) {
      return ChatMessage(
        id: _uuid.v4(),
        chatId: webChatId,
        direction: ChatDirection.sent,
        kind: file.fileType == FileType.image
            ? ChatMessageKind.image
            : (file.fileType == FileType.text ? ChatMessageKind.text : ChatMessageKind.file),
        text: file.fileType == FileType.text ? (file.bytes != null ? String.fromCharCodes(file.bytes!) : '') : null,
        fileName: file.name,
        fileType: file.fileType.name,
        fileSize: file.size,
        path: file.path,
        timestamp: DateTime.now().millisecondsSinceEpoch,
        status: 'sent',
        sessionId: null,
      );
    }).toList();
    await ref.redux(chatHistoryProvider).dispatchAsync(AddChatMessagesAction(messages));
    if (context.mounted) {
      await context.push(() => const WebSharePage());
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('分享到网页版失败：$e')));
    }
  }
}

/// Converts a chat message back into a [CrossFile] so it can be forwarded.
Future<CrossFile> chatMessageToCrossFile(ChatMessage message) async {
  switch (message.kind) {
    case ChatMessageKind.text:
      final bytes = message.text == null ? const <int>[] : utf8.encode(message.text!);
      return CrossFile(
        name: '${_uuid.v4()}.txt',
        fileType: FileType.text,
        size: bytes.length,
        thumbnail: null,
        asset: null,
        path: null,
        bytes: bytes,
        lastModified: null,
        lastAccessed: null,
      );
    case ChatMessageKind.image:
    case ChatMessageKind.file:
      return CrossFile(
        name: message.fileName ?? 'file',
        fileType: FileType.values.firstWhere((e) => e.name == message.fileType, orElse: () => FileType.other),
        size: message.fileSize,
        thumbnail: null,
        asset: null,
        path: message.path,
        bytes: null,
        lastModified: null,
        lastAccessed: null,
      );
  }
}
