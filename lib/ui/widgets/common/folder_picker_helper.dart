import 'package:looper_player/core/motion/app_routes.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:looper_player/features/library/data/scanner/scanner.dart';
import 'package:looper_player/features/library/data/services/ios_music_import_service.dart';
import 'package:looper_player/features/library/data/services/saf_folder_service.dart';
import 'package:looper_player/features/library/presentation/providers/library/library_notifier.dart';
import 'package:looper_player/l10n/app_localizations.dart';
import 'package:looper_player/core/utils/l10n.dart';

class FolderPickerHelper {
  /// Reports what scanning a newly-added folder actually found - shared by
  /// the native picker and the manual-path dialog, since both call
  /// scanLibrary() the same way. The failure case (0 songs) already had a
  /// SnackBar; success silently had none at all, leaving the user to
  /// notice the new songs on their own by scrolling the library.
  static void _showScanResultSnackBar(BuildContext context, int count) {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    if (count == 0) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.noSupportedSongsFoundFolder),
          duration: const Duration(seconds: 3),
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar曝光: null,
      );
    }
  }
}
