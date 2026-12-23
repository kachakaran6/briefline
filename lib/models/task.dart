class MinuteTopic {
  final String topic;
  final List<String> points;

  const MinuteTopic({required this.topic, required this.points});

  Map<String, dynamic> toJson() => {
        'topic': topic,
        'points': points,
      };

  factory MinuteTopic.fromJson(Map<String, dynamic> json) {
    return MinuteTopic(
      topic: json['topic'] as String? ?? '',
      points: (json['points'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
    );
  }
}

class DecisionItem {
  final String text;
  final String evidence;
  final bool needsReview;

  const DecisionItem({
    required this.text,
    required this.evidence,
    this.needsReview = false,
  });

  DecisionItem copyWith({
    String? text,
    String? evidence,
    bool? needsReview,
  }) {
    return DecisionItem(
      text: text ?? this.text,
      evidence: evidence ?? this.evidence,
      needsReview: needsReview ?? this.needsReview,
    );
  }

  Map<String, dynamic> toJson() => {
        'text': text,
        'evidence': evidence,
        'needsReview': needsReview,
      };

  factory DecisionItem.fromJson(Map<String, dynamic> json) {
    return DecisionItem(
      text: json['text'] as String? ?? '',
      evidence: json['evidence'] as String? ?? '',
      needsReview: json['needsReview'] as bool? ?? false,
    );
  }
}

class TaskItem {
  final String id;
  final String title;
  final String details;
  final String? owner;
  final String? dueDate;
  final String? dueText;
  final String priority;
  final String evidence;
  final bool isDone;
  final bool needsReview;

  const TaskItem({
    required this.id,
    required this.title,
    required this.details,
    this.owner,
    this.dueDate,
    this.dueText,
    required this.priority,
    required this.evidence,
    this.isDone = false,
    this.needsReview = false,
  });

  TaskItem copyWith({
    String? id,
    String? title,
    String? details,
    String? owner,
    bool clearOwner = false,
    String? dueDate,
    bool clearDueDate = false,
    String? dueText,
    bool clearDueText = false,
    String? priority,
    String? evidence,
    bool? isDone,
    bool? needsReview,
  }) {
    return TaskItem(
      id: id ?? this.id,
      title: title ?? this.title,
      details: details ?? this.details,
      owner: clearOwner ? null : (owner ?? this.owner),
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      dueText: clearDueText ? null : (dueText ?? this.dueText),
      priority: priority ?? this.priority,
      evidence: evidence ?? this.evidence,
      isDone: isDone ?? this.isDone,
      needsReview: needsReview ?? this.needsReview,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'details': details,
        'owner': owner,
        'due_date': dueDate,
        'due_text': dueText,
        'priority': priority,
        'evidence': evidence,
        'isDone': isDone,
        'needsReview': needsReview,
      };

  factory TaskItem.fromJson(Map<String, dynamic> json, {int fallbackIndex = 0}) {
    return TaskItem(
      id: json['id'] as String? ?? 'task_$fallbackIndex',
      title: json['title'] as String? ?? '',
      details: json['details'] as String? ?? '',
      owner: json['owner'] as String?,
      dueDate: json['due_date'] as String?,
      dueText: json['due_text'] as String?,
      priority: json['priority'] as String? ?? 'medium',
      evidence: json['evidence'] as String? ?? '',
      isDone: json['isDone'] as bool? ?? false,
      needsReview: json['needsReview'] as bool? ?? false,
    );
  }
}

class ExtractionResult {
  final String title;
  final String summary;
  final List<MinuteTopic> minutes;
  final List<DecisionItem> decisions;
  final List<TaskItem> tasks;
  final List<String> openQuestions;
  final String? modelUsed;

  const ExtractionResult({
    required this.title,
    required this.summary,
    required this.minutes,
    required this.decisions,
    required this.tasks,
    required this.openQuestions,
    this.modelUsed,
  });

  ExtractionResult copyWith({
    String? title,
    String? summary,
    List<MinuteTopic>? minutes,
    List<DecisionItem>? decisions,
    List<TaskItem>? tasks,
    List<String>? openQuestions,
    String? modelUsed,
  }) {
    return ExtractionResult(
      title: title ?? this.title,
      summary: summary ?? this.summary,
      minutes: minutes ?? this.minutes,
      decisions: decisions ?? this.decisions,
      tasks: tasks ?? this.tasks,
      openQuestions: openQuestions ?? this.openQuestions,
      modelUsed: modelUsed ?? this.modelUsed,
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'summary': summary,
        'minutes': minutes.map((e) => e.toJson()).toList(),
        'decisions': decisions.map((e) => e.toJson()).toList(),
        'tasks': tasks.map((e) => e.toJson()).toList(),
        'open_questions': openQuestions,
        'modelUsed': modelUsed,
      };

  factory ExtractionResult.fromJson(Map<String, dynamic> json) {
    final rawTasks = json['tasks'] as List<dynamic>? ?? const [];
    return ExtractionResult(
      title: json['title'] as String? ?? '',
      summary: json['summary'] as String? ?? '',
      minutes: (json['minutes'] as List<dynamic>? ?? const [])
          .map((e) => MinuteTopic.fromJson(e as Map<String, dynamic>))
          .toList(),
      decisions: (json['decisions'] as List<dynamic>? ?? const [])
          .map((e) => DecisionItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      tasks: [
        for (var i = 0; i < rawTasks.length; i++)
          TaskItem.fromJson(
            rawTasks[i] as Map<String, dynamic>,
            fallbackIndex: i,
          ),
      ],
      openQuestions: (json['open_questions'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      modelUsed: json['modelUsed'] as String?,
    );
  }
}
