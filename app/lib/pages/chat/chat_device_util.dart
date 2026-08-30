import 'package:localsend_app/provider/favorites_provider.dart';
import 'package:localsend_app/provider/network/nearby_devices_provider.dart';
import 'package:localsend_isolates/model/device.dart';
import 'package:refena_flutter/refena_flutter.dart';

/// Resolves a [Device] for a chat identified by its fingerprint.
///
/// Prefers the currently discovered device; falls back to a stored favorite
/// (which keeps the last known ip/port) so messages can still be attempted
/// when the device is offline.
Device? resolveDeviceForChat(Ref ref, String chatId) {
  final discovered = ref.read(nearbyDevicesProvider).allDevices[chatId];
  if (discovered != null) {
    return discovered;
  }
  final favorites = ref.read(favoritesProvider);
  for (final favorite in favorites) {
    if (favorite.fingerprint == chatId) {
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
  }
  return null;
}
