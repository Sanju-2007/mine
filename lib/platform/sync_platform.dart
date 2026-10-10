import 'sync_platform_stub.dart'
    if (dart.library.html) 'sync_platform_web.dart';

abstract class SyncPlatform {
  void initWebSync(void Function(Map<String, dynamic> data) onMessage);
  void broadcast(Map<String, dynamic> data);

  static SyncPlatform create() => getSyncPlatform();
}
