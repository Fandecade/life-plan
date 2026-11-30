import '../core/ai/ai_assistant_service.dart';
import '../core/ai/anthropic_provider.dart';
import '../core/ai/gemini_provider.dart';
import '../core/ai/ai_context_builder.dart';
import '../core/ai/ai_draft_applier.dart';
import '../core/ai/ai_key_store.dart';
import '../core/ai/ai_models.dart';
import '../core/ai/ai_settings_controller.dart';
import '../core/ai/ai_tool_registry.dart';
import '../core/ai/openai_provider.dart';
import '../core/database/local_db.dart';
import '../core/database/repositories.dart';
import '../core/database/schema_upgrade.dart';
import '../core/database/seed_data.dart';
import '../core/models/models.dart';
import '../core/plugin/core_modules.dart';
import '../core/plugin/module_registry.dart';
import '../core/services/capability_mastery.dart';
import '../core/services/dashboard_service.dart';
import '../core/services/deletion_service.dart';
import '../core/services/habit_service.dart';
import '../core/services/learning_legacy_migration.dart';
import '../core/services/notification_service.dart';
import '../core/services/reminder_service.dart';
import '../core/services/reminder_settings.dart';
import '../core/services/review_service.dart';
import '../core/services/routine_service.dart';
import '../core/services/schedule_service.dart';
import '../core/state/home_settings.dart';
import '../core/state/theme_controller.dart';
import '../core/state/ui_style_controller.dart';
import '../core/sync/sync_controller.dart';
import '../core/sync/sync_hook.dart';
import '../core/sync/sync_outbox.dart';

/// 组合根：一次性装配本地数据库、仓储、插件注册中心与全局服务。
///
/// 二期接入服务端时，仅需在这里替换仓储实现或注入同步器，
/// 模块层与界面层无需改动。
class AppBootstrap {
  AppBootstrap._({
    required this.db,
    required this.visions,
    required this.capabilities,
    required this.actions,
    required this.timeBlocks,
    required this.learningSessions,
    required this.learningReviews,
    required this.learningPlans,
    required this.weeklyRoutines,
    required this.routineExceptions,
    required this.reviewLogs,
    required this.insights,
    required this.foggHabits,
    required this.habitLogs,
    required this.behaviorCandidates,
    required this.habitRecipeVersions,
    required this.artifacts,
    required this.projects,
    required this.countdowns,
    required this.habitService,
    required this.reviewService,
    required this.mastery,
    required this.routines,
    required this.schedules,
    required this.modules,
    required this.theme,
    required this.uiStyle,
    required this.homeSettings,
    required this.dashboard,
    required this.deletions,
    required this.reminderSettings,
    required this.reminders,
    required this.notifications,
    required this.aiSettings,
    required this.aiAssistant,
    required this.sync,
  });

  final LocalDatabase db;
  final VisionRepository visions;
  final CapabilityRepository capabilities;
  final ActionItemRepository actions;
  final TimeBlockRepository timeBlocks;
  final LearningSessionRepository learningSessions;
  final LearningReviewRepository learningReviews;
  final LearningPlanRepository learningPlans;
  final WeeklyRoutineRepository weeklyRoutines;
  final RoutineExceptionRepository routineExceptions;
  final ReviewLogRepository reviewLogs;
  final InsightRepository insights;
  final FoggHabitRepository foggHabits;
  final HabitLogRepository habitLogs;
  final BehaviorCandidateRepository behaviorCandidates;
  final HabitRecipeVersionRepository habitRecipeVersions;
  final ArtifactRepository artifacts;
  final ProjectRepository projects;
  final CountdownRepository countdowns;
  final HabitService habitService;
  final ReviewService reviewService;
  final CapabilityMasteryService mastery;
  final RoutineService routines;
  final ScheduleService schedules;
  final ModuleRegistry modules;
  final ThemeController theme;
  final UiStyleController uiStyle;
  final HomeSettings homeSettings;
  final DashboardService dashboard;
  final DeletionService deletions;
  final ReminderSettings reminderSettings;
  final ReminderService reminders;
  final NotificationService notifications;
  final AiSettingsController aiSettings;
  final AiAssistantService aiAssistant;
  final SyncController sync;

  static Future<AppBootstrap> create({String? storagePath}) async {
    final LocalDatabase db = LocalDatabase();
    await db.open(storagePath: storagePath);
    await SchemaUpgrade.ensureCurrent(db);

    final VisionRepository visions = VisionRepository(db.visions);
    final CapabilityRepository capabilities = CapabilityRepository(
      db.capabilities,
    );
    final ActionItemRepository actions = ActionItemRepository(db.actionItems);
    final TimeBlockRepository timeBlocks = TimeBlockRepository(db.timeBlocks);
    final LearningSessionRepository learningSessions =
        LearningSessionRepository(db.learningSessions);
    final LearningReviewRepository learningReviews = LearningReviewRepository(
      db.learningReviews,
    );
    final LearningPlanRepository learningPlans = LearningPlanRepository(
      db.learningPlans,
    );
    final WeeklyRoutineRepository weeklyRoutines = WeeklyRoutineRepository(
      db.weeklyRoutines,
    );
    final RoutineExceptionRepository routineExceptions =
        RoutineExceptionRepository(db.routineExceptions);
    final ReviewLogRepository reviewLogs = ReviewLogRepository(db.reviewLogs);
    final InsightRepository insights = InsightRepository(db.insights);
    final FoggHabitRepository foggHabits = FoggHabitRepository(db.foggHabits);
    final HabitLogRepository habitLogs = HabitLogRepository(db.habitLogs);
    final BehaviorCandidateRepository behaviorCandidates =
        BehaviorCandidateRepository(db.behaviorCandidates);
    final HabitRecipeVersionRepository habitRecipeVersions =
        HabitRecipeVersionRepository(db.habitRecipeVersions);
    final ArtifactRepository artifacts = ArtifactRepository(db.artifacts);
    final ProjectRepository projects = ProjectRepository(db.projects);
    final CountdownRepository countdowns = CountdownRepository(db.countdowns);
    final HabitService habitService = HabitService(
      habits: foggHabits,
      logs: habitLogs,
      versions: habitRecipeVersions,
    );
    final RoutineService routines = RoutineService(
      routines: weeklyRoutines,
      exceptions: routineExceptions,
      blocks: timeBlocks,
      actions: actions,
    );
    final ScheduleService schedules = ScheduleService(
      actions: actions,
      blocks: timeBlocks,
    );
    final ReviewService reviewService = ReviewService(
      logs: reviewLogs,
      actions: actions,
      blocks: timeBlocks,
      capabilities: capabilities,
      sessions: learningSessions,
      learningPlans: learningPlans,
      learningReviews: learningReviews,
      habits: foggHabits,
      habitLogs: habitLogs,
      habitVersions: habitRecipeVersions,
      artifacts: artifacts,
      schedules: schedules,
    );
    final CapabilityMasteryService mastery = CapabilityMasteryService(
      capabilities: capabilities,
      actions: actions,
      artifacts: artifacts,
      reviews: learningReviews,
      plans: learningPlans,
    );
    final ModuleRegistry modules = ModuleRegistry(
      modules: buildModuleDescriptors(),
      settings: db.settings,
    );
    final ThemeController theme = ThemeController(db.settings);
    final UiStyleController uiStyle = UiStyleController(db.settings);
    final HomeSettings homeSettings = HomeSettings(db.settings);
    final DashboardService dashboard = DashboardService(
      actions: actions,
      blocks: timeBlocks,
      habits: foggHabits,
      habitLogs: habitLogs,
      sessions: learningSessions,
      capabilities: capabilities,
    );
    final ReminderSettings reminderSettings = ReminderSettings(db.settings);
    final ReminderService reminders = ReminderService(
      settings: reminderSettings,
      actions: actions,
      blocks: timeBlocks,
      routines: weeklyRoutines,
      exceptions: routineExceptions,
      habits: foggHabits,
      habitService: habitService,
      schedules: schedules,
      routineService: routines,
      countdowns: countdowns,
      learningReviews: learningReviews,
      settingsBox: db.settings,
    );
    final NotificationService notifications = NotificationService(
      reminders: reminders,
      settings: reminderSettings,
    );
    final Map<AiProviderKind, AiProvider> aiProviders =
        <AiProviderKind, AiProvider>{
          AiProviderKind.openai: OpenAiCompatibleProvider(),
          AiProviderKind.anthropic: AnthropicProvider(),
          AiProviderKind.gemini: GeminiProvider(),
        };
    final AiSettingsController aiSettings = AiSettingsController(
      box: db.settings,
      conversations: db.aiConversations,
      keyStore: AiKeyStore(),
      providers: aiProviders,
    );
    await aiSettings.load();
    final DeletionService deletions = DeletionService(
      visions: visions,
      capabilities: capabilities,
      actions: actions,
      timeBlocks: timeBlocks,
      learningSessions: learningSessions,
      learningReviews: learningReviews,
      learningPlans: learningPlans,
      weeklyRoutines: weeklyRoutines,
      routineExceptions: routineExceptions,
      reviewLogs: reviewLogs,
      foggHabits: foggHabits,
      habitLogs: habitLogs,
      habitRecipeVersions: habitRecipeVersions,
      artifacts: artifacts,
      projects: projects,
      countdowns: countdowns,
    );
    final AiContextBuilder aiContext = AiContextBuilder(
      visions: visions,
      capabilities: capabilities,
      actions: actions,
      blocks: timeBlocks,
      projects: projects,
      habits: foggHabits,
      reviewLogs: reviewLogs,
      insights: insights,
      learningPlans: learningPlans,
      artifacts: artifacts,
      learningReviews: learningReviews,
    );
    final AiToolRegistry aiTools = AiToolRegistry(
      context: aiContext,
      actions: actions,
      visions: visions,
      capabilities: capabilities,
      projects: projects,
      habits: foggHabits,
      reviewLogs: reviewLogs,
      timeBlocks: timeBlocks,
      artifacts: artifacts,
      learningPlans: learningPlans,
      learningReviews: learningReviews,
    );
    final AiDraftApplier aiDraftApplier = AiDraftApplier(
      visions: visions,
      capabilities: capabilities,
      actions: actions,
      projects: projects,
      routines: weeklyRoutines,
      schedules: schedules,
      habits: foggHabits,
      habitLogs: habitLogs,
      reviewLogs: reviewLogs,
      learningSessions: learningSessions,
      learningReviews: learningReviews,
      learningPlans: learningPlans,
      blocks: timeBlocks,
      countdowns: countdowns,
      artifacts: artifacts,
      insights: insights,
      deletions: deletions,
      undoBox: db.settings,
    );
    final AiAssistantService aiAssistant = AiAssistantService(
      settings: aiSettings,
      tools: aiTools,

      applier: aiDraftApplier,
    );

    await SeedData.seedIfNeeded(
      db: db,
      visions: visions,
      capabilities: capabilities,
      actions: actions,
      timeBlocks: timeBlocks,
    );

    await LearningLegacyMigration.run(
      sessions: learningSessions,
      plans: learningPlans,
      actions: actions,
      rawSessions: db.learningSessions,
      settings: db.settings,
    );

    // 同步装配：实体名 + 落点 + outbox（未登录时不产生网络请求）
    visions.entityName = 'visions';
    capabilities.entityName = 'capabilities';
    actions.entityName = 'action_items';
    timeBlocks.entityName = 'time_blocks';
    learningSessions.entityName = 'learning_sessions';
    learningReviews.entityName = 'learning_reviews';
    learningPlans.entityName = 'learning_plans';
    weeklyRoutines.entityName = 'weekly_routines';
    routineExceptions.entityName = 'routine_exceptions';
    reviewLogs.entityName = 'review_logs';
    insights.entityName = 'learning_insights';
    foggHabits.entityName = 'fogg_habits';
    habitLogs.entityName = 'habit_logs';
    behaviorCandidates.entityName = 'behavior_candidates';
    habitRecipeVersions.entityName = 'habit_recipe_versions';
    artifacts.entityName = 'artifacts';
    projects.entityName = 'projects';
    countdowns.entityName = 'countdowns';

    final SyncOutbox syncOutbox = SyncOutbox(db.syncOutbox);
    SyncHook.attach(syncOutbox);

    SyncTarget targetOf<T extends SyncEntity>(JsonEntityRepository<T> repo) {
      return SyncTarget(
        apply: (Map<String, dynamic> json, bool deleted) async {
          final String id = '${json['id'] ?? ''}';
          if (id.isEmpty) return;
          if (deleted) {
            // 远端删除同样本地不留记录。
            await repo.hardDelete(id);
            return;
          }
          final T? item = repo.decode(json);
          if (item != null) await repo.put(item);
        },
        localPayload: repo.rawById,
        allLocalJson: () =>
            repo.all.map((T item) => item.toJson()).toList(growable: false),
      );
    }

    final Map<String, SyncTarget> syncTargets = <String, SyncTarget>{
      'visions': targetOf(visions),
      'capabilities': targetOf(capabilities),
      'action_items': targetOf(actions),
      'time_blocks': targetOf(timeBlocks),
      'learning_sessions': targetOf(learningSessions),
      'learning_reviews': targetOf(learningReviews),
      'learning_plans': targetOf(learningPlans),
      'weekly_routines': targetOf(weeklyRoutines),
      'routine_exceptions': targetOf(routineExceptions),
      'review_logs': targetOf(reviewLogs),
      'learning_insights': targetOf(insights),
      'fogg_habits': targetOf(foggHabits),
      'habit_logs': targetOf(habitLogs),
      'behavior_candidates': targetOf(behaviorCandidates),
      'habit_recipe_versions': targetOf(habitRecipeVersions),
      'artifacts': targetOf(artifacts),
      'projects': targetOf(projects),
      'countdowns': targetOf(countdowns),
    };

    final SyncController sync = SyncController(
      settings: db.settings,
      outbox: syncOutbox,
      conflictsBox: db.syncConflicts,
      targets: syncTargets,
    );
    await sync.load();
    SyncHook.onRecorded = sync.scheduleSync;


    return AppBootstrap._(
      db: db,
      visions: visions,
      capabilities: capabilities,
      actions: actions,
      timeBlocks: timeBlocks,
      learningSessions: learningSessions,
      learningReviews: learningReviews,
      learningPlans: learningPlans,
      weeklyRoutines: weeklyRoutines,
      routineExceptions: routineExceptions,
      reviewLogs: reviewLogs,
      insights: insights,
      foggHabits: foggHabits,
      habitLogs: habitLogs,
      behaviorCandidates: behaviorCandidates,
      habitRecipeVersions: habitRecipeVersions,
      artifacts: artifacts,
      projects: projects,
      countdowns: countdowns,
      habitService: habitService,
      reviewService: reviewService,
      mastery: mastery,
      routines: routines,
      schedules: schedules,
      modules: modules,
      theme: theme,
      uiStyle: uiStyle,
      homeSettings: homeSettings,
      dashboard: dashboard,
      deletions: deletions,
      reminderSettings: reminderSettings,
      reminders: reminders,
      notifications: notifications,
      aiSettings: aiSettings,
      aiAssistant: aiAssistant,
      sync: sync,
    );
  }

  void dispose() {
    visions.dispose();
    capabilities.dispose();
    actions.dispose();
    timeBlocks.dispose();
    learningSessions.dispose();
    learningReviews.dispose();
    weeklyRoutines.dispose();
    routineExceptions.dispose();
    reviewLogs.dispose();
    insights.dispose();
    foggHabits.dispose();
    habitLogs.dispose();
    behaviorCandidates.dispose();
    habitRecipeVersions.dispose();
    artifacts.dispose();
    projects.dispose();
    modules.dispose();
    theme.dispose();
    uiStyle.dispose();
    homeSettings.dispose();
    reminderSettings.dispose();
    aiAssistant.dispose();
    aiSettings.dispose();
    sync.dispose();
    db.close();
  }
}
