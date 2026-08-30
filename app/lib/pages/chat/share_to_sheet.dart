import 'package:flutter/material.dart';
import 'package:localsend_app/pages/chat/forward_bottom_sheet.dart';
import 'package:localsend_app/provider/selection/selected_sending_files_provider.dart';
import 'package:refena_flutter/refena_flutter.dart';
import 'package:routerino/routerino.dart';

/// The "分享至" page shown when the user shares content to shooo from the
/// Android share menu (or from the app's share entry points).
///
/// It lists all available targets (web version pinned at the top, then chats
/// and nearby devices) and forwards the shared files to the selected target.
class ShareToSheet extends StatefulWidget {
  const ShareToSheet({super.key});

  @override
  State<ShareToSheet> createState() => _ShareToSheetState();
}

class _ShareToSheetState extends State<ShareToSheet> with Refena {
  @override
  Widget build(BuildContext context) {
    final files = context.watch(selectedSendingFilesProvider);

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0.5,
        title: const Text('分享至'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.pop(),
        ),
      ),
      body: files.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.share_outlined, size: 56, color: Colors.grey.shade400),
                  const SizedBox(height: 12),
                  Text('没有可分享的内容', style: TextStyle(color: Colors.grey.shade500)),
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: () => context.pop(),
                    child: const Text('返回'),
                  ),
                ],
              ),
            )
          : ForwardTargetList(
              files: files,
              sourceChatId: '',
              onShared: () {
                context.ref.redux(selectedSendingFilesProvider).dispatch(ClearSelectionAction());
              },
            ),
    );
  }
}

/// Shows the [ShareToSheet] as a pushed route (used from the share intent flow).
Future<void> showShareToSheet(BuildContext context) {
  return context.push(() => const ShareToSheet());
}
