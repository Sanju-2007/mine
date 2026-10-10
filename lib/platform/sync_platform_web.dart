import 'dart:convert';
import 'dart:html' as html;
import 'sync_platform.dart';

SyncPlatform getSyncPlatform() => WebSyncPlatform();

class WebSyncPlatform implements SyncPlatform {
  html.BroadcastChannel? _syncChannel;

  @override
  void initWebSync(void Function(Map<String, dynamic> data) onMessage) {
    try {
      _syncChannel = html.BroadcastChannel('aura_sync_bus');
      _syncChannel?.onMessage.listen((event) {
        if (event.data != null) {
          final data = jsonDecode(event.data.toString());
          onMessage(data);
        }
      });
    } catch (_) {}
  }

  @override
  void broadcast(Map<String, dynamic> data) {
    try {
      _syncChannel?.postMessage(jsonEncode(data));
    } catch (_) {}
  }
}
