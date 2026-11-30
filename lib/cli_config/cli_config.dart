import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart';

class CliConfig {
  static final DateFormat _formatter = DateFormat('yyyy-MM-dd');

  static String resolveConfigPath({
    Map<String, String>? environment,
    bool? isWindows,
    String? tempPath,
  }) {
    final env = environment ?? Platform.environment;
    final windows = isWindows ?? Platform.isWindows;
    final context = Context(style: windows ? Style.windows : Style.posix);

    if (windows) {
      final appData = env['APPDATA'];
      if (appData != null && appData.isNotEmpty) {
        return context.join(appData, 'get_cli', '.get_cli.yaml');
      }
      final localAppData = env['LOCALAPPDATA'];
      if (localAppData != null && localAppData.isNotEmpty) {
        return context.join(localAppData, 'get_cli', '.get_cli.yaml');
      }
      final userProfile = env['USERPROFILE'];
      if (userProfile != null && userProfile.isNotEmpty) {
        return context.join(
          userProfile,
          '.config',
          'get_cli',
          '.get_cli.yaml',
        );
      }
    } else {
      final xdgConfigHome = env['XDG_CONFIG_HOME'];
      if (xdgConfigHome != null && xdgConfigHome.isNotEmpty) {
        return context.join(xdgConfigHome, 'get_cli', '.get_cli.yaml');
      }
      final home = env['HOME'];
      if (home != null && home.isNotEmpty) {
        return context.join(home, '.config', 'get_cli', '.get_cli.yaml');
      }
    }

    return context.join(
      tempPath ?? Directory.systemTemp.path,
      'get_cli',
      '.get_cli.yaml',
    );
  }

  static File getFileConfig({
    Map<String, String>? environment,
    bool? isWindows,
  }) {
    final path = resolveConfigPath(
      environment: environment,
      isWindows: isWindows,
    );
    final configFile = File(path);
    if (!configFile.existsSync()) {
      configFile.createSync(recursive: true);
    }
    return configFile;
  }

  static void setUpdateCheckToday({File? configFile}) {
    try {
      final now = DateTime.now();
      final formatted = _formatter.format(now);
      final file = configFile ?? getFileConfig();
      final lines = file.readAsLinesSync();
      final lastUpdateIndex = lines.indexWhere(
        (element) => element.startsWith('last_update_check:'),
      );
      if (lastUpdateIndex != -1) {
        lines.removeAt(lastUpdateIndex);
      }

      lines.add('last_update_check: $formatted');
      file.writeAsStringSync(lines.join('\n'));
    } on FileSystemException catch (_) {
      // Ignore config write failures in read-only environments.
    }
  }

  static bool updateIsCheckingToday({File? configFile}) {
    try {
      final file = configFile ?? getFileConfig();
      final lines = file.readAsLinesSync();
      final lastUpdateIndex = lines.indexWhere(
        (element) => element.startsWith('last_update_check:'),
      );
      if (lines.isEmpty || lastUpdateIndex == -1) {
        return false;
      }
      final dateLatsUpdate = lines[lastUpdateIndex].split(':').last.trim();
      final now = _formatter.parse(_formatter.format(DateTime.now()));

      return _formatter.parse(dateLatsUpdate) == now;
    } on FileSystemException catch (_) {
      return false;
    } on FormatException catch (_) {
      return false;
    }
  }
}
