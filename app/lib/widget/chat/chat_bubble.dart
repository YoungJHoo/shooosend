import 'dart:io';

import 'package:flutter/material.dart';
import 'package:localsend_app/model/persistence/chat_message.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:localsend_isolates/util/file_size_helper.dart';

/// A chat message bubble (WeChat style). Used by both the device chat page and
/// the web version page.
class ChatBubble extends StatelessWidget {
  final ChatMessage message;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const ChatBubble({
    required this.message,
    required this.onTap,
    required this.onLongPress,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final isSent = message.direction == ChatDirection.sent;
    final bubbleColor = isSent
        ? const Color(0xFF95EC69)
        : (Theme.of(context).brightness == Brightness.light ? Colors.white : Colors.grey.shade800);
    final align = isSent ? CrossAxisAlignment.end : CrossAxisAlignment.start;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: align,
        children: [
          GestureDetector(
            onTap: onTap,
            onLongPress: onLongPress,
            child: Container(
              constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72),
              padding: message.kind == ChatMessageKind.image ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(6),
                  topRight: const Radius.circular(6),
                  bottomLeft: Radius.circular(isSent ? 6 : 0),
                  bottomRight: Radius.circular(isSent ? 0 : 6),
                ),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 2, offset: const Offset(0, 1)),
                ],
              ),
              child: _buildContent(context),
            ),
          ),
          if (isSent && message.status == 'sending')
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 4),
              child: Text('发送中…', style: TextStyle(fontSize: 10, color: Colors.grey.shade500)),
            ),
          if (isSent && message.status == 'failed')
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 4),
              child: Text('发送失败', style: TextStyle(fontSize: 10, color: Colors.red.shade400)),
            ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    switch (message.kind) {
      case ChatMessageKind.text:
        return SelectableText(
          message.text ?? '',
          style: const TextStyle(fontSize: 15, height: 1.3),
        );
      case ChatMessageKind.image:
        if (message.path != null && message.path!.isNotEmpty) {
          return ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Image.file(
              File(message.path!),
              width: 160,
              height: 160,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _buildFileCard(context),
            ),
          );
        }
        return _buildFileCard(context);
      case ChatMessageKind.file:
        return _buildFileCard(context);
    }
  }

  Widget _buildFileCard(BuildContext context) {
    final name = message.fileName ?? '未知文件';
    final isImage = message.fileType == FileType.image.name;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: Colors.teal.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
          child: Icon(isImage ? Icons.image : Icons.insert_drive_file, color: Colors.teal, size: 22),
        ),
        const SizedBox(width: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
              const SizedBox(height: 2),
              Text(message.fileSize.asReadableFileSize, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
            ],
          ),
        ),
      ],
    );
  }
}
