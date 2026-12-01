import 'dart:io';

import 'package:path/path.dart';
import 'package:yaml/yaml.dart';

import '../../../functions/version/check_dev_version.dart';
import '../logger/log_utils.dart';

class PubspecLock {
  static const String cliVersion = '1.9.1';

  static Future<String?> getVersionCli({
    bool disableLog = false,
    Uri? scriptUri,
    String? resolvedExecutable,
  }) async {
    try {
      final script = scriptUri ?? Platform.script;
      final fromDartVm = isRunningFromDartVm(resolvedExecutable);
      if (fromDartVm && isDevVersion(script)) {
        if (!disableLog) {
          LogService.info('Development version');
        }
        return null;
      }
      if (fromDartVm && script.scheme == 'file') {
        final scriptFile = script.toFilePath();
        final pathToPubLock = join(dirname(scriptFile), '../pubspec.lock');
        final file = File(pathToPubLock);
        if (await file.exists()) {
          final text = loadYaml(await file.readAsString());
          if (text is Map && text['packages'] is Map) {
            final packageEntry = text['packages']['get_cli'];
            if (packageEntry is Map && packageEntry['version'] != null) {
              return packageEntry['version'].toString();
            }
          }
        }
      }
      return cliVersion;
    } on Exception catch (_) {
      return cliVersion;
    }
  }
}
