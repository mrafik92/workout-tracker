import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Images and GIFs the athlete attaches to exercises (schema v29
/// `exercises.media_file`). Files live in the app documents' exercise_media/
/// folder; the database stores only the file name, so the folder can move
/// with the app's sandbox. Files are device-local and are not synced.
class ExerciseMediaStore {
  ExerciseMediaStore(this.directory);

  /// The exercise_media/ folder.
  final Directory directory;

  static const folderName = 'exercise_media';

  /// Extensions accepted from the picker; anything else is stored as .img.
  static const _known = {'.gif', '.png', '.jpg', '.jpeg', '.webp'};

  /// The store in the app documents folder, creating it when missing.
  static Future<ExerciseMediaStore> open() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, folderName));
    if (!dir.existsSync()) await dir.create(recursive: true);
    return ExerciseMediaStore(dir);
  }

  File fileFor(String name) => File(p.join(directory.path, p.basename(name)));

  /// Copies [source] into the store under a new name for [exerciseSyncId]
  /// and returns that name. A new name per import means an image widget
  /// never shows a cached copy of the previous file.
  Future<String> import(String source, String exerciseSyncId) async {
    var ext = p.extension(source).toLowerCase();
    if (!_known.contains(ext)) ext = '.img';
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final name = '$exerciseSyncId-$stamp$ext';
    if (!directory.existsSync()) await directory.create(recursive: true);
    await File(source).copy(fileFor(name).path);
    return name;
  }

  /// Removes [name] from the store. Missing files are ignored.
  Future<void> delete(String? name) async {
    if (name == null) return;
    final f = fileFor(name);
    if (f.existsSync()) await f.delete();
  }
}
