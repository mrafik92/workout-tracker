/// A workout that was started but not finished, saved so it can be resumed
/// after the app is closed or killed (#45).
///
/// Stored as JSON by `WorkoutProgressStore`. The format must stay readable
/// by later versions: add fields, never rename or remove one. Old blobs
/// without a `v` field are version 1.
class WorkoutProgress {
  /// The format version written by this build.
  static const int currentVersion = 1;

  /// The format version this blob was decoded from.
  final int version;
  final int itemIdx;
  final int setIdx;
  final int circuitExIdx;

  /// Logged values per exercise id, in set order.
  final Map<int, List<SavedSet>> sets;

  /// Per-item skip state, in session order.
  final List<SavedItem> items;

  /// When the progress was saved, in ms since epoch (local clock).
  final int? savedAtMs;

  const WorkoutProgress({
    this.version = currentVersion,
    required this.itemIdx,
    required this.setIdx,
    required this.circuitExIdx,
    required this.sets,
    required this.items,
    this.savedAtMs,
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

  const SavedItem({
    required this.type,
    this.exerciseId,
    this.groupId,
    this.isAdHoc = false,
    this.skipped = false,
    this.skippedSets = const [],
  });

  const SavedItem.standalone({
    required int this.exerciseId,
    this.isAdHoc = false,
    this.skipped = false,
    this.skippedSets = const [],
  })  : type = 'standalone',
        groupId = null;

  const SavedItem.circuit({required int this.groupId, this.skipped = false})
      : type = 'circuit',
        exerciseId = null,
        isAdHoc = false,
        skippedSets = const [];

  Map<String, dynamic> toJson() => type == 'circuit'
      ? {'type': type, 'groupId': groupId, 'skipped': skipped}
      : {
          'type': type,
          'exerciseId': exerciseId,
          'isAdHoc': isAdHoc,
          'skipped': skipped,
          'skippedSets': skippedSets,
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
      );
}
