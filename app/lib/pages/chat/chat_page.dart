import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart' hide openFile;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:localsend_app/gen/strings.g.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/persistence/chat_message.dart';
import 'package:localsend_app/model/persistence/favorite_device.dart';
import 'package:localsend_app/pages/chat/chat_constants.dart';
import 'package:localsend_app/pages/chat/date_search_page.dart';
import 'package:localsend_app/pages/chat/forward_bottom_sheet.dart';
import 'package:localsend_app/pages/device_details_page.dart';
import 'package:localsend_app/pages/web_share_page.dart';
import 'package:localsend_app/provider/chat_history_provider.dart';
import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_app/provider/network/send_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/provider/web_version_provider.dart';
import 'package:localsend_app/util/device_type_ext.dart';
import 'package:localsend_app/util/native/channel/android_channel.dart' as android_channel;
import 'package:localsend_app/util/native/cross_file_converters.dart';
import 'package:localsend_app/util/native/open_file.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/ui/asset_picker_translated_text_delegate.dart';
import 'package:localsend_app/widget/dialogs/zoom_dialog.dart';
import 'package:localsend_app/widget/file_thumbnail.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:localsend_isolates/model/file_type.dart';
import 'package:localsend_isolates/util/file_size_helper.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';
import 'package:uuid/uuid.dart';
import 'package:wechat_assets_picker/wechat_assets_picker.dart';

const _uuid = Uuid();

/// The WeChat-style chat interface for a single device.
class ChatPage extends StatefulWidget {
  final String chatId;

  /// The currently discovered device, if reachable.
  final Device? device;

  const ChatPage({required this.chatId, required this.device, super.key});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with Refena {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  String get _chatId => widget.chatId;

  Device? get _device => widget.device;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<Device?> _resolveDevice() async {
    final discovered = context.ref.watch(nearbyDevicesProvider).allDevices[_chatId];
    if (discovered != null) {
      return discovered;
    }
    // Try to reconstruct from favorites (offline but known device).
    final favorites = context.ref.read(favoritesProvider);
    final favorite = favorites.firstWhereOrNull((f) => f.fingerprint == _chatId);
    if (favorite != null) {
      return Device(
        signalingId: null,
        ip: favorite.ip,
        version: '',
        port: favorite.port,
        https: true,
        fingerprint: favorite.fingerprint,
        alias: favorite.alias,
        deviceModel: null,
        deviceType: DeviceType.mobile,
        download: false,
        channels: const [],
      );
    }
    return null;
  }

  Future<void> _sendText(String text) async {
    final content = text.trim();
    if (content.isEmpty) {
      return;
    }
    _inputController.clear();
    final device = await _resolveDevice();
    if (device == null) {
      _showSendFailed('设备当前离线，无法发送');
      return;
    }

    final bytes = utf8.encode(content);
    final crossFile = CrossFile(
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
    await _sendCrossFiles([crossFile]);
  }

  Future<void> _sendCrossFiles(List<CrossFile> files) async {
    final device = await _resolveDevice();
    if (device == null) {
      _showSendFailed('设备当前离线，无法发送');
      return;
    }

    await context.ref.notifier(sendProvider).startSession(
          target: device,
          files: files,
          background: true,
          onSessionCreated: (sessionId) {
            final messages = files.map((file) {
              return ChatMessage(
                id: _uuid.v4(),
                chatId: _chatId,
                direction: ChatDirection.sent,
                kind: file.fileType == FileType.image ? ChatMessageKind.image : (file.fileType == FileType.text ? ChatMessageKind.text : ChatMessageKind.file),
                text: file.fileType == FileType.text ? (file.bytes != null ? utf8.decode(file.bytes!) : '') : null,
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
  }

  void _showSendFailed(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickFiles() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final result = await android_channel.pickFilesAndroid();
        if (result == null || result.isEmpty) {
          return;
        }
        final files = <CrossFile>[];
        for (final info in result) {
          files.add(await CrossFileConverters.convertFileInfo(info));
        }
        if (files.isNotEmpty) {
          await _sendCrossFiles(files);
        }
      } else {
        final result = await openFiles();
        if (result.isEmpty) {
          return;
        }
        final files = <CrossFile>[];
        for (final file in result) {
          files.add(await CrossFileConverters.convertXFile(file));
        }
        if (files.isNotEmpty) {
          await _sendCrossFiles(files);
        }
      }
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') {
        return;
      }
      rethrow;
    }
  }

  Future<void> _pickImages() async {
    if (checkPlatform([TargetPlatform.android])) {
      await PhotoManager.requestPermissionExtend(
        requestOption: const PermissionRequestOption(
          androidPermission: AndroidPermission(type: RequestType.common, mediaLocation: true),
        ),
      );
    }
    if (!mounted) {
      return;
    }
    final List<AssetEntity>? result = await AssetPicker.pickAssets(
      context,
      pickerConfig: const AssetPickerConfig(maxAssets: 9, textDelegate: TranslatedAssetPickerTextDelegate()),
    );
    if (result == null || result.isEmpty) {
      return;
    }
    final files = <CrossFile>[];
    for (final asset in result) {
      files.add(await CrossFileConverters.convertAssetEntity(asset));
    }
    if (files.isNotEmpty) {
      await _sendCrossFiles(files);
    }
  }

  Future<void> _forwardMessage(ChatMessage message) async {
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ForwardBottomSheet(message: message, sourceChatId: _chatId),
    );
  }

  Future<void> _openMessage(ChatMessage message) async {
    if (message.path == null || message.path!.isEmpty) {
      if (message.kind == ChatMessageKind.text && message.text != null) {
        await showDialog(context: context, builder: (_) => ZoomDialog(label: message.text!));
      }
      return;
    }
    final fileType = FileType.values.firstWhere((e) => e.name == message.fileType, orElse: () => FileType.other);
    await openFile(context, fileType, message.path!);
  }

  @override
  Widget build(BuildContext context) {
    Translations.of(context);
    final messages = context.watch(chatHistoryProvider)[_chatId] ?? const <ChatMessage>[];
    final favorites = context.watch(favoritesProvider);
    final favorite = favorites.firstWhereOrNull((f) => f.fingerprint == _chatId);
    final device = _device ?? context.watch(nearbyDevicesProvider).allDevices[_chatId];
    final title = favorite?.alias ?? device?.alias ?? '未知设备';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0.5,
        titleSpacing: 0,
        title: Row(
          children: [
            _Avatar(device: device, isWeb: _chatId == webChatId),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  Text(
                    device != null ? '在线' : '离线',
                    style: TextStyle(fontSize: 12, color: device != null ? Colors.green.shade600 : Colors.grey),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (_chatId != webChatId)
            IconButton(
              icon: const Icon(Icons.more_vert),
              onPressed: () => _showMoreMenu(context, messages),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: messages.isEmpty
                ? _buildEmpty(context)
                : ListView.builder(
                    controller: _scrollController,
                    reverse: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    itemCount: _displayItems(messages).length,
                    itemBuilder: (context, index) {
                      final item = _displayItems(messages)[index];
                      if (item is _DateDivider) {
                        return _buildDateDivider(item.text);
                      }
                      final message = item as ChatMessage;
                      return _MessageBubble(
                        message: message,
                        isWeb: _chatId == webChatId,
                        onLongPress: () => _showMessageActions(message),
                        onTap: () => _openMessage(message),
                      );
                    },
                  ),
          ),
          _buildInputBar(context),
        ],
      ),
    );
  }

  List<Object> _displayItems(List<ChatMessage> messages) {
    final items = <Object>[];
    String? lastDate;
    // messages are in chronological order; we render reversed.
    for (final message in messages.reversed) {
      final date = _dateKey(DateTime.fromMillisecondsSinceEpoch(message.timestamp));
      if (date != lastDate) {
        items.add(_DateDivider(_formatDateLabel(message.timestamp)));
        lastDate = date;
      }
      items.add(message);
    }
    return items;
  }

  String _dateKey(DateTime date) => '${date.year}-${date.month}-${date.day}';

  String _formatDateLabel(int timestamp) {
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) {
      return '今天';
    } else if (diff == 1) {
      return '昨天';
    } else {
      return '${date.year}年${date.month}月${date.day}日';
    }
  }

  Widget _buildDateDivider(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.06), borderRadius: BorderRadius.circular(4)),
          child: Text(text, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
        ),
      ),
    );
  }

  Widget _buildEmpty(BuildContext context) {
    return Center(
      child: Text(
        _chatId == webChatId ? '网页版暂无消息' : '开始和对方聊天吧',
        style: TextStyle(color: Colors.grey.shade500),
      ),
    );
  }

  Widget _buildInputBar(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(left: 8, right: 8, top: 6, bottom: MediaQuery.of(context).viewInsets.bottom + 6),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.light ? Colors.white : Colors.grey.shade900,
        border: Border(top: BorderSide(color: Colors.black.withValues(alpha: 0.06))),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (_chatId != webChatId) ...[
            _InputIconButton(icon: Icons.folder_open, tooltip: '发送文件', onPressed: _pickFiles),
            const SizedBox(width: 2),
            _InputIconButton(icon: Icons.image, tooltip: '发送图片', onPressed: _pickImages),
          ] else ...[
            _InputIconButton(
              icon: Icons.folder_open,
              tooltip: '发送文件到网页版',
              onPressed: _sendToWebViaPicker,
            ),
            const SizedBox(width: 2),
            _InputIconButton(
              icon: Icons.image,
              tooltip: '发送图片到网页版',
              onPressed: _sendImagesToWebViaPicker,
            ),
          ],
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              constraints: const BoxConstraints(minHeight: 36, maxHeight: 100),
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.light ? const Color(0xFFF2F2F2) : Colors.white.withOpacity(0.08),
                borderRadius: BorderRadius.circular(6),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: TextField(
                controller: _inputController,
                minLines: 1,
                maxLines: 4,
                style: const TextStyle(fontSize: 15),
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '输入消息',
                ),
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _sendText(_inputController.text),
              ),
            ),
          ),
          const SizedBox(width: 6),
          _SendButton(
            onPressed: () => _sendText(_inputController.text),
            isWeb: _chatId == webChatId,
          ),
        ],
      ),
    );
  }

  Future<void> _sendToWebViaPicker() async {
    await _sendToWeb(_pickCrossFiles());
  }

  Future<void> _sendImagesToWebViaPicker() async {
    await _sendToWeb(_pickImageCrossFiles());
  }

  Future<List<CrossFile>> _pickCrossFiles() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.android) {
        final result = await android_channel.pickFilesAndroid();
        if (result == null) {
          return const [];
        }
        final files = <CrossFile>[];
        for (final info in result) {
          files.add(await CrossFileConverters.convertFileInfo(info));
        }
        return files;
      } else {
        final result = await openFiles();
        final files = <CrossFile>[];
        for (final file in result) {
          files.add(await CrossFileConverters.convertXFile(file));
        }
        return files;
      }
    } on PlatformException catch (e) {
      if (e.code == 'CANCELED') {
        return const [];
      }
      rethrow;
    }
  }

  Future<List<CrossFile>> _pickImageCrossFiles() async {
    if (checkPlatform([TargetPlatform.android])) {
      await PhotoManager.requestPermissionExtend(
        requestOption: const PermissionRequestOption(
          androidPermission: AndroidPermission(type: RequestType.common, mediaLocation: true),
        ),
      );
    }
    if (!mounted) {
      return const [];
    }
    final List<AssetEntity>? result = await AssetPicker.pickAssets(
      context,
      pickerConfig: const AssetPickerConfig(maxAssets: 9, textDelegate: TranslatedAssetPickerTextDelegate()),
    );
    if (result == null) {
      return const [];
    }
    final files = <CrossFile>[];
    for (final asset in result) {
      files.add(await CrossFileConverters.convertAssetEntity(asset));
    }
    return files;
  }

  /// Sends files to the web version (serves them for download to browsers).
  Future<void> _sendToWeb(Future<List<CrossFile>> pickerFuture) async {
    final files = await pickerFuture;
    if (files.isEmpty) {
      return;
    }
    await _offerToWeb(files);
  }

  /// Offers the given files for download on the web version and records them as
  /// messages in the web chat.
  Future<void> _offerToWeb(List<CrossFile> files) async {
    final settings = context.ref.read(settingsProvider);
    try {
      await context.ref.notifier(serverProvider).restartServerWithWebDownload(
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
          kind: file.fileType == FileType.image ? ChatMessageKind.image : (file.fileType == FileType.text ? ChatMessageKind.text : ChatMessageKind.file),
          text: file.fileType == FileType.text ? (file.bytes != null ? utf8.decode(file.bytes!) : '') : null,
          fileName: file.name,
          fileType: file.fileType.name,
          fileSize: file.size,
          path: file.path,
          timestamp: DateTime.now().millisecondsSinceEpoch,
          status: 'sent',
          sessionId: null,
        );
      }).toList();
      await context.ref.redux(chatHistoryProvider).dispatchAsync(AddChatMessagesAction(messages));
      if (!mounted) {
        return;
      }
      // Let the user share the link / see connected browsers.
      await context.push(() => const WebSharePage());
    } catch (e) {
      _showSendFailed('分享到网页版失败：$e');
    }
  }

  void _showMessageActions(ChatMessage message) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return SafeArea(
          child: Container(
            decoration: BoxDecoration(
              color: Theme.of(sheetContext).brightness == Brightness.light ? Colors.white : Colors.grey.shade900,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 6),
                Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
                ListTile(
                  leading: const Icon(Icons.forward),
                  title: const Text('转发（分享至）'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _forwardMessage(message);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.content_copy),
                  title: const Text('复制文本'),
                  enabled: message.kind == ChatMessageKind.text && message.text != null,
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    if (message.text != null) {
                      await Clipboard.setData(ClipboardData(text: message.text!));
                      _showSendFailed('已复制');
                    }
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: Colors.red),
                  title: const Text('删除', style: TextStyle(color: Colors.red)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    // ignore: discarded_futures
                    context.ref.redux(chatHistoryProvider).dispatchAsync(RemoveChatMessageAction(chatId: _chatId, messageId: message.id));
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showMoreMenu(BuildContext context, List<ChatMessage> messages) {
    final favorites = context.ref.read(favoritesProvider);
    final favorite = favorites.firstWhereOrNull((f) => f.fingerprint == _chatId);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return SafeArea(
          child: Container(
            decoration: BoxDecoration(
              color: Theme.of(sheetContext).brightness == Brightness.light ? Colors.white : Colors.grey.shade900,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 6),
                Container(width: 36, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
                ListTile(
                  leading: const Icon(Icons.calendar_month),
                  title: const Text('按日期查找聊天记录'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    context.push(() => DateSearchPage(chatId: _chatId, messages: messages));
                  },
                ),
                ListTile(
                  leading: Icon(favorite != null ? Icons.verified_user : Icons.verified_user_outlined),
                  title: Text(favorite != null ? '取消信任设备' : '信任该设备'),
                  onTap: () async {
                    Navigator.of(sheetContext).pop();
                    await _toggleTrust(favorite);
                  },
                ),
                if (_device != null)
                  ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: const Text('设备信息'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
                      context.push(() => DeviceDetailsPage(device: _device!));
                    },
                  ),
                ListTile(
                  leading: const Icon(Icons.delete_sweep_outlined, color: Colors.red),
                  title: const Text('清空聊天记录', style: TextStyle(color: Colors.red)),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    // ignore: discarded_futures
                    context.ref.redux(chatHistoryProvider).dispatchAsync(ClearChatAction(_chatId));
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _toggleTrust(FavoriteDevice? favorite) async {
    if (favorite != null) {
      await context.ref.redux(favoritesProvider).dispatchAsync(RemoveFavoriteAction(deviceFingerprint: favorite.fingerprint));
      _showSendFailed('已取消信任');
      return;
    }
    final device = await _resolveDevice();
    if (device == null) {
      _showSendFailed('设备离线，无法信任');
      return;
    }
    await context.ref.redux(favoritesProvider).dispatchAsync(
          AddFavoriteAction(
            FavoriteDevice.fromValues(
              fingerprint: device.fingerprint,
              ip: device.ip ?? '',
              port: device.port,
              alias: device.alias,
            ),
          ),
        );
    _showSendFailed('已信任该设备');
  }
}

class _DateDivider {
  final String text;
  const _DateDivider(this.text);
}

class _Avatar extends StatelessWidget {
  final Device? device;
  final bool isWeb;

  const _Avatar({required this.device, required this.isWeb});

  @override
  Widget build(BuildContext context) {
    final color = isWeb ? const Color(0xFF07C160) : Colors.teal;
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
      child: Icon(device?.deviceType.icon ?? Icons.smartphone, color: color, size: 22),
    );
  }
}

class _InputIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _InputIconButton({required this.icon, required this.tooltip, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      icon: Icon(icon, size: 24, color: Colors.grey.shade600),
      padding: const EdgeInsets.all(6),
      constraints: const BoxConstraints(),
    );
  }
}

class _SendButton extends StatelessWidget {
  final VoidCallback onPressed;
  final bool isWeb;

  const _SendButton({required this.onPressed, required this.isWeb});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: const Color(0xFF07C160), borderRadius: BorderRadius.circular(6)),
        child: Center(
          child: Text(isWeb ? '分享' : '发送', style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final ChatMessage message;
  final bool isWeb;
  final VoidCallback onLongPress;
  final VoidCallback onTap;

  const _MessageBubble({
    required this.message,
    required this.isWeb,
    required this.onLongPress,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isSent = message.direction == ChatDirection.sent;
    final bubbleColor = isSent ? const Color(0xFF95EC69) : (Theme.of(context).brightness == Brightness.light ? Colors.white : Colors.grey.shade800);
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
        if (message.path != null) {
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
              Text(
                message.fileSize.asReadableFileSize,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
              ),
            ],
          ),
        ),
      ],
    );
  }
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
