import 'local_db.dart';

/// 数据结构版本闸门。
///
/// 能力模型从「愿景 → 单层能力 → 任务树」升级为「愿景 → 能力树 → 行动」，
/// 旧数据语义与新结构不兼容，因此升级时清空业务数据并按新种子重建。
/// 设置项（外观、同步账号、游标）保留，只重置种子标记。
class SchemaUpgrade {
  const SchemaUpgrade._();

  static const int currentVersion = 2;

  static const String versionKey = 'app.schemaVersion';
  static const String seedFlagKey = 'app.seeded';

  /// 当前本地版本低于 [currentVersion] 时清库并返回 true。
  ///
  /// 调用方应在创建仓库之前执行，避免仓储缓存旧数据。
  static Future<bool> ensureCurrent(LocalDatabase db) async {
    final int stored =
        (db.settings.get(versionKey) as num?)?.toInt() ?? 1;
    if (stored >= currentVersion) return false;

    await db.wipeData();
    await db.settings.put(versionKey, currentVersion);
    await db.settings.put(seedFlagKey, false);
    return true;
  }
}