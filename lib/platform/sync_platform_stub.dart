import 'sync_platform.dart';

SyncPlatform getSyncPlatform() => StubSyncPlatform();

class StubSyncPlatform implements SyncPlatform {
  @override
  void initWebSync(void Function(Map<String, dynamic> data) onMessage) {
    // BroadcastChannel is web-only; no-op on native platforms
  }

  @override
  void broadcast(Map<String, dynamic> data) {
    // BroadcastChannel is web-only; no-op on native platforms
  }
}
