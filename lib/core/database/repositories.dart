import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../models/models.dart';
import '../sync/sync_hook.dart';
import '../utils/date_utils.dart';

/// 通用 JSON 实体仓储：统一解码容错、软删除与变更通知。
class JsonEntityRepository<T extends SyncEntity> extends ChangeNotifier {
  JsonEntityRepository(this._box, this._decoder) {
    _listenable = _box.listenable();
    _listenable.addListener(_handleChanged);
  }

  final Box<String> _box;
  final T Function(Map<String, dynamic> json) _decoder;
  late final ValueListenable<Box<String>> _listenable;

  /// 同步实体名（如 action_items），由 bootstrap 注入；为空时不记录变更。
  String entityName = '';

  void _handleChanged() => notifyListeners();

  /// 全部未删除实体，按最近更新排序。
  List<T> get all {
    final List<T> items = <T>[];
    for (final String raw in _box.values) {
      final T? decoded = _tryDecode(raw);
      if (decoded != null && !decoded.isDeleted) {
        items.add(decoded);
      }
    }
    items.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return items;
  }

  T? byId(String? id) {
    if (id == null) return null;
    final String? raw = _box.get(id);
    if (raw == null) return null;
    final T? decoded = _tryDecode(raw);
    if (decoded == null || decoded.isDeleted) return null;
    return decoded;
  }

  T? _tryDecode(String raw) {
    try {
      final Object? json = jsonDecode(raw);
      if (json is Map<String, dynamic>) {
        return _decoder(json);
      }
      if (json is Map) {
        return _decoder(json.cast<String, dynamic>());
      }
    } catch (_) {
      // 单条数据损坏不应阻塞整个列表渲染。
    }
    return null;
  }

  Future<void> put(T item) async {
    final Map<String, dynamic> json = item.toJson();
    await _box.put(item.id, jsonEncode(json));
    SyncHook.record(entityName, json);
  }

  /// 解码单个 JSON（供同步应用远端数据）。
  T? decode(Map<String, dynamic> json) => _decoder(json);

  /// 本地原始 JSON（供冲突比较与「保留本地」）。
  String? rawById(String id) => _box.get(id);

  Future<void> hardDelete(String id) async {
    await _box.delete(id);
  }

  Future<void> softDelete(String id) async {
    final Map<String, dynamic>? map = _readMap(id);
    if (map == null) return;
    final String now = DateTime.now().toIso8601String();
    map['deletedAt'] = now;
    map['updatedAt'] = now;
    map['syncStatus'] = SyncStatus.pendingDelete.name;
    await _box.put(id, jsonEncode(map));
    SyncHook.record(entityName, map);
  }

  /// 物理删除：先留下同步删除变更，再把本地记录彻底移除。
  ///
  /// 用于「直接删除、本地不留」的入口；远端与其他设备仍能收到删除。
  Future<void> purge(String id) async {
    final Map<String, dynamic>? map = _readMap(id);
    if (map == null) return;
    final String now = DateTime.now().toIso8601String();
    map['deletedAt'] = now;
    map['updatedAt'] = now;
    map['syncStatus'] = SyncStatus.pendingDelete.name;
    SyncHook.record(entityName, map);
    await _box.delete(id);
  }

  Map<String, dynamic>? _readMap(String id) {
    final String? raw = _box.get(id);
    if (raw == null) return null;
    try {
      final Object? json = jsonDecode(raw);
      if (json is Map<String, dynamic>) return json;
      if (json is Map) return json.cast<String, dynamic>();
    } catch (_) {
      return null;
    }
    return null;
  }

  int get count => all.length;

  @override
  void dispose() {
    _listenable.removeListener(_handleChanged);
    super.dispose();
  }
}

class VisionRepository extends JsonEntityRepository<Vision> {
  VisionRepository(Box<String> box) : super(box, Vision.fromJson);

  /// 切换栏顺序：显式 sortOrder 优先，其次按创建时间稳定排列。
  static int compareOrder(Vision a, Vision b) {
    if (a.sortOrder != b.sortOrder) {
      return a.sortOrder.compareTo(b.sortOrder);
    }
    return a.createdAt.compareTo(b.createdAt);
  }

  List<Vision> get ordered => all.toList(growable: false)..sort(compareOrder);

  Future<Vision> create({
    required String title,
    String description = '',
    String timeHorizon = '3年',
    String colorHex = '#4A5F7A',
    int? sortOrder,
  }) async {
    final List<Vision> existing = all;
    int maxOrder = -1;
    for (final Vision item in existing) {
      if (item.sortOrder > maxOrder) maxOrder = item.sortOrder;
    }
    final Vision vision = Vision.create(
      title: title.trim(),
      description: description,
      timeHorizon: timeHorizon,
      colorHex: colorHex,
      sortOrder: sortOrder ?? maxOrder + 1,
    );
    await put(vision);
    return vision;
  }

  /// 拖动排序：把愿景移动到目标索引（拖动落点所在项的位置）。
  Future<void> moveTo(String visionId, int targetIndex) async {
    final List<Vision> list = ordered.toList();
    final int from = list.indexWhere((Vision item) => item.id == visionId);
    if (from < 0) return;
    final int to = targetIndex.clamp(0, list.length - 1);
    if (from == to) return;
    final Vision moved = list.removeAt(from);
    list.insert(to, moved);
    for (int i = 0; i < list.length; i++) {
      if (list[i].sortOrder != i) {
        await save(list[i].copyWith(sortOrder: i));
      }
    }
  }

  /// 在切换栏中前后移动（delta = -1 前移，+1 后移）。
  Future<void> move(String visionId, int delta) async {
    final List<Vision> list = ordered;
    final int index = list.indexWhere((Vision item) => item.id == visionId);
    final int target = index + delta;
    if (index < 0 || target < 0 || target >= list.length) return;

    for (int i = 0; i < list.length; i++) {
      if (list[i].sortOrder != i) {
        await save(list[i].copyWith(sortOrder: i));
      }
    }
    await save(list[index].copyWith(sortOrder: target));
    await save(list[target].copyWith(sortOrder: index));
  }

  Future<void> save(Vision vision) =>
      put(vision.copyWith(syncStatus: SyncStatus.pendingUpdate));
}

class CapabilityRepository extends JsonEntityRepository<Capability> {
  CapabilityRepository(Box<String> box) : super(box, Capability.fromJson);

  static int compareOrder(Capability a, Capability b) {
    if (a.sortOrder != b.sortOrder) {
      return a.sortOrder.compareTo(b.sortOrder);
    }
    return a.createdAt.compareTo(b.createdAt);
  }

  List<Capability> forVision(String visionId) => all
      .where((Capability item) => item.visionId == visionId)
      .toList(growable: false)
    ..sort(compareOrder);

  /// 愿景直属的领域节点。
  List<Capability> rootsOf(String visionId) => forVision(visionId)
      .where((Capability item) => item.parentId == null)
      .toList(growable: false);

  List<Capability> childrenOf(String parentId) => all
      .where((Capability item) => item.parentId == parentId)
      .toList(growable: false)
    ..sort(compareOrder);

  /// 含根节点的完整子树，迭代式 BFS + 已访问集合，脏数据也不会死循环。
  List<Capability> subtreeOf(String rootId) {
    final Capability? root = byId(rootId);
    if (root == null) return const <Capability>[];
    final Map<String, List<Capability>> childrenByParent =
        <String, List<Capability>>{};
    for (final Capability item in all) {
      final String? parentId = item.parentId;
      if (parentId == null) continue;
      childrenByParent.putIfAbsent(parentId, () => <Capability>[]).add(item);
    }
    final List<Capability> result = <Capability>[root];
    final Set<String> visited = <String>{root.id};
    final List<String> queue = <String>[root.id];
    while (queue.isNotEmpty) {
      final String current = queue.removeAt(0);
      for (final Capability child
          in childrenByParent[current] ?? const <Capability>[]) {
        if (!visited.add(child.id)) continue;
        result.add(child);
        queue.add(child.id);
      }
    }
    return result;
  }

  /// 从根到父节点的路径（不含自身）。
  List<Capability> ancestorsOf(String id) {
    final List<Capability> result = <Capability>[];
    final Set<String> visited = <String>{id};
    String? parentId = byId(id)?.parentId;
    while (parentId != null && visited.add(parentId)) {
      final Capability? parent = byId(parentId);
      if (parent == null) break;
      result.insert(0, parent);
      parentId = parent.parentId;
    }
    return result;
  }

  /// 完整路径，例如「软件工程 / 前端 / React」。
  String pathLabel(String id, {String separator = ' / '}) {
    final Capability? node = byId(id);
    if (node == null) return '';
    final List<String> parts = <String>[
      ...ancestorsOf(id).map((Capability item) => item.title),
      node.title,
    ];
    return parts.where((String item) => item.trim().isNotEmpty).join(separator);
  }

  /// 是否可以把 [id] 移动到 [newParentId] 之下。
  bool canMove(String id, String? newParentId) {
    if (id == newParentId) return false;
    final Capability? node = byId(id);
    if (node == null) return false;
    if (newParentId == null) return true;
    final Capability? parent = byId(newParentId);
    if (parent == null || parent.visionId != node.visionId) return false;
    return !subtreeOf(id).any((Capability item) => item.id == newParentId);
  }

  /// 移动节点并重算整棵子树的层级；非法移动直接忽略。
  Future<void> move(String id, String? newParentId, {int? sortOrder}) async {
    if (!canMove(id, newParentId)) return;
    final Capability? node = byId(id);
    if (node == null) return;
    final int nextDepth =
        newParentId == null ? 0 : ((byId(newParentId)?.depth ?? 0) + 1);
    await save(
      node.copyWith(
        parentId: newParentId,
        clearParent: newParentId == null,
        depth: nextDepth,
        sortOrder: sortOrder ?? _nextSortOrder(newParentId),
      ),
    );
    for (final Capability descendant in subtreeOf(id)) {
      if (descendant.id == id) continue;
      final int expected =
          ((byId(descendant.parentId)?.depth ?? 0) + 1).clamp(0, 99);
      if (descendant.depth != expected) {
        await save(descendant.copyWith(depth: expected));
      }
    }
  }

  int _nextSortOrder(String? parentId) {
    int maxOrder = -1;
    for (final Capability item in all) {
      if (item.parentId != parentId) continue;
      if (item.sortOrder > maxOrder) maxOrder = item.sortOrder;
    }
    return maxOrder + 1;
  }

  Future<Capability> create({
    required String visionId,
    required String title,
    String description = '',
    String targetLevel = '',
    String? parentId,
    CapabilityKind kind = CapabilityKind.subject,
    int mastery = 0,
    int targetMastery = 3,
    String masterySource = 'manual',
    String tagsJson = '[]',
  }) async {
    final Capability? parent = parentId == null ? null : byId(parentId);
    final String? resolvedParentId = parent == null ? null : parent.id;
    final Capability capability = Capability.create(
      visionId: visionId,
      title: title.trim(),
      description: description,
      targetLevel: targetLevel,
      parentId: resolvedParentId,
      kind: kind,
      depth: parent == null ? 0 : parent.depth + 1,
      sortOrder: _nextSortOrder(resolvedParentId),
      mastery: mastery,
      targetMastery: targetMastery,
      masterySource: masterySource,
      tagsJson: tagsJson,
    );
    await put(capability);
    return capability;
  }

  Future<void> save(Capability capability) =>
      put(capability.copyWith(syncStatus: SyncStatus.pendingUpdate));
}

class ActionItemRepository extends JsonEntityRepository<ActionItem> {
  ActionItemRepository(Box<String> box) : super(box, ActionItem.fromJson);

  List<ActionItem> get openItems =>
      all.where((ActionItem item) => item.isOpen).toList(growable: false);

  List<ActionItem> get inboxItems =>
      all.where((ActionItem item) => item.isInbox).toList(growable: false);

  List<ActionItem> get scheduledItems => all
      .where((ActionItem item) => item.status == ActionItemStatus.scheduled)
      .toList(growable: false);

  List<ActionItem> get completedItems =>
      all.where((ActionItem item) => item.isCompleted).toList(growable: false);

  List<ActionItem> forCapability(String capabilityId) => all
      .where((ActionItem item) => item.capabilityId == capabilityId)
      .toList(growable: false);

  List<ActionItem> childrenOf(String parentId) => all
      .where((ActionItem item) => item.parentId == parentId)
      .toList(growable: false);

  Future<ActionItem> create({
    required String title,
    String? capabilityId,
    String? parentId,
    String? projectId,
    String note = '',
    String source = 'manual',
    ExecutionMode executionMode = ExecutionMode.standard,
    int? estimatedMinutes,
    ActionItemStatus status = ActionItemStatus.inbox,
    DateTime? dueDate,
    DateTime? scheduledDate,
    String ifThenText = '',
    CognitiveLoad cognitiveLoad = CognitiveLoad.medium,
  }) async {
    final ActionItem item = ActionItem.create(
      title: title.trim(),
      capabilityId: capabilityId,
      parentId: parentId,
      projectId: projectId,
      note: note,
      source: source,
      executionMode: executionMode,
      estimatedMinutes: estimatedMinutes,
      status: status,
      dueDate: dueDate,
      scheduledDate: scheduledDate,
      ifThenText: ifThenText,
      cognitiveLoad: cognitiveLoad,
    );
    await put(item);
    return item;
  }

  Future<void> save(ActionItem item) =>
      put(item.copyWith(syncStatus: SyncStatus.pendingUpdate));

  Future<void> setStatus(String id, ActionItemStatus status) async {
    final ActionItem? item = byId(id);
    if (item == null) return;
    final bool completed = status == ActionItemStatus.completed;
    await save(
      item.copyWith(
        status: status,
        completedAt: completed ? DateTime.now() : null,
        clearCompletedAt: !completed,
      ),
    );
  }

  Future<void> toggleCompleted(String id) async {
    final ActionItem? item = byId(id);
    if (item == null) return;
    await setStatus(
      id,
      item.isCompleted ? ActionItemStatus.inbox : ActionItemStatus.completed,
    );
  }

  Future<void> defer(String id) => setStatus(id, ActionItemStatus.deferred);

  int completedCountFor(String capabilityId) =>
      forCapability(capabilityId)
          .where((ActionItem item) => item.isCompleted)
          .length;
}

class TimeBlockRepository extends JsonEntityRepository<TimeBlock> {
  TimeBlockRepository(Box<String> box) : super(box, TimeBlock.fromJson);

  List<TimeBlock> forDay(DateTime day) {
    final List<TimeBlock> result = all
        .where((TimeBlock block) => AppDate.isSameDay(block.startAt, day))
        .toList();
    result.sort((a, b) => a.startAt.compareTo(b.startAt));
    return result;
  }

  /// 一个任务的全部时间块（按开始时间升序），支持同一任务多次推进。
  List<TimeBlock> blocksForActionItem(String actionItemId) {
    final List<TimeBlock> result =
        all
            .where((TimeBlock block) => block.actionItemId == actionItemId)
            .toList()
          ..sort((TimeBlock a, TimeBlock b) => a.startAt.compareTo(b.startAt));
    return result;
  }

  /// 任务「当前」时间块：优先未完成且最晚开始的块，否则取最后一个。
  TimeBlock? forActionItem(String actionItemId) {
    final List<TimeBlock> blocks = blocksForActionItem(actionItemId);
    if (blocks.isEmpty) return null;
    final List<TimeBlock> unfinished = blocks
        .where((TimeBlock block) => !block.isCompleted)
        .toList();
    return unfinished.isEmpty ? blocks.last : unfinished.last;
  }

  TimeBlock? forReview(String reviewId) {
    for (final TimeBlock block in all) {
      if (block.learningReviewId == reviewId) return block;
    }
    return null;
  }

  Future<TimeBlock> schedule({
    required String title,
    required DateTime startAt,
    required int durationMinutes,
    String? actionItemId,
    String? learningReviewId,
    String? routineId,
  }) async {
    final TimeBlock block = TimeBlock.create(
      startAt: startAt,
      endAt: startAt.add(Duration(minutes: durationMinutes)),
      title: title,
      actionItemId: actionItemId,
      learningReviewId: learningReviewId,
      routineId: routineId,
    );
    await put(block);
    return block;
  }

  Future<void> save(TimeBlock block) =>
      put(block.copyWith(syncStatus: SyncStatus.pendingUpdate));

  Future<void> setCompleted(String id, bool completed) async {
    final TimeBlock? block = byId(id);
    if (block == null) return;
    await save(
      block.copyWith(
        isCompleted: completed,
        actualMinutes: completed ? block.plannedMinutes : null,
        clearActualMinutes: !completed,
      ),
    );
  }
}

class LearningSessionRepository extends JsonEntityRepository<LearningSession> {
  LearningSessionRepository(Box<String> box)
    : super(box, LearningSession.fromJson);

  List<LearningSession> forActionItem(String actionItemId) => all
      .where((LearningSession session) => session.actionItemId == actionItemId)
      .toList(growable: false);

  LearningSession? inProgressFor(String actionItemId) {
    for (final LearningSession session in all) {
      if (session.actionItemId == actionItemId && !session.isFinished) {
        return session;
      }
    }
    return null;
  }

  List<LearningSession> get inProgress => all
      .where((LearningSession session) => !session.isFinished)
      .toList(growable: false);

  List<LearningSession> get finished => all
      .where((LearningSession session) => session.isFinished)
      .toList(growable: false);

  }

class LearningPlanRepository extends JsonEntityRepository<LearningPlan> {
  LearningPlanRepository(Box<String> box) : super(box, LearningPlan.fromJson);

}

class LearningReviewRepository extends JsonEntityRepository<LearningReview> {
  LearningReviewRepository(Box<String> box)
    : super(box, LearningReview.fromJson);

  Future<void> save(LearningReview review) =>
      put(review.copyWith(syncStatus: SyncStatus.pendingUpdate));

  List<LearningReview> get pending => all
      .where((LearningReview review) => !review.isDone)
      .toList(growable: false);

  List<LearningReview> dueBy(DateTime day) {
    final DateTime limit = AppDate.endOfDay(day);
    final List<LearningReview> result = all
        .where(
          (LearningReview review) =>
              !review.isDone && !review.dueDate.isAfter(limit),
        )
        .toList();
    result.sort(
      (LearningReview a, LearningReview b) => a.dueDate.compareTo(b.dueDate),
    );
    return result;
  }

  List<LearningReview> forSession(String sessionId) => all
      .where((LearningReview review) => review.sessionId == sessionId)
      .toList(growable: false);

  List<LearningReview> forActionItem(String actionItemId) => all
      .where((LearningReview review) => review.actionItemId == actionItemId)
      .toList(growable: false);

  int get pendingCount => pending.length;


  /// 计划闭环通过后按固定节点生成复习提醒；同会话同间隔已存在时跳过。
  Future<List<LearningReview>> scheduleIntervals({
    required String sessionId,
    required String actionItemId,
    List<int> intervals = closureReviewIntervals,
    DateTime? base,
  }) async {
    final DateTime start = AppDate.startOfDay(base ?? DateTime.now());
    final Set<int> existing = forSession(sessionId)
        .map((LearningReview review) => review.intervalDays)
        .toSet();
    final List<LearningReview> created = <LearningReview>[];
    for (final int days in intervals) {
      if (existing.contains(days)) continue;
      final LearningReview review = LearningReview.create(
        sessionId: sessionId,
        actionItemId: actionItemId,
        dueDate: start.add(Duration(days: days)),
        intervalDays: days,
      );
      await put(review);
      created.add(review);
    }
    return created;
  }

  /// 记录本次主动回忆结果，并按结果生成下一次提醒。
  Future<LearningReview> completeReview(
    LearningReview review,
    ReviewOutcome outcome, {
    DateTime? base,
  }) async {
    final DateTime now = DateTime.now();
    await put(
      review.copyWith(
        isDone: true,
        outcome: outcome,
        doneAt: now,
        syncStatus: SyncStatus.pendingUpdate,
      ),
    );

    final int nextDays = nextIntervalDays(review.intervalDays, outcome);
    final LearningReview next = LearningReview.create(
      sessionId: review.sessionId,
      actionItemId: review.actionItemId,
      dueDate: AppDate.startOfDay(base ?? now).add(Duration(days: nextDays)),
      intervalDays: nextDays,
    );
    await put(next);
    return next;
  }
}

class WeeklyRoutineRepository extends JsonEntityRepository<WeeklyRoutine> {
  WeeklyRoutineRepository(Box<String> box) : super(box, WeeklyRoutine.fromJson);

  List<WeeklyRoutine> get active => all
      .where((WeeklyRoutine routine) => routine.isActive)
      .toList(growable: false);

  List<WeeklyRoutine> forWeekday(int weekday) => all
      .where((WeeklyRoutine routine) => routine.weekday == weekday)
      .toList(growable: false);

  Future<WeeklyRoutine> create({
    required String title,
    required int weekday,
    required int startMinutes,
    required int durationMinutes,
    RoutineKind kind = RoutineKind.fixedRoutine,
    String? actionItemId,
    int colorIndex = 0,
  }) async {
    final WeeklyRoutine routine = WeeklyRoutine.create(
      title: title,
      weekday: weekday,
      startMinutes: startMinutes,
      durationMinutes: durationMinutes,
      kind: kind,
      actionItemId: actionItemId,
      colorIndex: colorIndex,
    );
    await put(routine);
    return routine;
  }

  Future<void> save(WeeklyRoutine routine) =>
      put(routine.copyWith(syncStatus: SyncStatus.pendingUpdate));
}

class RoutineExceptionRepository
    extends JsonEntityRepository<RoutineException> {
  RoutineExceptionRepository(Box<String> box)
    : super(box, RoutineException.fromJson);

  bool isSkipped(String routineId, String dateKey) {
    for (final RoutineException exception in all) {
      if (exception.routineId == routineId &&
          exception.dateKey == dateKey &&
          exception.isSkipped) {
        return true;
      }
    }
    return false;
  }

  List<RoutineException> forRoutine(String routineId) => all
      .where((RoutineException exception) => exception.routineId == routineId)
      .toList(growable: false);

  Future<void> addSkip(String routineId, String dateKey) async {
    if (isSkipped(routineId, dateKey)) return;
    await put(
      RoutineException.createSkip(routineId: routineId, dateKey: dateKey),
    );
  }

  Future<void> removeSkip(String routineId, String dateKey) async {
    for (final RoutineException exception in forRoutine(routineId)) {
      if (exception.dateKey == dateKey) {
        await softDelete(exception.id);
      }
    }
  }
}

class CountdownRepository extends JsonEntityRepository<Countdown> {
  CountdownRepository(Box<String> box) : super(box, Countdown.fromJson);

  List<Countdown> sorted() {
    final List<Countdown> items = all.toList();
    items.sort((Countdown a, Countdown b) {
      final int byOrder = a.sortOrder.compareTo(b.sortOrder);
      return byOrder != 0 ? byOrder : a.createdAt.compareTo(b.createdAt);
    });
    return items;
  }

  Future<Countdown> create({
    required String title,
    DateTime? targetAt,
    String? sourceTaskId,
    bool autoHideExpired = false,
    bool dateOnly = false,
    String? colorHex,
  }) async {
    int nextOrder = 0;
    for (final Countdown item in all) {
      if (item.sortOrder >= nextOrder) nextOrder = item.sortOrder + 1;
    }
    final Countdown item = Countdown.create(
      title: title,
      targetAt: targetAt,
      sourceTaskId: sourceTaskId,
      autoHideExpired: autoHideExpired,
      dateOnly: dateOnly,
      colorHex: colorHex,
      sortOrder: nextOrder,
    );
    await put(item);
    return item;
  }

  Future<void> save(Countdown item) =>
      put(item.copyWith(syncStatus: SyncStatus.pendingUpdate));

  Future<void> remove(Countdown item) => softDelete(item.id);

  Future<void> reorder(List<Countdown> items) async {
    for (int i = 0; i < items.length; i++) {
      final Countdown item = items[i];
      if (item.sortOrder == i) continue;
      await put(
        item.copyWith(sortOrder: i, syncStatus: SyncStatus.pendingUpdate),
      );
    }
  }
}

class ProjectRepository extends JsonEntityRepository<Project> {
  ProjectRepository(Box<String> box) : super(box, Project.fromJson);

  List<Project> byStatus(ProjectStatus status) => all
      .where((Project item) => item.status == status)
      .toList(growable: false);

  List<Project> forCapability(String capabilityId) => all
      .where((Project item) => item.capabilityIds.contains(capabilityId))
      .toList(growable: false);

  Future<Project> create({
    required String title,
    String goal = '',
    ProjectStatus status = ProjectStatus.active,
    List<String> capabilityIds = const <String>[],
    List<ProjectStage> stages = const <ProjectStage>[],
    String acceptance = '',
    String artifactUrl = '',
    String note = '',
  }) async {
    final Project project = Project.create(
      title: title,
      goal: goal,
      status: status,
      capabilityIds: capabilityIds,
      stages: stages,
      acceptance: acceptance,
      artifactUrl: artifactUrl,
      note: note,
    );
    await put(project);
    return project;
  }

  Future<void> save(Project project) =>
      put(project.copyWith(syncStatus: SyncStatus.pendingUpdate));
}

class ArtifactRepository extends JsonEntityRepository<Artifact> {
  ArtifactRepository(Box<String> box) : super(box, Artifact.fromJson);

  List<Artifact> forCapability(String capabilityId) => all
      .where((Artifact item) => item.capabilityId == capabilityId)
      .toList(growable: false);

  List<Artifact> forActionItem(String actionItemId) => all
      .where((Artifact item) => item.actionItemId == actionItemId)
      .toList(growable: false);

  Future<Artifact> create({
    required String title,
    ArtifactType type = ArtifactType.explanation,
    String? capabilityId,
    String? actionItemId,
    String? projectId,
    String? sessionId,
    String url = '',
    String note = '',
  }) async {
    final Artifact artifact = Artifact.create(
      title: title,
      type: type,
      capabilityId: capabilityId,
      actionItemId: actionItemId,
      projectId: projectId,
      sessionId: sessionId,
      url: url,
      note: note,
    );
    await put(artifact);
    return artifact;
  }

  Future<void> save(Artifact artifact) =>
      put(artifact.copyWith(syncStatus: SyncStatus.pendingUpdate));
}

class ReviewLogRepository extends JsonEntityRepository<ReviewLog> {
  ReviewLogRepository(Box<String> box) : super(box, ReviewLog.fromJson);

  Future<void> save(ReviewLog log) =>
      put(log.copyWith(syncStatus: SyncStatus.pendingUpdate));

  ReviewLog? forPeriod(ReviewPeriodType type, String periodKey) {
    for (final ReviewLog log in all) {
      if (log.periodType == type && log.periodKey == periodKey) return log;
    }
    return null;
  }

  bool hasMonthly(String periodKey) =>
      forPeriod(ReviewPeriodType.monthly, periodKey) != null;

  Set<int> reviewedMonthsOf(int year) {
    final Set<int> months = <int>{};
    for (final ReviewLog log in all) {
      if (log.periodType != ReviewPeriodType.monthly) continue;
      final List<String> parts = log.periodKey.split('-');
      if (parts.length < 2) continue;
      final int? logYear = int.tryParse(parts[0]);
      final int? logMonth = int.tryParse(parts[1]);
      if (logYear == year && logMonth != null) months.add(logMonth);
    }
    return months;
  }
}

/// 规律卡：复盘沉淀的「当…用…」规律，可检索与引用。
class InsightRepository extends JsonEntityRepository<Insight> {
  InsightRepository(Box<String> box) : super(box, Insight.fromJson);

  List<Insight> forPeriod(String periodKey) => all
      .where((Insight item) => item.periodKey == periodKey)
      .toList(growable: false);

  Future<Insight> addInsight({
    required String situation,
    required String approach,
    String boundary = '',
    String periodKey = '',
    InsightSource source = InsightSource.weekly,
  }) async {
    final Insight insight = Insight.create(
      situation: situation,
      approach: approach,
      boundary: boundary,
      periodKey: periodKey,
      source: source,
    );
    await put(insight);
    return insight;
  }

  Future<void> markVerified(String id, {bool refuted = false}) async {
    final Insight? insight = byId(id);
    if (insight == null) return;
    await put(
      insight.copyWith(
        verifiedCount: refuted
            ? insight.verifiedCount
            : insight.verifiedCount + 1,
        refutedCount: refuted ? insight.refutedCount + 1 : insight.refutedCount,
        syncStatus: SyncStatus.pendingUpdate,
      ),
    );
  }
}

class FoggHabitRepository extends JsonEntityRepository<FoggHabit> {
  FoggHabitRepository(Box<String> box) : super(box, FoggHabit.fromJson);

  List<FoggHabit> get active =>
      all.where((FoggHabit habit) => habit.isActive).toList(growable: false);

  FoggHabit? forActionItem(String actionItemId) {
    for (final FoggHabit habit in all) {
      if (habit.linkedActionItemId == actionItemId) return habit;
    }
    return null;
  }

  FoggHabit? forCapability(String capabilityId) {
    for (final FoggHabit habit in all) {
      if (habit.linkedCapabilityId == capabilityId) return habit;
    }
    return null;
  }

  Future<FoggHabit> create({
    required String anchorPrompt,
    required String tinyBehavior,
    String aspiration = '',
    String? anchorHabitId,
    String? linkedCapabilityId,
    String? linkedActionItemId,
    AnchorPeriod anchorPeriod = AnchorPeriod.anytime,
    String celebration = '握拳，默念：我做到了',
    FrictionProfile frictions = const FrictionProfile(),
    String abilityFrictionTip = '',
    String motivationNote = '',
  }) async {
    final FoggHabit habit = FoggHabit.create(
      anchorPrompt: anchorPrompt,
      tinyBehavior: tinyBehavior,
      aspiration: aspiration,
      anchorHabitId: anchorHabitId,
      linkedCapabilityId: linkedCapabilityId,
      linkedActionItemId: linkedActionItemId,
      anchorPeriod: anchorPeriod,
      celebration: celebration,
      frictions: frictions,
      abilityFrictionTip: abilityFrictionTip,
      motivationNote: motivationNote,
    );
    await put(habit);
    return habit;
  }

  Future<void> save(FoggHabit habit) =>
      put(habit.copyWith(syncStatus: SyncStatus.pendingUpdate));
}

class HabitLogRepository extends JsonEntityRepository<HabitLog> {
  HabitLogRepository(Box<String> box) : super(box, HabitLog.fromJson);

  List<HabitLog> forHabit(String habitId) => all
      .where((HabitLog log) => log.habitId == habitId)
      .toList(growable: false);

  HabitLog? forDay(String habitId, String dateKey) {
    for (final HabitLog log in all) {
      if (log.habitId == habitId && log.dateKey == dateKey) return log;
    }
    return null;
  }

  Set<String> completedDates(String habitId) =>
      forHabit(habitId)
          .where((HabitLog log) => log.isCompleted)
          .map((HabitLog log) => log.dateKey)
          .toSet();

  Future<HabitLog> logDay(
    String habitId,
    String dateKey, {
    bool isExtra = false,
  }) async {
    final HabitLog? existing = forDay(habitId, dateKey);
    if (existing != null) {
      final HabitLog updated = existing.copyWith(
        isCompleted: true,
        isExtra: isExtra || existing.isExtra,
        syncStatus: SyncStatus.pendingUpdate,
      );
      await put(updated);
      return updated;
    }
    final HabitLog log = HabitLog.create(
      habitId: habitId,
      dateKey: dateKey,
      isExtra: isExtra,
    );
    await put(log);
    return log;
  }

  Future<void> removeDay(String habitId, String dateKey) async {
    final HabitLog? existing = forDay(habitId, dateKey);
    if (existing == null) return;
    await softDelete(existing.id);
  }

  /// 记录「今天没做到」的原因（P/A/M），用于后续排查与统计。
  Future<HabitLog> logMiss(
    String habitId,
    String dateKey,
    String reason,
  ) async {
    final HabitLog? existing = forDay(habitId, dateKey);
    final HabitLog miss = existing == null
        ? HabitLog.create(
            habitId: habitId,
            dateKey: dateKey,
            isCompleted: false,
            adjustmentNote: reason,
          )
        : existing.copyWith(
            isCompleted: false,
            adjustmentNote: reason,
            syncStatus: SyncStatus.pendingUpdate,
          );
    await put(miss);
    return miss;
  }

  /// 近 [days] 天未完成原因计数：prompt / ability / motivation。
  Map<String, int> missReasons(String habitId, {int days = 30}) {
    final DateTime limit = AppDate.startOfDay(
      DateTime.now(),
    ).subtract(Duration(days: days));
    final Map<String, int> counts = <String, int>{
      'prompt': 0,
      'ability': 0,
      'motivation': 0,
    };
    for (final HabitLog log in forHabit(habitId)) {
      if (log.isCompleted) continue;
      final DateTime day = AppDate.startOfDay(log.createdAt);
      if (day.isBefore(limit)) continue;
      final String key = log.adjustmentNote.trim();
      if (counts.containsKey(key)) counts[key] = counts[key]! + 1;
    }
    return counts;
  }

  /// 温和连续天数：今天未打卡时从昨天往前算，不显示「断签」。
  int streak(String habitId, {DateTime? now}) {
    final Set<String> dates = completedDates(habitId);
    DateTime cursor = AppDate.startOfDay(now ?? DateTime.now());
    if (!dates.contains(AppDate.dateKey(cursor))) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    int count = 0;
    while (dates.contains(AppDate.dateKey(cursor))) {
      count += 1;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return count;
  }
}

class BehaviorCandidateRepository
    extends JsonEntityRepository<BehaviorCandidate> {
  BehaviorCandidateRepository(Box<String> box)
    : super(box, BehaviorCandidate.fromJson);

  List<BehaviorCandidate> get selected => all
      .where((BehaviorCandidate candidate) => candidate.isSelected)
      .toList(growable: false);

  List<BehaviorCandidate> get golden => all
      .where((BehaviorCandidate candidate) => candidate.isGolden)
      .toList(growable: false);

  Future<BehaviorCandidate> add({
    required String title,
    int impact = 3,
    int effort = 3,
  }) async {
    final BehaviorCandidate candidate = BehaviorCandidate.create(
      title: title,
      impact: impact,
      effort: effort,
    );
    await put(candidate);
    return candidate;
  }

  Future<void> save(BehaviorCandidate candidate) =>
      put(candidate.copyWith(syncStatus: SyncStatus.pendingUpdate));
}

class HabitRecipeVersionRepository
    extends JsonEntityRepository<HabitRecipeVersion> {
  HabitRecipeVersionRepository(Box<String> box)
    : super(box, HabitRecipeVersion.fromJson);

  List<HabitRecipeVersion> forHabit(String habitId) {
    final List<HabitRecipeVersion> versions = all
        .where((HabitRecipeVersion version) => version.habitId == habitId)
        .toList();
    versions.sort(
      (HabitRecipeVersion a, HabitRecipeVersion b) =>
          b.revision.compareTo(a.revision),
    );
    return versions;
  }

  int nextRevision(String habitId) {
    int max = 0;
    for (final HabitRecipeVersion version in forHabit(habitId)) {
      if (version.revision > max) max = version.revision;
    }
    return max + 1;
  }

  Future<HabitRecipeVersion> add({
    required String habitId,
    required String anchorPrompt,
    required String tinyBehavior,
    required String celebration,
    String frictionsJson = '{}',
    String note = '',
    int completedIn7Days = 0,
  }) async {
    final HabitRecipeVersion version = HabitRecipeVersion.create(
      habitId: habitId,
      revision: nextRevision(habitId),
      anchorPrompt: anchorPrompt,
      tinyBehavior: tinyBehavior,
      celebration: celebration,
      frictionsJson: frictionsJson,
      note: note,
      completedIn7Days: completedIn7Days,
    );
    await put(version);
    return version;
  }
}
