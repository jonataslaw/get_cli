import 'dart:io';

import 'package:process_run/shell_run.dart';

import '../../../core/generator.dart';
import '../../../core/internationalization.dart';
import '../../../core/locales.g.dart';
import '../../../functions/version/check_dev_version.dart';
import '../logger/log_utils.dart';
import '../pub_dev/pub_dev_api.dart';
import '../pubspec/pubspec_lock.dart';

class ShellUtils {
  static const String _gitRepoUrl = 'https://github.com/jonataslaw/get_cli/';

  static Future<void> pubGet() async {
    LogService.info('Running `flutter pub get` …');
    await run('dart pub get', verbose: true);
  }

  static Future<void> addPackage(String package) async {
    LogService.info('Adding package $package …');
    await run('dart pub add $package', verbose: true);
  }

  static Future<void> removePackage(String package) async {
    LogService.info('Removing package $package …');
    await run('dart pub remove $package', verbose: true);
  }

  static Future<void> flutterCreate(
    String path,
    String? org,
    String iosLang,
    String androidLang,
  ) async {
    LogService.info('Running `flutter create $path` …');

    // Note: -i and -a flags are only supported for --template=plugin
    // For regular Flutter projects, Flutter uses Swift/Kotlin by default
    await run(
      'flutter create --no-pub --org $org "$path"',
      verbose: true,
    );
  }

  static ({String executable, List<String> arguments}) resolveUpdateCommand({
    required bool isGit,
    Uri? scriptUri,
    String? resolvedExecutable,
  }) {
    final resolved = resolvedExecutable ?? Platform.resolvedExecutable;
    final script = scriptUri ?? Platform.script;
    if (!isRunningFromDartVm(resolved)) {
      return (
        executable: 'dart',
        arguments: [
          'install',
          if (isGit) 'get_cli@{git: {url: $_gitRepoUrl}}' else 'get_cli',
        ],
      );
    }

    final scriptPath = script.scheme == 'file' ? script.path : '';
    final usesFlutter = resolved.toLowerCase().contains('flutter') ||
        scriptPath.toLowerCase().contains('flutter');
    final executable = usesFlutter ? 'flutter' : 'dart';
    return (
      executable: executable,
      arguments: [
        'pub',
        'global',
        'activate',
        if (isGit) ...['-sgit', _gitRepoUrl] else 'get_cli',
      ],
    );
  }

  static Future<void> update(
      [bool isGit = false, bool forceUpdate = false]) async {
    isGit = GetCli.arguments.contains('--git');
    forceUpdate = GetCli.arguments.contains('-f');
    if (!isGit && !forceUpdate) {
      var versionInPubDev =
          await PubDevApi.getLatestVersionFromPackage('get_cli');

      var versionInstalled = await PubspecLock.getVersionCli(disableLog: true);

      if (versionInstalled == versionInPubDev) {
        return LogService.info(
            Translation(LocaleKeys.info_cli_last_version_already_installed.tr)
                .toString());
      }
    }

    LogService.info('Upgrading get_cli …');

    try {
      final command = resolveUpdateCommand(isGit: isGit);
      await Shell(verbose: true).runExecutableArguments(
        command.executable,
        command.arguments,
      );
      return LogService.success(LocaleKeys.sucess_update_cli.tr);
    } on Exception catch (err) {
      LogService.info(err.toString());
      return LogService.error(LocaleKeys.error_update_cli.tr);
    }
  }
}
