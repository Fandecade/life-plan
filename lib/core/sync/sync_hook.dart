import 'sync_outbox.dart';

/// 仓库写入钩子：只负责把变更投递到 outbox，未登录/未启用时静默跳过。
class SyncHook {
  SyncHook._();

  static SyncOutbox? _outbox;
  static bool enabled = false;

  /// 记录变更后的回调（bootstrap 里接 SyncController.scheduleSync）。
  static void Function()? onRecorded;

  static void attach(SyncOutbox outbox) {
    _outbox = outbox;
  }

  static void record(String entity, Map<String, dynamic> json) {
    if (!enabled || entity.isEmpty) return;
    final SyncOutbox? outbox = _outbox;
    if (outbox == null) return;
    outbox.record(entity, json);
    onRecorded?.call();
  }
}