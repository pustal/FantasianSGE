/// Regression tests for the file dialogs.
///
/// On macOS, file_picker refused every dialog of the (unsandboxed) app with
/// an entitlement error, and because nothing caught it the buttons looked
/// dead. These tests make the plugin fail the same way and check the failure
/// now reaches the player.
library;

import 'package:fantasian_sge/src/core/save_exception.dart';
import 'package:fantasian_sge/src/ui/controllers/extract_controller.dart';
import 'package:fantasian_sge/src/ui/services/file_dialogs.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A plugin stand-in whose open dialog fails like the macOS entitlement check.
class _RefusingPicker extends FilePickerPlatform {
  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    void Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => throw PlatformException(
    code: 'ENTITLEMENT_NOT_FOUND',
    message: 'Either the Read-Only or Read-Write entitlement is required for this action.',
  );
}

void main() {
  late FilePickerPlatform original;
  setUp(() => original = FilePickerPlatform.instance);
  tearDown(() => FilePickerPlatform.instance = original);

  test('a plugin failure becomes a SaveException with the plugin\'s reason', () async {
    FilePickerPlatform.instance = _RefusingPicker();
    await expectLater(
      const FileDialogs().pickFiles(title: 'test'),
      throwsA(
        isA<SaveException>()
            .having((SaveException e) => e.message, 'message', contains('ENTITLEMENT_NOT_FOUND'))
            .having((SaveException e) => e.hint, 'hint', contains('entitlement')),
      ),
    );
  });

  test('a failing dialog is shown in the banner instead of vanishing', () async {
    FilePickerPlatform.instance = _RefusingPicker();
    final ExtractController controller = ExtractController();
    addTearDown(controller.dispose);

    final List<String>? paths = await controller.guardDialog<List<String>>(
      () => const FileDialogs().pickFiles(title: 'test'),
    );
    expect(paths, isNull);
    expect(controller.error, isA<SaveException>());
    expect(controller.busy, isFalse);
  });
}
