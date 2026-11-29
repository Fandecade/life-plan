import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../database/repositories.dart';
import '../models/models.dart';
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
  });

  final AiContextBuilder context;
  final ActionItemRepository actions;
  final VisionRepository visions;
  final CapabilityRepository capabilities;
  final ProjectRepository projects;
  final FoggHabitRepository habits;
  final ReviewLogRepository reviewLogs;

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
          'capabilityTitle': <String, dynamic>{'type': 'string'},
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
          'capabilityTitle': <String, dynamic>{'type': 'string'},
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
          'capabilityTitle': <String, dynamic>{'type': 'string'},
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
          'capabilityTitle': <String, dynamic>{'type': 'string'},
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
          'capabilityTitle': <String, dynamic>{'type': 'string'},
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
          'capabilityTitle': <String, dynamic>{'type': 'string'},
          'taskTitle': <String, dynamic>{'type': 'string'},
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

  String encodeResult(Object result) => jsonEncode(result);
}
