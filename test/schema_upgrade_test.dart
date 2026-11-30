import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/core/database/local_db.dart';
import 'package:life_planner/core/database/schema_upgrade.dart';

void main() {
  test('v1 数据升级到 v2 时清空业务数据并重置种子标记', () async {
    final Directory tempDir =
        await Directory.systemTemp.createTemp('life_planner_schema');
    final LocalDatabase db = LocalDatabase();
    await db.open(storagePath: tempDir.path);

    await db.settings.put(SchemaUpgrade.seedFlagKey, true);
    await db.capabilities.put(
      'old-capability',
      jsonEncode(<String, dynamic>{'id': 'old-capability', 'title': '旧能力'}),
    );
    await db.actionItems.put(
      'old-task',
      jsonEncode(<String, dynamic>{'id': 'old-task', 'title': '旧任务'}),
    );

    final bool upgraded = await SchemaUpgrade.ensureCurrent(db);
    expect(upgraded, isTrue);
    expect(db.capabilities.isEmpty, isTrue);
    expect(db.actionItems.isEmpty, isTrue);
    expect(db.settings.get(SchemaUpgrade.versionKey), SchemaUpgrade.currentVersion);
    expect(db.settings.get(SchemaUpgrade.seedFlagKey), isFalse);

    final bool upgradedAgain = await SchemaUpgrade.ensureCurrent(db);
    expect(upgradedAgain, isFalse, reason: '同一版本不应重复清库');

    await db.close();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });
}