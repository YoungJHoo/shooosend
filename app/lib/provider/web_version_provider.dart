import 'package:refena_flutter/refena_flutter.dart';

/// A browser device that connected to the phone's web version.
class WebDevice {
  final String id;
  final String name;
  final String ip;
  final int connectedAt; // epoch millis

  const WebDevice({
    required this.id,
    required this.name,
    required this.ip,
    required this.connectedAt,
  });
}

/// Tracks browser devices that connected to the web version ("网页版").
///
/// The web version turns the phone into a temporary HTTP server that browsers
/// on the same network can open. Whenever a browser interacts with the served
/// page (downloads offered files or uploads files), a [WebDevice] is recorded
/// here so the UI can tell whether any device is connected.
final webVersionProvider = ReduxProvider<WebVersionService, List<WebDevice>>((ref) {
  return WebVersionService();
});

class WebVersionService extends ReduxNotifier<List<WebDevice>> {
  @override
  List<WebDevice> init() => [];
}

/// Records a browser device that connected to the web version.
class AddWebDeviceAction extends ReduxAction<WebVersionService, List<WebDevice>> {
  final String id;
  final String name;
  final String ip;

  AddWebDeviceAction({
    required this.id,
    required this.name,
    required this.ip,
  });

  @override
  List<WebDevice> reduce() {
    final device = WebDevice(
      id: id,
      name: name,
      ip: ip,
      connectedAt: DateTime.now().millisecondsSinceEpoch,
    );
    final updated = [
      device,
      ...state.where((d) => d.ip != ip),
    ].take(10).toList();
    return updated;
  }
}

/// Clears all connected web devices (called when the web version is stopped).
class ClearWebDevicesAction extends ReduxAction<WebVersionService, List<WebDevice>> {
  @override
  List<WebDevice> reduce() => [];
}
