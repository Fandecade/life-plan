import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../database/repositories.dart';
import '../models/models.dart';
import '../utils/date_utils.dart';
import 'ai_context_builder.dart';
import 'ai_models.dart';

/// P0 只读工具：让模型按需查询应用数据，不直接修改任何实体。
class AiToolRegistry {
  AiToolRegistry({
    required this.context,
    required this.actions,
    required this.visions,
    required this.capabilities,
    required this.projects,
    required this.habits,
    required this.reviewLogs,
    required this.timeBlocks,
    required this.artifacts,
    required this.learningPlans,
    required this.learningReviews,
  });

  final AiContextBuilder context;
  final ActionItemRepository actions;
  final VisionRepository visions;
  final CapabilityRepository capabilities;
  final ProjectRepository projects;
  final FoggHabitRepository habits;
  final ReviewLogRepository reviewLogs;
  final TimeBlockRepository timeBlocks;
  final ArtifactRepository artifacts;
  final LearningPlanRepository learningPlans;
  final LearningReviewRepository learningReviews;

  List<AiToolSpec> get specs => <AiToolSpec>[
    const AiToolSpec(
      name: 'get_app_snapshot',
      description: '获取应用整体快照：愿景、能力、未完成任务、今日待办、逾期、项目、习惯与最近复盘。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{},
      },
    ),
    AiToolSpec(
      name: 'list_tasks',
      description: '列出未完成任务，可按关键词或状态过滤。返回 id、标题、计划日、截止日、预计时长与归属。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'keyword': <String, dynamic>{
            'type': 'string',
            'description': '标题关键词',
          },
          'status': <String, dynamic>{
            'type': 'string',
            'description': 'inbox / scheduled / inProgress / deferred',
          },
          'limit': <String, dynamic>{'type': 'integer', 'default': 30},
        },
      },
    ),
    const AiToolSpec(
      name: 'list_visions',
      description: '列出愿景与描述，返回 id。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{},
      },
    ),
    const AiToolSpec(
      name: 'list_capabilities',
      description: '列出能力（含所属愿景、目标水平、阶段成果）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{},
      },
    ),
    const AiToolSpec(
      name: 'list_projects',
      description: '列出项目与状态。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{},
      },
    ),
    const AiToolSpec(
      name: 'list_habits',
      description: '列出启用中的福格微习惯（锚点与微行为）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{},
      },
    ),
    const AiToolSpec(
      name: 'get_review_summary',
      description: '获取最近 3 条复盘摘要（事实、卡点、调整）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{},
      },
    ),
    const AiToolSpec(
      name: 'list_insights',
      description: '获取最近沉淀的规律卡（当…用…有效 + 边界 + 验证/推翻次数）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'limit': <String, dynamic>{'type': 'integer'},
        },
      },
    ),
    AiToolSpec(
      name: 'create_vision',
      description: '生成愿景草稿（用户确认后才创建）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'title': <String, dynamic>{'type': 'string'},
          'description': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['title'],
      },
    ),
    AiToolSpec(
      name: 'create_capability',
      description: '在愿景下生成能力草稿；visionTitle 为空时挂到第一个愿景。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'visionTitle': <String, dynamic>{'type': 'string'},
          'parentPath': <String, dynamic>{
            'type': 'string',
            'description': '父能力路径，如 软件工程/前端；为空表示领域',
          },
          'kind': <String, dynamic>{
            'type': 'string',
            'description': 'domain / subject / topic / point',
          },
          'title': <String, dynamic>{'type': 'string'},
          'targetLevel': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['title'],
      },
    ),
    AiToolSpec(
      name: 'add_milestone',
      description: '为能力添加阶段成果草稿（按能力标题定位）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'capabilityTitle': <String, dynamic>{
            'type': 'string',
            'description': '能力路径或唯一标题，如 软件工程/前端/React',
          },
          'title': <String, dynamic>{'type': 'string'},
          'evidence': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['capabilityTitle', 'title'],
      },
    ),
    AiToolSpec(
      name: 'create_project',
      description: '生成项目草稿。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'title': <String, dynamic>{'type': 'string'},
          'goal': <String, dynamic>{'type': 'string'},
          'acceptance': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['title'],
      },
    ),
    AiToolSpec(
      name: 'create_task',
      description: '生成任务草稿；可按标题挂到能力或项目。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'title': <String, dynamic>{'type': 'string'},
          'note': <String, dynamic>{'type': 'string'},
          'estimatedMinutes': <String, dynamic>{'type': 'integer'},
          'dueDate': <String, dynamic>{
            'type': 'string',
            'description': 'yyyy-MM-dd',
          },
          'capabilityTitle': <String, dynamic>{
            'type': 'string',
            'description': '能力路径或唯一标题，如 软件工程/前端/React',
          },
          'projectTitle': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['title'],
      },
    ),
    AiToolSpec(
      name: 'schedule_task',
      description: '生成排期草稿（date=yyyy-MM-dd，startTime=HH:mm）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'taskTitle': <String, dynamic>{'type': 'string'},
          'date': <String, dynamic>{'type': 'string'},
          'startTime': <String, dynamic>{'type': 'string'},
          'durationMinutes': <String, dynamic>{'type': 'integer'},
        },
        'required': <String>['taskTitle', 'date'],
      },
    ),
    AiToolSpec(
      name: 'plan_learning',
      description: '生成输出式学习计划草稿：创建学习任务，可选排期到某天。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'title': <String, dynamic>{'type': 'string'},
          'note': <String, dynamic>{'type': 'string'},
          'estimatedMinutes': <String, dynamic>{'type': 'integer'},
          'dueDate': <String, dynamic>{
            'type': 'string',
            'description': 'yyyy-MM-dd',
          },
          'capabilityTitle': <String, dynamic>{
            'type': 'string',
            'description': '能力路径或唯一标题，如 软件工程/前端/React',
          },
          'projectTitle': <String, dynamic>{'type': 'string'},
          'scheduleDate': <String, dynamic>{
            'type': 'string',
            'description': 'yyyy-MM-dd',
          },
          'startTime': <String, dynamic>{
            'type': 'string',
            'description': 'HH:mm',
          },
        },
        'required': <String>['title'],
      },
    ),
    AiToolSpec(
      name: 'create_weekly_routine',
      description: '生成固定安排草稿（weekday 1=周一 … 7=周日）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'title': <String, dynamic>{'type': 'string'},
          'weekday': <String, dynamic>{'type': 'integer'},
          'startTime': <String, dynamic>{'type': 'string'},
          'durationMinutes': <String, dynamic>{'type': 'integer'},
          'linkedTaskTitle': <String, dynamic>{'type': 'string'},
        },
        'required': <String>[
          'title',
          'weekday',
          'startTime',
          'durationMinutes',
        ],
      },
    ),
    AiToolSpec(
      name: 'create_habit_recipe',
      description: '生成福格微习惯配方草稿（锚点 + 15 秒微行为 + 庆祝）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'anchorPrompt': <String, dynamic>{'type': 'string'},
          'tinyBehavior': <String, dynamic>{'type': 'string'},
          'celebration': <String, dynamic>{'type': 'string'},
          'abilityFrictionTip': <String, dynamic>{'type': 'string'},
          'anchorPeriod': <String, dynamic>{
            'type': 'string',
            'enum': <String>['morning', 'midday', 'evening', 'anytime'],
          },
          'linkedCapabilityTitle': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['anchorPrompt', 'tinyBehavior'],
      },
    ),
    AiToolSpec(
      name: 'propose_review_adjustments',
      description: '生成复盘调整建议草稿（追加到当前周期的调整/聚焦/If-Then）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'periodType': <String, dynamic>{
            'type': 'string',
            'enum': <String>['daily', 'weekly', 'monthly', 'yearly'],
          },
          'periodKey': <String, dynamic>{'type': 'string'},
          'adjustments': <String, dynamic>{'type': 'string'},
          'focus': <String, dynamic>{'type': 'string'},
          'ifThen': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['adjustments'],
      },
    ),
    AiToolSpec(
      name: 'update_vision',
      description: '更新愿景草稿（按标题定位）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'visionTitle': <String, dynamic>{'type': 'string'},
          'title': <String, dynamic>{'type': 'string'},
          'description': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['visionTitle'],
      },
    ),
    AiToolSpec(
      name: 'update_capability',
      description: '更新能力草稿（按标题定位）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'capabilityTitle': <String, dynamic>{
            'type': 'string',
            'description': '能力路径或唯一标题，如 软件工程/前端/React',
          },
          'title': <String, dynamic>{'type': 'string'},
          'targetLevel': <String, dynamic>{'type': 'string'},
          'visionTitle': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['capabilityTitle'],
      },
    ),
    AiToolSpec(
      name: 'update_task_fields',
      description: '更新任务字段草稿（不改完成状态；空值表示不修改）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'taskTitle': <String, dynamic>{'type': 'string'},
          'title': <String, dynamic>{'type': 'string'},
          'note': <String, dynamic>{'type': 'string'},
          'estimatedMinutes': <String, dynamic>{'type': 'integer'},
          'dueDate': <String, dynamic>{
            'type': 'string',
            'description': 'yyyy-MM-dd',
          },
          'capabilityTitle': <String, dynamic>{
            'type': 'string',
            'description': '能力路径或唯一标题，如 软件工程/前端/React',
          },
          'projectTitle': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['taskTitle'],
      },
    ),
    AiToolSpec(
      name: 'update_project',
      description: '更新项目草稿（标题/目标/验收/状态）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'projectTitle': <String, dynamic>{'type': 'string'},
          'title': <String, dynamic>{'type': 'string'},
          'goal': <String, dynamic>{'type': 'string'},
          'acceptance': <String, dynamic>{'type': 'string'},
          'status': <String, dynamic>{
            'type': 'string',
            'enum': <String>['active', 'paused', 'completed', 'archived'],
          },
        },
        'required': <String>['projectTitle'],
      },
    ),
    AiToolSpec(
      name: 'add_project_stage',
      description: '为项目添加阶段草稿。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'projectTitle': <String, dynamic>{'type': 'string'},
          'title': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['projectTitle', 'title'],
      },
    ),
    AiToolSpec(
      name: 'cancel_schedule',
      description: '取消任务排期草稿（任务保留，回到待安排）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'taskTitle': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['taskTitle'],
      },
    ),
    AiToolSpec(
      name: 'create_learning',
      description: '生成单阶段学习计划草稿（可配对任务、可自定义步骤；不配对时 title 必填）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'title': <String, dynamic>{'type': 'string'},
          'taskTitle': <String, dynamic>{
            'type': 'string',
            'description': '要配对的任务标题（可选）',
          },
          'steps': <String, dynamic>{
            'type': 'array',
            'description': '自定义步骤；为空则只生成一个与标题同名的步骤',
            'items': <String, dynamic>{
              'type': 'object',
              'properties': <String, dynamic>{
                'title': <String, dynamic>{'type': 'string'},
                'content': <String, dynamic>{'type': 'string'},
              },
              'required': <String>['title'],
            },
          },
          'learningType': <String, dynamic>{
            'type': 'string',
            'enum': <String>[
              'declarative',
              'procedural',
              'project',
              'language',
              'custom',
            ],
          },
          'mode': <String, dynamic>{
            'type': 'string',
            'enum': <String>['full', 'quick'],
          },
        },
        'required': <String>['title'],
      },
    ),
    AiToolSpec(
      name: 'create_learning_plan',
      description: '生成学习计划草稿：3–5 个阶段，每阶段 2–4 步；每步含目标/操作/输出要求/完成标准。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'title': <String, dynamic>{'type': 'string'},
          'taskTitle': <String, dynamic>{'type': 'string'},
          'goal': <String, dynamic>{'type': 'string'},
          'basics': <String, dynamic>{'type': 'string'},
          'timeBudgetMinutes': <String, dynamic>{'type': 'integer'},
          'phases': <String, dynamic>{
            'type': 'array',
            'items': <String, dynamic>{
              'type': 'object',
              'properties': <String, dynamic>{
                'title': <String, dynamic>{'type': 'string'},
                'summary': <String, dynamic>{'type': 'string'},
                'estimatedMinutes': <String, dynamic>{'type': 'integer'},
                'steps': <String, dynamic>{
                  'type': 'array',
                  'items': <String, dynamic>{
                    'type': 'object',
                    'properties': <String, dynamic>{
                      'title': <String, dynamic>{'type': 'string'},
                      'purpose': <String, dynamic>{'type': 'string'},
                      'actions': <String, dynamic>{
                        'type': 'array',
                        'items': <String, dynamic>{'type': 'string'},
                      },
                      'outputPrompt': <String, dynamic>{'type': 'string'},
                      'completionCriteria': <String, dynamic>{'type': 'string'},
                      'methodTags': <String, dynamic>{
                        'type': 'array',
                        'items': <String, dynamic>{'type': 'string'},
                      },
                      'knowledgeTags': <String, dynamic>{
                        'type': 'array',
                        'items': <String, dynamic>{'type': 'string'},
                      },
                    },
                    'required': <String>['title'],
                  },
                },
              },
              'required': <String>['title', 'steps'],
            },
          },
        },
        'required': <String>['title', 'phases'],
      },
    ),
    AiToolSpec(
      name: 'regenerate_followup_steps',
      description: '重生成学习计划的后续阶段（不推翻已完成阶段）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'planTitle': <String, dynamic>{'type': 'string'},
          'fromPhaseId': <String, dynamic>{'type': 'string'},
          'phases': <String, dynamic>{
            'type': 'array',
            'items': <String, dynamic>{'type': 'object'},
          },
        },
        'required': <String>['planTitle', 'phases'],
      },
    ),
    AiToolSpec(
      name: 'create_time_block',
      description: '生成时间块草稿（startAt=yyyy-MM-ddTHH:mm），可关联任务。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'title': <String, dynamic>{'type': 'string'},
          'startAt': <String, dynamic>{
            'type': 'string',
            'description': 'yyyy-MM-ddTHH:mm',
          },
          'durationMinutes': <String, dynamic>{'type': 'integer'},
          'taskTitle': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['title', 'startAt'],
      },
    ),
    AiToolSpec(
      name: 'create_countdown',
      description: '生成主页倒计时草稿（targetAt=yyyy-MM-ddTHH:mm 或 yyyy-MM-dd）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'title': <String, dynamic>{'type': 'string'},
          'targetAt': <String, dynamic>{'type': 'string'},
          'dateOnly': <String, dynamic>{'type': 'boolean'},
          'taskTitle': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['title', 'targetAt'],
      },
    ),
    AiToolSpec(
      name: 'create_artifact',
      description:
          '生成能力成果草稿（type=explanation/derivation/exercise/code/project/presentation）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'title': <String, dynamic>{'type': 'string'},
          'type': <String, dynamic>{
            'type': 'string',
            'enum': <String>[
              'explanation',
              'derivation',
              'exercise',
              'code',
              'project',
              'presentation',
            ],
          },
          'capabilityTitle': <String, dynamic>{
            'type': 'string',
            'description': '能力路径或唯一标题，如 软件工程/前端/React',
          },
          'taskTitle': <String, dynamic>{'type': 'string'},
          'projectTitle': <String, dynamic>{'type': 'string'},
          'url': <String, dynamic>{'type': 'string'},
          'note': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['title'],
      },
    ),
    AiToolSpec(
      name: 'add_insight',
      description: '生成规律卡草稿：当 situation 时，用 approach 有效。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'situation': <String, dynamic>{'type': 'string'},
          'approach': <String, dynamic>{'type': 'string'},
          'boundary': <String, dynamic>{'type': 'string'},
          'periodKey': <String, dynamic>{'type': 'string'},
          'source': <String, dynamic>{
            'type': 'string',
            'enum': <String>['weekly', 'monthly', 'yearly'],
          },
        },
        'required': <String>['situation', 'approach'],
      },
    ),
    AiToolSpec(
      name: 'update_habit_recipe',
      description:
          '更新已有微习惯的配方（锚点/微行为/庆祝/愿望），按微行为或 id 定位。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'habitTitle': <String, dynamic>{'type': 'string'},
          'anchorPrompt': <String, dynamic>{'type': 'string'},
          'tinyBehavior': <String, dynamic>{'type': 'string'},
          'celebration': <String, dynamic>{'type': 'string'},
          'aspiration': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['habitTitle'],
      },
    ),
    AiToolSpec(
      name: 'list_time_blocks',
      description: '查询某天的时间盒安排（date=yyyy-MM-dd，默认今天）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'date': <String, dynamic>{'type': 'string'},
        },
      },
    ),
    AiToolSpec(
      name: 'list_artifacts',
      description: '查询能力成果，可按能力路径或项目标题过滤。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'capabilityTitle': <String, dynamic>{'type': 'string'},
          'projectTitle': <String, dynamic>{'type': 'string'},
          'limit': <String, dynamic>{'type': 'integer'},
        },
      },
    ),
    AiToolSpec(
      name: 'list_learning_plans',
      description: '查询学习计划、状态、阶段数、绑定任务与归属主题。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'limit': <String, dynamic>{'type': 'integer'},
        },
      },
    ),
    AiToolSpec(
      name: 'list_learning_reviews',
      description: '查询待复习节点，可按任务标题过滤。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'taskTitle': <String, dynamic>{'type': 'string'},
          'limit': <String, dynamic>{'type': 'integer'},
        },
      },
    ),
    AiToolSpec(
      name: 'habit_checkin',
      description: '为微习惯打卡草稿（date=yyyy-MM-dd，默认今天）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'habitTitle': <String, dynamic>{'type': 'string'},
          'date': <String, dynamic>{'type': 'string'},
          'isExtra': <String, dynamic>{'type': 'boolean'},
        },
        'required': <String>['habitTitle'],
      },
    ),
    AiToolSpec(
      name: 'update_task_status',
      description:
          '更新行动状态草稿：inbox/scheduled/inProgress/consolidating/completed/deferred。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'taskTitle': <String, dynamic>{'type': 'string'},
          'status': <String, dynamic>{'type': 'string'},
        },
        'required': <String>['taskTitle', 'status'],
      },
    ),
    AiToolSpec(
      name: 'start_learning_session',
      description: '为任务或学习计划开始一次学习会话草稿。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'taskTitle': <String, dynamic>{'type': 'string'},
          'planTitle': <String, dynamic>{'type': 'string'},
          'title': <String, dynamic>{'type': 'string'},
        },
      },
    ),
    AiToolSpec(
      name: 'complete_review',
      description: '完成该任务最近一条到期复习草稿（outcome=smooth/again）。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'taskTitle': <String, dynamic>{'type': 'string'},
          'outcome': <String, dynamic>{
            'type': 'string',
            'enum': <String>['smooth', 'again'],
          },
        },
        'required': <String>['taskTitle'],
      },
    ),
    AiToolSpec(
      name: 'delete_entity',
      description:
          '删除实体草稿（必须用户确认）：kind=task/capability/project/habit/plan。',
      parameters: <String, dynamic>{
        'type': 'object',
        'properties': <String, dynamic>{
          'kind': <String, dynamic>{
            'type': 'string',
            'enum': <String>['task', 'capability', 'project', 'habit', 'plan'],
          },
          'title': <String, dynamic>{
            'type': 'string',
            'description': '标题或能力路径，如 软件工程/前端/React',
          },
        },
        'required': <String>['kind', 'title'],
      },
    ),
  ];

  Future<Map<String, dynamic>> execute(
    String name,
    Map<String, dynamic> arguments,
  ) async {
    switch (name) {
      case 'get_app_snapshot':
        return context.buildSnapshot();
      case 'list_tasks':
        return _listTasks(arguments);
      case 'list_visions':
        return <String, dynamic>{
          'items': visions.all
              .map(
                (Vision vision) => <String, dynamic>{
                  'id': vision.id,
                  'title': vision.title,
                  'description': vision.description,
                },
              )
              .toList(growable: false),
        };
      case 'list_capabilities':
        return <String, dynamic>{
          'items': capabilities.all
              .map(
                (Capability capability) => <String, dynamic>{
                  'id': capability.id,
                  'visionId': capability.visionId,
                  'title': capability.title,
                  'targetLevel': capability.targetLevel,
                  'milestones': capability.milestones
                      .map((CapabilityMilestone item) => item.title)
                      .toList(growable: false),
                },
              )
              .toList(growable: false),
        };
      case 'list_projects':
        return <String, dynamic>{
          'items': projects.all
              .map(
                (Project project) => <String, dynamic>{
                  'id': project.id,
                  'title': project.title,
                  'status': project.status.label,
                },
              )
              .toList(growable: false),
        };
      case 'list_habits':
        return <String, dynamic>{
          'items': habits.all
              .where((FoggHabit habit) => habit.isActive)
              .map(
                (FoggHabit habit) => <String, dynamic>{
                  'id': habit.id,
                  'anchor': habit.anchorPrompt,
                  'tinyBehavior': habit.tinyBehavior,
                },
              )
              .toList(growable: false),
        };
      case 'get_review_summary':
        return <String, dynamic>{
          'items': reviewLogs.all
              .take(3)
              .map(
                (ReviewLog log) => <String, dynamic>{
                  'period': log.periodKey,
                  'type': log.periodType.label,
                  'wins': log.winsText,
                  'blockers': log.blockersText,
                  'adjustments': log.adjustmentsText,
                  'focus': log.focusText,
                },
              )
              .toList(growable: false),
        };
      case 'list_insights':
        final int limit = (arguments['limit'] as num?)?.toInt() ?? 20;
        return <String, dynamic>{
          'items': context.insights.all
              .take(limit.clamp(1, 50))
              .map(
                (Insight item) => <String, dynamic>{
                  'situation': item.situation,
                  'approach': item.approach,
                  'boundary': item.boundary,
                  'verified': item.verifiedCount,
                  'refuted': item.refutedCount,
                  'periodKey': item.periodKey,
                },
              )
              .toList(growable: false),
        };
      case 'create_vision':
        return _draft(
          'create_vision',
          arguments,
          '创建愿景「${_text(arguments['title'])}」',
        );
      case 'create_capability':
        return _draft(
          'create_capability',
          arguments,
          '创建能力「${_text(arguments['title'])}」',
        );
      case 'add_milestone':
        return _draft(
          'add_milestone',
          arguments,
          '为能力「${_text(arguments['capabilityTitle'])}」添加成果「${_text(arguments['title'])}」',
        );
      case 'create_project':
        return _draft(
          'create_project',
          arguments,
          '创建项目「${_text(arguments['title'])}」',
        );
      case 'create_task':
        return _draft(
          'create_task',
          arguments,
          '创建任务「${_text(arguments['title'])}」',
        );
      case 'schedule_task':
        return _draft(
          'schedule_task',
          arguments,
          '排期「${_text(arguments['taskTitle'])}」到 ${_text(arguments['date'])} ${_text(arguments['startTime'])}',
        );
      case 'plan_learning':
        return _draft(
          'plan_learning',
          arguments,
          '创建学习计划「${_text(arguments['title'])}」',
        );
      case 'create_weekly_routine':
        return _draft(
          'create_weekly_routine',
          arguments,
          '固定安排「${_text(arguments['title'])}」',
        );
      case 'create_habit_recipe':
        return _draft(
          'create_habit_recipe',
          arguments,
          '微习惯「${_text(arguments['tinyBehavior'])}」',
        );
      case 'propose_review_adjustments':
        return _draft(
          'propose_review_adjustments',
          arguments,
          '复盘调整建议（${_text(arguments['periodType'])}）',
        );
      case 'update_vision':
        return _draft(
          'update_vision',
          arguments,
          '更新愿景「${_text(arguments['visionTitle'])}」',
        );
      case 'update_capability':
        return _draft(
          'update_capability',
          arguments,
          '更新能力「${_text(arguments['capabilityTitle'])}」',
        );
      case 'update_task_fields':
        return _draft(
          'update_task_fields',
          arguments,
          '更新任务「${_text(arguments['taskTitle'])}」',
        );
      case 'update_project':
        return _draft(
          'update_project',
          arguments,
          '更新项目「${_text(arguments['projectTitle'])}」',
        );
      case 'add_project_stage':
        return _draft(
          'add_project_stage',
          arguments,
          '为项目「${_text(arguments['projectTitle'])}」添加阶段「${_text(arguments['title'])}」',
        );
      case 'cancel_schedule':
        return _draft(
          'cancel_schedule',
          arguments,
          '取消任务「${_text(arguments['taskTitle'])}」的排期',
        );
      case 'create_learning':
        return _draft(
          'create_learning',
          arguments,
          '新建学习「${_text(arguments['title'])}」',
        );
      case 'create_learning_plan':
        return _draft(
          'create_learning_plan',
          arguments,
          '生成学习计划「${_text(arguments['title'])}」',
        );
      case 'regenerate_followup_steps':
        return _draft(
          'regenerate_followup_steps',
          arguments,
          '重生成计划「${_text(arguments['planTitle'])}」的后续步骤',
        );
      case 'create_time_block':
        return _draft(
          'create_time_block',
          arguments,
          '时间块「${_text(arguments['title'])}」',
        );
      case 'create_countdown':
        return _draft(
          'create_countdown',
          arguments,
          '倒计时「${_text(arguments['title'])}」',
        );
      case 'create_artifact':
        return _draft(
          'create_artifact',
          arguments,
          '能力成果「${_text(arguments['title'])}」',
        );
      case 'add_insight':
        return _draft(
          'add_insight',
          arguments,
          '规律卡「当${_text(arguments['situation'])}时」',
        );
      case 'update_habit_recipe':
        return _draft(
          'update_habit_recipe',
          arguments,
          '更新微习惯「${_text(arguments['habitTitle'])}」',
        );
      case 'list_time_blocks':
        return _listTimeBlocks(arguments);
      case 'list_artifacts':
        return _listArtifacts(arguments);
      case 'list_learning_plans':
        return _listLearningPlans(arguments);
      case 'list_learning_reviews':
        return _listLearningReviews(arguments);
      case 'habit_checkin':
        return _draft(
          'habit_checkin',
          arguments,
          '打卡「${_text(arguments['habitTitle'])}」',
        );
      case 'update_task_status':
        return _draft(
          'update_task_status',
          arguments,
          '更新「${_text(arguments['taskTitle'])}」状态为 ${_text(arguments['status'])}',
        );
      case 'start_learning_session':
        final String learningTarget = _text(arguments['taskTitle']).isEmpty
            ? _text(arguments['planTitle'])
            : _text(arguments['taskTitle']);
        return _draft(
          'start_learning_session',
          arguments,
          '开始学习「$learningTarget」',
        );
      case 'complete_review':
        return _draft(
          'complete_review',
          arguments,
          '完成复习「${_text(arguments['taskTitle'])}」',
        );
      case 'delete_entity':
        return _draft(
          'delete_entity',
          arguments,
          '删除 ${_text(arguments['kind'])}「${_text(arguments['title'])}」',
        );
      default:
        return <String, dynamic>{'error': '未知工具：$name'};
    }
  }

  String _text(Object? value) => '${value ?? ''}'.trim();

  Map<String, dynamic> _draft(
    String tool,
    Map<String, dynamic> args,
    String summary,
  ) {
    final AiDraft draft = AiDraft(
      id: const Uuid().v4(),
      tool: tool,
      args: args,
      summary: summary,
    );
    return <String, dynamic>{
      'draft': draft.toJson(),
      'note': '已生成草稿，等待用户确认；不要重复生成同一项。',
    };
  }

  Map<String, dynamic> _listTasks(Map<String, dynamic> arguments) {
    final String keyword = '${arguments['keyword'] ?? ''}'.trim().toLowerCase();
    final String status = '${arguments['status'] ?? ''}'.trim();
    final int limit = (arguments['limit'] as num?)?.toInt().clamp(1, 100) ?? 30;

    final List<ActionItem> items = actions.all
        .where((ActionItem item) => !item.isCompleted)
        .where(
          (ActionItem item) => status.isEmpty || item.status.name == status,
        )
        .where(
          (ActionItem item) =>
              keyword.isEmpty ||
              item.title.toLowerCase().contains(keyword) ||
              item.note.toLowerCase().contains(keyword),
        )
        .take(limit)
        .toList(growable: false);

    return <String, dynamic>{
      'items': items
          .map(
            (ActionItem item) => <String, dynamic>{
              'id': item.id,
              'title': item.title,
              'note': item.note,
              'status': item.status.label,
              'scheduledDate': item.scheduledDate?.toIso8601String(),
              'dueDate': item.dueDate?.toIso8601String(),
              'estimatedMinutes': item.estimatedMinutes,
              'capabilityId': item.capabilityId,
              'projectId': item.projectId,
              'parentId': item.parentId,
            },
          )
          .toList(growable: false),
    };
  }

  String? _capabilityIdOf(String titleOrPath) {
    final List<String> parts = titleOrPath
        .split('/')
        .map((String item) => item.trim())
        .where((String item) => item.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) return null;
    final String leaf = parts.last.toLowerCase();
    for (final Capability item in capabilities.all) {
      if (item.title.trim().toLowerCase() == leaf) return item.id;
    }
    return null;
  }

  String? _projectIdOf(String title) {
    final String key = title.trim().toLowerCase();
    if (key.isEmpty) return null;
    for (final Project item in projects.all) {
      if (item.title.trim().toLowerCase() == key) return item.id;
    }
    return null;
  }

  String? _taskIdOf(String title) {
    final String key = title.trim().toLowerCase();
    if (key.isEmpty) return null;
    for (final ActionItem item in actions.all) {
      if (item.title.trim().toLowerCase() == key) return item.id;
    }
    return null;
  }

  Map<String, dynamic> _listTimeBlocks(Map<String, dynamic> arguments) {
    final String date = _text(arguments['date']);
    final String dayKey = date.isEmpty
        ? AppDate.dateKey(DateTime.now())
        : date;
    final List<TimeBlock> items = timeBlocks.all
        .where(
          (TimeBlock block) => AppDate.dateKey(block.startAt) == dayKey,
        )
        .toList(growable: false)
      ..sort((TimeBlock a, TimeBlock b) => a.startAt.compareTo(b.startAt));
    return <String, dynamic>{
      'date': dayKey,
      'items': items
          .map(
            (TimeBlock block) => <String, dynamic>{
              'id': block.id,
              'title': block.title,
              'startAt': block.startAt.toIso8601String(),
              'durationMinutes': block.plannedMinutes,
              'isCompleted': block.isCompleted,
              'taskTitle': block.actionItemId == null
                  ? null
                  : actions.byId(block.actionItemId!)?.title,
              'reviewId': block.learningReviewId,
            },
          )
          .toList(growable: false),
    };
  }

  Map<String, dynamic> _listArtifacts(Map<String, dynamic> arguments) {
    final String capabilityTitle = _text(arguments['capabilityTitle']);
    final String projectTitle = _text(arguments['projectTitle']);
    final String? capabilityId = capabilityTitle.isEmpty
        ? null
        : _capabilityIdOf(capabilityTitle);
    final String? projectId = projectTitle.isEmpty
        ? null
        : _projectIdOf(projectTitle);
    final int limit = ((arguments['limit'] as num?)?.toInt() ?? 20).clamp(
      1,
      50,
    );
    final List<Artifact> items = artifacts.all
        .where(
          (Artifact item) =>
              (capabilityId == null || item.capabilityId == capabilityId) &&
              (projectId == null || item.projectId == projectId),
        )
        .take(limit)
        .toList(growable: false);
    return <String, dynamic>{
      'items': items
          .map(
            (Artifact item) => <String, dynamic>{
              'id': item.id,
              'title': item.title,
              'type': item.type.label,
              'capabilityPath': item.capabilityId == null
                  ? null
                  : capabilities.pathLabel(item.capabilityId!),
              'projectTitle': item.projectId == null
                  ? null
                  : projects.byId(item.projectId!)?.title,
              'url': item.url,
              'note': item.note,
            },
          )
          .toList(growable: false),
    };
  }

  Map<String, dynamic> _listLearningPlans(Map<String, dynamic> arguments) {
    final int limit = ((arguments['limit'] as num?)?.toInt() ?? 20).clamp(
      1,
      50,
    );
    return <String, dynamic>{
      'items': learningPlans.all.take(limit).map((LearningPlan plan) {
        return <String, dynamic>{
          'id': plan.id,
          'title': plan.title,
          'status': plan.status.label,
          'scenario': plan.scenario.label,
          'taskTitle': plan.taskId == null
              ? null
              : actions.byId(plan.taskId!)?.title,
          'capabilityPath': plan.capabilityId == null
              ? null
              : capabilities.pathLabel(plan.capabilityId!),
          'phases': plan.phases.length,
        };
      }).toList(growable: false),
    };
  }

  Map<String, dynamic> _listLearningReviews(Map<String, dynamic> arguments) {
    final String taskTitle = _text(arguments['taskTitle']);
    final int limit = ((arguments['limit'] as num?)?.toInt() ?? 20).clamp(
      1,
      50,
    );
    final String? taskId = taskTitle.isEmpty ? null : _taskIdOf(taskTitle);
    final List<LearningReview> items = learningReviews.all
        .where(
          (LearningReview review) =>
              !review.isDone &&
              (taskId == null || review.actionItemId == taskId),
        )
        .toList(growable: false)
      ..sort(
        (LearningReview a, LearningReview b) =>
            a.dueDate.compareTo(b.dueDate),
      );
    return <String, dynamic>{
      'items': items
          .take(limit)
          .map(
            (LearningReview review) => <String, dynamic>{
              'id': review.id,
              'taskTitle': actions.byId(review.actionItemId)?.title,
              'dueDate': AppDate.dateKey(review.dueDate),
              'intervalDays': review.intervalDays,
              'isOverdue': review.isOverdue,
            },
          )
          .toList(growable: false),
    };
  }

  String encodeResult(Object result) => jsonEncode(result);
}
