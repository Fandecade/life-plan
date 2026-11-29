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
import '../core/database/seed_data.dart';
import '../core/plugin/core_modules.dart';
import '../core/plugin/module_registry.dart';
import '../core/services/dashboard_service.dart';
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
    required this.routines,
    required this.schedules,
    required this.modules,
    required this.theme,
    required this.uiStyle,
    required this.homeSettings,
    required this.dashboard,
    required this.reminderSettings,
    required this.reminders,
    required this.notifications,
    required this.aiSettings,
    required this.aiAssistant,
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
  final RoutineService routines;
  final ScheduleService schedules;
  final ModuleRegistry modules;
  final ThemeController theme;
  final UiStyleController uiStyle;
  final HomeSettings homeSettings;
  final DashboardService dashboard;
  final ReminderSettings reminderSettings;
  final ReminderService reminders;
  final NotificationService notifications;
  final AiSettingsController aiSettings;
  final AiAssistantService aiAssistant;

  static Future<AppBootstrap> create({String? storagePath}) async {
    final LocalDatabase db = LocalDatabase();
    await db.open(storagePath: storagePath);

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
    final AiContextBuilder aiContext = AiContextBuilder(
      visions: visions,
      capabilities: capabilities,
      actions: actions,
      blocks: timeBlocks,
      projects: projects,
      habits: foggHabits,
      reviewLogs: reviewLogs,
    );
    final AiToolRegistry aiTools = AiToolRegistry(
      context: aiContext,
      actions: actions,
      visions: visions,
      capabilities: capabilities,
      projects: projects,
      habits: foggHabits,
      reviewLogs: reviewLogs,
    );
    final AiDraftApplier aiDraftApplier = AiDraftApplier(
      visions: visions,
      capabilities: capabilities,
      actions: actions,
      projects: projects,
      routines: weeklyRoutines,
      schedules: schedules,
      habits: foggHabits,
      reviewLogs: reviewLogs,
      learningSessions: learningSessions,
      learningPlans: learningPlans,
      blocks: timeBlocks,
      countdowns: countdowns,
      artifacts: artifacts,
      insights: insights,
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
      routines: routines,
      schedules: schedules,
      modules: modules,
      theme: theme,
      uiStyle: uiStyle,
      homeSettings: homeSettings,
      dashboard: dashboard,
      reminderSettings: reminderSettings,
      reminders: reminders,
      notifications: notifications,
      aiSettings: aiSettings,
      aiAssistant: aiAssistant,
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
    db.close();
  }
}
