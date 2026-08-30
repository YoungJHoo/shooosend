import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:localsend_app/model/cross_file.dart';
import 'package:localsend_app/model/persistence/chat_message.dart';
import 'package:localsend_app/model/state/server/web_share_state.dart';
import 'package:localsend_app/pages/chat/chat_constants.dart';
import 'package:localsend_app/pages/chat/web_share_util.dart';
import 'package:localsend_app/provider/chat_history_provider.dart';
import 'package:localsend_app/provider/local_ip_provider.dart';
import 'package:localsend_app/provider/network/server/server_provider.dart';
import 'package:localsend_app/provider/settings_provider.dart';
import 'package:localsend_app/provider/web_version_provider.dart';
import 'package:localsend_app/util/native/channel/android_channel.dart' as android_channel;
import 'package:localsend_app/util/native/cross_file_converters.dart';
import 'package:localsend_app/util/native/platform_check.dart';
import 'package:localsend_app/util/ui/asset_picker_translated_text_delegate.dart';
import 'package:localsend_app/widget/chat/chat_bubble.dart';
import 'package:localsend_app/widget/dialogs/qr_dialog.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:wechat_assets_picker/wechat_assets_picker.dart';

/// The "网页版" page.
///
/// Turns the phone into a temporary HTTP server so browser devices on the same
/// network can connect. Files can be shared to the connected browsers, and
/// browsers can upload files back to the phone. The web chat records both
/// directions as messages.
class WebVersionPage extends StatefulWidget {
  const WebVersionPage({super.key});

  @override
  State<WebVersionPage> createState() => _WebVersionPageState();
}

class _WebVersionPageState extends State<WebVersionPage> with Refena {
  @override
  Widget build(BuildContext context) {
    final serverState = context.watch(serverProvider);
    final webDevices = context.watch(webVersionProvider);
    final messages = context.watch(chatHistoryProvider)[webChatId] ?? const <ChatMessage>[];
    final localIps = context.watch(localIpProvider);
    final ip = localIps.localIps.firstOrNull ?? '-';
    final webActive = serverState?.web != null;
    final url = webActive ? 'http://$ip:${serverState?.port}' : null;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0.5,
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: const Color(0xFF07C160).withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6)),
              child: const Icon(Icons.language, color: Color(0xFF07C160), size: 22),
            ),
            const SizedBox(width: 10),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('网页版', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                Text('手机临时服务器', style: TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          _buildServerCard(context, webActive: webActive, url: url),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Text('网页聊天', style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                if (webDevices.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Text('${webDevices.length} 个设备已连接', style: TextStyle(fontSize: 12, color: const Color(0xFF07C160))),
                  ),
              ],
            ),
          ),
          Expanded(
            child: messages.isEmpty
                ? Center(
                    child: Text('浏览器连接后，可在此查看与发送内容', style: TextStyle(color: Colors.grey.shade500)),
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    itemCount: messages.length,
                    itemBuilder: (context, index) {
                      final message = messages[messages.length - 1 - index];
                      return ChatBubble(
                        message: message,
                        onTap: () {},
                        onLongPress: () {},
                      );
                    },
                  ),
          ),
          _buildInputBar(context),
        ],
      ),
    );
  }

  Widget _buildServerCard(BuildContext context, {required bool webActive, String? url}) {
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF07C160).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF07C160).withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.wifi_tethering, color: Color(0xFF07C160), size: 20),
              const SizedBox(width: 8),
              Text(webActive ? '网页版运行中' : '网页版未开启', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              const Spacer(),
              if (webActive)
                TextButton(
                  onPressed: _stopWebServer,
                  child: const Text('关闭'),
                )
              else
                TextButton(
                  onPressed: _startWebServer,
                  child: const Text('开启'),
                ),
            ],
          ),
          if (webActive && url != null) ...[
            const SizedBox(height: 8),
            Text('在同一网络的浏览器打开：', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(url, style: const TextStyle(fontSize: 14, color: Color(0xFF07C160), fontWeight: FontWeight.w500)),
                ),
                IconButton(
                  icon: const Icon(Icons.qr_code, size: 20),
                  tooltip: '二维码',
                  onPressed: () => showDialog(context: context, builder: (_) => QrDialog(data: url)),
                ),
                IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  tooltip: '复制链接',
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: url));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('链接已复制')));
                    }
                  },
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 6),
            Text('开启后，电脑/平板/其他手机的浏览器可连接此设备', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          ],
        ],
      ),
    );
  }

  Future<void> _startWebServer() async {
    final settings = context.ref.read(settingsProvider);
    try {
      await context.ref.notifier(serverProvider).restartServer(
            alias: settings.alias,
            port: settings.port,
            https: false,
            web: WebShareUpload(pin: null),
          );
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('开启网页版失败：$e')));
      }
    }
  }

  Future<void> _stopWebServer() async {
    try {
      await context.ref.notifier(serverProvider).restartServerFromSettings();
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('关闭网页版失败：$e')));
      }
    }
  }

  Widget _buildInputBar(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(left: 8, right: 8, top: 6, bottom: MediaQuery.of(context).viewInsets.bottom + 6),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.light ? Colors.white : Colors.grey.shade900,
        border: Border(top: BorderSide(color: Colors.black.withValues(alpha: 0.06))),
      ),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.folder_open, size: 24),
            tooltip: '发送文件到网页版',
            onPressed: _pickAndOffer,
          ),
          IconButton(
            icon: const Icon(Icons.image, size: 24),
            tooltip: '发送图片到网页版',
            onPressed: _pickImagesAndOffer,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '通过“分享至”可将任意聊天内容转发到网页版',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickAndOffer() async {
    final files = await _pickCrossFiles();
    if (files.isNotEmpty) {
      await offerFilesToWeb(context, files);
    }
  }

  Future<void> _pickImagesAndOffer() async {
    final files = await _pickImageCrossFiles();
    if (files.isNotEmpty) {
      await offerFilesToWeb(context, files);
    }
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
}
