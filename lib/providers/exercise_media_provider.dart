import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/exercise_media_store.dart';

/// Where attached exercise pictures live (schema v30). Tests override it
/// with a store in a temp folder.
final exerciseMediaStoreProvider = FutureProvider<ExerciseMediaStore>(
  (ref) => ExerciseMediaStore.open(),
);
