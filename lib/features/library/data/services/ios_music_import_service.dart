import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The result of an iOS import: either the user closed the picker, or
/// [count] audio files now sit in [folderPath] (which is what gets scanned).
class IosImportOutcome {
  const IosImportOutcome.cancelled()
    : cancelled = true,
      folderPath = '',
      count = 0;

  const IosImportOutcome.imported({
    required this.folderPath,
    required this.count,
  }) : cancelled = false;

  final bool cancelled;
  final String folderPath;
  final int count;
}

/// iOS has no shared, always-readable filesystem to point a library scan at.
///
/// A folder handed back by the Files app is a *security-scoped* URL:
/// file_picker returns its raw path, but it never calls
/// startAccessingSecurityScopedResource(), and dart:io does not read through
/// NSFileCoordinator the way a native app would. The path looks completely
/// normal, yet every listing inside it is denied the moment the picker
/// closes - which is why "Add Folder" on iOS used to come back with zero
/// songs instead of the folder's music.
///
/// So on iOS music is imported instead of referenced: the picked files are
/// copied into the app's own Documents/Music, which is always readable,
/// survives restarts, and is visible in the Files app (UIFileSharingEnabled +
/// LSSupportsOpeningDocumentsInPlace in Info.plist) so a whole folder can
/// also simply be dropped in there from a Mac or from Files.
class IosMusicImportService {
  static const String musicFolderName = 'Music';

  /// The app's Documents directory - the container the Files app exposes as
  /// "On My iPhone > Looper".
  static Future<Directory> documentsDirectory() async {
    final docs = await getApplicationDocumentsDirectory();
    if (!docs.existsSync()) {
      await docs.create(recursive: true);
    }
    return docs;
  }

  /// Documents/Music, created on demand: where imports are copied to.
  static Future<Directory> musicDirectory() async {
    final docs = await documentsDirectory();
    final dir = Directory(p.join(docs.path, musicFolderName));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// Whether dart:io can actually *read* [path].
  ///
  /// existsSync() alone is not enough: stat() can succeed on a security-scoped
  /// URL while reading its directory entries fails, which is exactly the case
  /// this has to catch. Listing one level is the cheapest honest test.
  static bool isReadable(String path) {
    try {
      final dir = Directory(path);
      if (!dir.existsSync()) return false;
      dir.listSync(followLinks: false);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Opens the Files picker for audio files and copies the selection into
  /// Documents/Music.
  ///
  /// Deliberately unfiltered rather than an extension list: iOS filters the
  /// picker by UTType, and several formats Looper supports (.ape, .wv, .dsf,
  /// ...) have no registered type, so those files would be greyed out and
  /// unselectable. Filtering happens here instead, by extension.
  static Future<IosImportOutcome> importAudioFiles({
    required List<String> extensions,
  }) async {
    List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles();
    } catch (e) {
      debugPrint('iOS file import failed: $e');
      return const IosImportOutcome.cancelled();
    }
    if (picked.isEmpty) {
      return const IosImportOutcome.cancelled();
    }

    final target = await musicDirectory();
    final audio = picked
        .map((f) => f.path)
        .whereType<String>()
        .where((path) => extensions.contains(p.extension(path).toLowerCase()))
        .toList();

    final copied = await copyInto(target, audio);
    return IosImportOutcome.imported(folderPath: target.path, count: copied);
  }

  /// Copies [sources] into [target]. Existing files with the same name are
  /// replaced only when they really are the same track re-imported; a
  /// different file that merely shares a name (two albums' "01 Intro.mp3")
  /// gets a " (2)" suffix instead of overwriting the first one.
  static Future<int> copyInto(
    Directory target,
    Iterable<String> sources,
  ) async {
    var copied = 0;
    for (final source in sources) {
      try {
        final file = File(source);
        if (!file.existsSync()) continue;
        if (p.dirname(source) == target.path) {
          copied++; // Already in the library folder.
          continue;
        }
        final destination = _freeDestination(target, source, file.lengthSync());
        await file.copy(destination);
        copied++;
      } catch (e) {
        debugPrint('iOS import: could not copy $source: $e');
      }
    }
    return copied;
  }

  static String _freeDestination(Directory target, String source, int length) {
    final name = p.basename(source);
    final ext = p.extension(name);
    final stem = ext.isEmpty ? name : name.substring(0, name.length - ext.length);

    var candidate = p.join(target.path, name);
    var n = 2;
    while (true) {
      final existing = File(candidate);
      if (!existing.existsSync()) return candidate;
      // Same name, same size: the same track, so replacing it is what
      // re-importing an album should do.
      try {
        if (existing.lengthSync() == length) return candidate;
      } catch (_) {
        return candidate;
      }
      candidate = p.join(target.path, '$stem ($n)$ext');
      n++;
    }
  }
}
