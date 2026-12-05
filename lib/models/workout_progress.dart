/// A workout that was started but not finished, saved so it can be resumed
/// after the app is closed or killed (#45).
///
/// Stored as JSON by `WorkoutProgressStore`. The format must stay readable
/// by later versions: add fields, never rename or remove one. Old blobs
/// without a `v` field are version 1.
class WorkoutProgress {
  /// The format version written by this build.
  ///
  /// - 1: [sets] keyed by exercise id.
  /// - 2: [sets] keyed by the slot's template-exercise id (#41), so the same
  ///   exercise twice in one workout keeps separate sets. The optional
  ///   [stage] / [stageEndsAtMs] fields came later without a bump: readers
  ///   that don't know them ignore them, and their absence means Lift. So
  ///   did [startedAtMs]: its absence means the start is unknown.
  static const int currentVersion = 2;

  /// The format version this blob was decoded from.
  final int version;
  final int itemIdx;
  final int setIdx;
  final int circuitExIdx;

  /// Logged values per slot, in set order. The key is a template-exercise id
  /// from version 2 on, an exercise id in version 1 (see [currentVersion]).
  final Map<int, List<SavedSet>> sets;

  /// Per-item skip state, in session order.
  final List<SavedItem> items;

  /// When the progress was saved, in ms since epoch (local clock).
  final int? savedAtMs;

  /// The session-loop stage that was showing (`SessionStage.name`, e.g.
  /// `rest` or `setUp`), and when its timer ends in ms since epoch. Both are
  /// optional: blobs written before the loop have neither, and a stage
  /// without a timer is saved without an end. On resume a stage that is
  /// missing, has no end, or has already ended means Lift (see
  /// `ActiveSessionController.resumeStage`).
  final String? stage;
  final int? stageEndsAtMs;

  /// When the workout was started (Start on the Ready stage), in ms since
  /// epoch (local clock), so the elapsed time survives a resume. Optional:
  /// blobs written before it have none, and the clock then counts from the
  /// resume.
  final int? startedAtMs;

  const WorkoutProgress({
    this.version = currentVersion,
    required this.itemIdx,
    required this.setIdx,
    required this.circuitExIdx,
    required this.sets,
    required this.items,
    this.savedAtMs,
    this.stage,
    this.stageEndsAtMs,
    this.startedAtMs,
  });

  Map<String, dynamic> toJson() => {
        'v': currentVersion,
        'itemIdx': itemIdx,
        'setIdx': setIdx,
        'circuitExIdx': circuitExIdx,
        'sets': {
          for (final e in sets.entries)
            '${e.key}': [for (final s in e.value) s.toJson()],
        },
        'items': [for (final i in items) i.toJson()],
        if (savedAtMs != null) 'savedAt': savedAtMs,
        if (stage != null) 'stage': stage,
        if (stageEndsAtMs != null) 'stageEndsAt': stageEndsAtMs,
        if (startedAtMs != null) 'startedAt': startedAtMs,
      };

  /// Decodes [json]. Throws [FormatException] when it isn't a progress blob.
  factory WorkoutProgress.fromJson(Map<String, dynamic> json) {
    try {
      final sets = <int, List<SavedSet>>{};
      final rawSets = json['sets'] as Map<String, dynamic>? ?? const {};
      for (final e in rawSets.entries) {
        sets[int.parse(e.key)] = [
          for (final s in e.value as List)
            SavedSet.fromJson(s as Map<String, dynamic>),
        ];
      }
      return WorkoutProgress(
        version: (json['v'] as num?)?.toInt() ?? 1,
        itemIdx: (json['itemIdx'] as num?)?.toInt() ?? 0,
        setIdx: (json['setIdx'] as num?)?.toInt() ?? 0,
        circuitExIdx: (json['circuitExIdx'] as num?)?.toInt() ?? 0,
        sets: sets,
        items: [
          for (final i in json['items'] as List? ?? const [])
            SavedItem.fromJson(i as Map<String, dynamic>),
        ],
        savedAtMs: (json['savedAt'] as num?)?.toInt(),
        stage: json['stage'] as String?,
        stageEndsAtMs: (json['stageEndsAt'] as num?)?.toInt(),
        startedAtMs: (json['startedAt'] as num?)?.toInt(),
      );
    } on FormatException {
      rethrow;
    } catch (e) {
      throw FormatException('Not a saved workout: $e');
    }
  }
}

/// One logged set: weight in kg, reps, seconds for timed exercises, and the
/// RIR the user picked (null when not recorded).
class SavedSet {
  final double weightKg;
  final int reps;
  final int durationSeconds;
  final double? rir;

  const SavedSet({
    required this.weightKg,
    required this.reps,
    this.durationSeconds = 0,
    this.rir,
  });

  Map<String, dynamic> toJson() => {
        'w': weightKg,
        'r': reps,
        'd': durationSeconds,
        // Added for #39; older blobs have no `i` and resume with no RIR.
        if (rir != null) 'i': rir,
      };

  factory SavedSet.fromJson(Map<String, dynamic> json) => SavedSet(
        weightKg: (json['w'] as num?)?.toDouble() ?? 0,
        reps: (json['r'] as num?)?.toInt() ?? 0,
        durationSeconds: (json['d'] as num?)?.toInt() ?? 0,
        rir: (json['i'] as num?)?.toDouble(),
      );
}

/// Skip state of one session item (a standalone exercise or a circuit).
class SavedItem {
  /// `standalone` or `circuit`.
  final String type;
  final int? exerciseId;
  final int? groupId;
  final bool isAdHoc;
  final bool skipped;
  final List<int> skippedSets;

  /// The item's slots in order (one for a standalone exercise, one per
  /// exercise in a circuit): which exercise each slot's sets belong to.
  /// Written from version 2 on; empty in older blobs.
  final List<SavedSlot> slots;

  const SavedItem({
    required this.type,
    this.exerciseId,
    this.groupId,
    this.isAdHoc = false,
    this.skipped = false,
    this.skippedSets = const [],
    this.slots = const [],
  });

  const SavedItem.standalone({
    required int this.exerciseId,
    this.isAdHoc = false,
    this.skipped = false,
    this.skippedSets = const [],
    this.slots = const [],
  })  : type = 'standalone',
        groupId = null;

  const SavedItem.circuit({
    required int this.groupId,
    this.skipped = false,
    this.slots = const [],
  })  : type = 'circuit',
        exerciseId = null,
        isAdHoc = false,
        skippedSets = const [];

  Map<String, dynamic> toJson() => {
        'type': type,
        if (type == 'circuit') 'groupId': groupId,
        if (type != 'circuit') ...{
          'exerciseId': exerciseId,
          'isAdHoc': isAdHoc,
        },
        'skipped': skipped,
        if (type != 'circuit') 'skippedSets': skippedSets,
        if (slots.isNotEmpty) 'slots': [for (final s in slots) s.toJson()],
      };

  factory SavedItem.fromJson(Map<String, dynamic> json) => SavedItem(
        type: json['type'] as String? ?? 'standalone',
        exerciseId: (json['exerciseId'] as num?)?.toInt(),
        groupId: (json['groupId'] as num?)?.toInt(),
        isAdHoc: json['isAdHoc'] as bool? ?? false,
        skipped: json['skipped'] as bool? ?? false,
        skippedSets: [
          for (final i in json['skippedSets'] as List? ?? const [])
            (i as num).toInt(),
        ],
        slots: [
          for (final s in json['slots'] as List? ?? const [])
            SavedSlot.fromJson(s as Map<String, dynamic>),
        ],
      );
}

/// One card slot: the template-exercise id its sets are saved under, and the
/// exercise it held.
class SavedSlot {
  final int templateExerciseId;
  final int exerciseId;

  const SavedSlot({required this.templateExerciseId, required this.exerciseId});

  Map<String, dynamic> toJson() => {'t': templateExerciseId, 'e': exerciseId};

  factory SavedSlot.fromJson(Map<String, dynamic> json) => SavedSlot(
        templateExerciseId: (json['t'] as num).toInt(),
        exerciseId: (json['e'] as num).toInt(),
      );
}
