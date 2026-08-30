import 'package:flutter/material.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/persistence/chat_message.dart';
import 'package:localsend_app/pages/chat/chat_constants.dart';
import 'package:localsend_app/pages/chat/web_share_util.dart';
import 'package:localsend_app/provider/chat_history_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/web_version_provider.dart';
import 'package:localsend_app/util/device_type_ext.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:uuid/uuid.dart';

const _uuid = Uuid();

/// A target that content can be forwarded/shared to.
class ForwardTarget {
  final String chatId;
  final String title;
  final IconData icon;
  final bool isWeb;
  final bool enabled;
  final Device? device;

  const ForwardTarget({
    required this.chatId,
    required this.title,
    required this.icon,
    required this.isWeb,
    required this.enabled,
    required this.device,
  });
}

/// Builds the list of forward targets: the pinned web version at the top,
/// then chats with history, then nearby devices.
List<ForwardTarget> buildForwardTargets({
  required Map<String, List<ChatMessage>> chatHistory,
  required Map<String, Device> nearbyDevices,
  required bool webConnected,
  required String sourceChatId,
}) {
  final targets = <ForwardTarget>[];
  final handled = <String>{};

  // 1. Pinned web version at the top.
  targets.add(ForwardTarget(
    chatId: webChatId,
    title: webConnected ? '网页版' : '网页版（无设备连接）',
    icon: Icons.language,
    isWeb: true,
    enabled: webConnected,
    device: null,
  ));
  handled.add(webChatId);

  // 2. Chats with history (excluding the source chat).
  final historyChats = chatHistory.entries.toList()
    ..sort((a, b) {
      final aTime = a.value.isEmpty ? 0 : a.value.last.timestamp;
      final bTime = b.value.isEmpty ? 0 : b.value.last.timestamp;
      return bTime.compareTo(aTime);
    });
  for (final entry in historyChats) {
    if (entry.key == sourceChatId || handled.contains(entry.key)) {
      continue;
    }
    handled.add(entry.key);
    final device = nearbyDevices[entry.key];
    final title = device?.alias ?? (entry.key.length > 8 ? '设备 ${entry.key.substring(0, 8)}' : '设备 $entry.key');
    targets.add(ForwardTarget(
      chatId: entry.key,
      title: title,
      icon: device?.deviceType.icon ?? Icons.devices_other,
      isWeb: false,
      enabled: device != null,
      device: device,
    ));
  }

  // 3. Nearby devices without history.
  for (final device in nearbyDevices.values) {
    if (device.fingerprint == sourceChatId || handled.contains(device.fingerprint)) {
      continue;
    }
    handled.add(device.fingerprint);
    targets.add(ForwardTarget(
      chatId: device.fingerprint,
      title: device.alias,
      icon: device.deviceType.icon,
      isWeb: false,
      enabled: true,
      device: device,
    ));
  }

  return targets;
}

/// A reusable list of forward targets used by both the message forward sheet
/// and the share-to flow.
class ForwardTargetList extends StatefulWidget {
  final List<CrossFile> files;
  final String sourceChatId;

  /// Called when the content was successfully shared to a device target.
  final VoidCallback? onShared;

  const ForwardTargetList({
    required this.files,
    required this.sourceChatId,
    this.onShared,
    super.key,
  });

  @override
  State<ForwardTargetList> createState() => _ForwardTargetListState();
}

class _ForwardTargetListState extends State<ForwardTargetList> {
  bool _forwarding = false;

  @override
  Widget build(BuildContext context) {
    Translations.of(context);
    final chatHistory = context.watch(chatHistoryProvider);
    final nearby = context.watch(nearbyDevicesProvider);
    final webDevices = context.watch(webVersionProvider);
    final serverState = context.watch(serverProvider);
    final webActive = serverState?.web != null;
    final webConnected = webDevices.isNotEmpty && webActive;

    final targets = buildForwardTargets(
      chatHistory: chatHistory,
      nearbyDevices: nearby.allDevices,
      webConnected: webConnected,
      sourceChatId: widget.sourceChatId,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('分享至', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        ),
        const Divider(height: 1),
        Flexible(
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: targets.length,
            itemBuilder: (context, index) => _buildTargetTile(context, targets[index]),
          ),
        ),
        if (_forwarding)
          const Padding(
            padding: EdgeInsets.all(12),
            child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
          ),
      ],
    );
  }

  Widget _buildTargetTile(BuildContext context, ForwardTarget target) {
    final color = target.enabled ? (target.isWeb ? const Color(0xFF07C160) : Colors.teal) : Colors.grey.shade400;
    return ListTile(
      enabled: target.enabled,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
        child: Icon(target.icon, color: color, size: 22),
      ),
      title: Text(
        target.title,
        style: TextStyle(color: target.enabled ? null : Colors.grey.shade400, fontSize: 15),
      ),
      onTap: () async {
        if (!target.enabled) {
          if (target.isWeb) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('网页版无设备连接')));
          }
          return;
        }
        await _forwardTo(target);
      },
    );
  }

  Future<void> _forwardTo(ForwardTarget target) async {
    if (_forwarding) {
      return;
    }
    setState(() => _forwarding = true);
    try {
      if (target.isWeb) {
        Navigator.of(context).pop();
        await offerFilesToWeb(context, widget.files);
        return;
      }

      final device = target.device;
      if (device == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('目标设备离线，无法分享')));
        return;
      }

      // Start the session and record the forwarded messages in the target chat
      // right when the session is created.
      await context.ref.notifier(sendProvider).startSession(
            target: device,
            files: widget.files,
            background: true,
            onSessionCreated: (sessionId) {
              final messages = widget.files.map((file) {
                return ChatMessage(
                  id: _uuid.v4(),
                  chatId: target.chatId,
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
                  status: 'sending',
                  sessionId: sessionId,
                );
              }).toList();
              // ignore: discarded_futures
              context.ref.redux(chatHistoryProvider).dispatchAsync(AddChatMessagesAction(messages));
            },
          );
      if (mounted) {
        Navigator.of(context).pop();
        widget.onShared?.call();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已分享')));
      }
    } finally {
      if (mounted) {
        setState(() => _forwarding = false);
      }
    }
  }
}

/// The "分享至" bottom sheet for a single chat message (forward).
class ForwardBottomSheet extends StatefulWidget {
  final ChatMessage message;
  final String sourceChatId;

  const ForwardBottomSheet({required this.message, required this.sourceChatId, super.key});

  @override
  State<ForwardBottomSheet> createState() => _ForwardBottomSheetState();
}

class _ForwardBottomSheetState extends State<ForwardBottomSheet> {
  CrossFile? _crossFile;

  @override
  void initState() {
    super.initState();
    chatMessageToCrossFile(widget.message).then((file) {
      if (mounted) {
        setState(() => _crossFile = file);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.light ? Colors.white : Colors.grey.shade900,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: _crossFile == null
          ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
          : ForwardTargetList(
              files: [_crossFile!],
              sourceChatId: widget.sourceChatId,
            ),
    );
  }
}
