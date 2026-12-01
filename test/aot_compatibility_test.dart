import 'dart:io';

import 'package:get_cli/cli_config/cli_config.dart';
import 'package:get_cli/common/utils/pubspec/pubspec_lock.dart';
import 'package:get_cli/common/utils/shell/shel.utils.dart';
import 'package:get_cli/functions/version/check_dev_version.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  group('PubspecLock & version resolution', () {
    test('embedded cliVersion stays in sync with pubspec.yaml', () {
      final pubspecYaml = loadYaml(File('pubspec.yaml').readAsStringSync());
      expect(PubspecLock.cliVersion, equals(pubspecYaml['version'].toString()));
    });

    test('isDevVersion handles file and non-file URIs safely', () {
      expect(isDevVersion(Uri.file('/repo/bin/get.dart')), isTrue);
      expect(
        isDevVersion(Uri.file('/home/user/.local/state/Dart/install/bin/get')),
        isFalse,
      );
      expect(
        isDevVersion(Uri.parse('data:application/dart;charset=utf-8,main(){}')),
        isFalse,
      );
    });

    test('isRunningFromDartVm distinguishes VM from standalone AOT binaries',
        () {
      expect(isRunningFromDartVm('/usr/lib/dart/bin/dart'), isTrue);
      expect(
        isRunningFromDartVm(r'C:\tools\dart-sdk\bin\dart.exe'),
        isTrue,
      );
      expect(isRunningFromDartVm('/usr/lib/dart/bin/dartaotruntime'), isTrue);
      expect(
        isRunningFromDartVm(
          '/home/user/.local/state/Dart/install/app-bundles/get_cli/1.9.1/bundle/bin/get',
        ),
        isFalse,
      );
      expect(
        isRunningFromDartVm(
          r'C:\Users\user\AppData\Local\Dart\install\app-bundles\get_cli\1.9.1\bundle\bin\get.exe',
        ),
        isFalse,
      );
    });

    test('getVersionCli returns embedded cliVersion for standalone AOT binary',
        () async {
      final version = await PubspecLock.getVersionCli(
        disableLog: true,
        scriptUri: Uri.file('/home/user/.local/state/Dart/install/bin/get'),
        resolvedExecutable:
            '/home/user/.local/state/Dart/install/app-bundles/get_cli/1.9.1/bundle/bin/get',
      );
      expect(version, equals(PubspecLock.cliVersion));
    });

    test('getVersionCli reads pubspec.lock when activated via pub global',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('get_cli_pub_test');
      addTearDown(() => tempDir.delete(recursive: true));

      final binDir = Directory(p.join(tempDir.path, 'bin'))..createSync();
      File(p.join(tempDir.path, 'pubspec.lock')).writeAsStringSync('''
packages:
  get_cli:
    dependency: "direct main"
    source: hosted
    version: "1.8.4"
''');

      final version = await PubspecLock.getVersionCli(
        disableLog: true,
        scriptUri: Uri.file(p.join(binDir.path, 'get.dart.snapshot')),
        resolvedExecutable: '/usr/lib/dart/bin/dart',
      );
      expect(version, equals('1.8.4'));
    });

    test('getVersionCli returns null for local bin/get.dart development runs',
        () async {
      final version = await PubspecLock.getVersionCli(
        disableLog: true,
        scriptUri: Uri.file('/repo/bin/get.dart'),
        resolvedExecutable: '/usr/lib/dart/bin/dart',
      );
      expect(version, isNull);
    });

    test('getVersionCli falls back to cliVersion on data: script URI',
        () async {
      final version = await PubspecLock.getVersionCli(
        disableLog: true,
        scriptUri: Uri.parse('data:application/dart;charset=utf-8,main(){}'),
        resolvedExecutable: '/usr/lib/dart/bin/dart',
      );
      expect(version, equals(PubspecLock.cliVersion));
    });
  });

  group('CliConfig', () {
    test('resolves XDG_CONFIG_HOME and HOME on POSIX', () {
      expect(
        CliConfig.resolveConfigPath(
          environment: {
            'XDG_CONFIG_HOME': '/custom/xdg',
            'HOME': '/home/alice',
          },
          isWindows: false,
        ),
        equals('/custom/xdg/get_cli/.get_cli.yaml'),
      );

      expect(
        CliConfig.resolveConfigPath(
          environment: {'HOME': '/home/alice'},
          isWindows: false,
        ),
        equals('/home/alice/.config/get_cli/.get_cli.yaml'),
      );
    });

    test('resolves APPDATA, LOCALAPPDATA, and USERPROFILE on Windows', () {
      expect(
        CliConfig.resolveConfigPath(
          environment: {
            'APPDATA': r'C:\Users\Alice\AppData\Roaming',
            'USERPROFILE': r'C:\Users\Alice',
          },
          isWindows: true,
        ),
        equals(r'C:\Users\Alice\AppData\Roaming\get_cli\.get_cli.yaml'),
      );

      expect(
        CliConfig.resolveConfigPath(
          environment: {'LOCALAPPDATA': r'C:\Users\Alice\AppData\Local'},
          isWindows: true,
        ),
        equals(r'C:\Users\Alice\AppData\Local\get_cli\.get_cli.yaml'),
      );

      expect(
        CliConfig.resolveConfigPath(
          environment: {'USERPROFILE': r'C:\Users\Alice'},
          isWindows: true,
        ),
        equals(r'C:\Users\Alice\.config\get_cli\.get_cli.yaml'),
      );
    });

    test('falls back to tempPath when user environment variables are absent',
        () {
      expect(
        CliConfig.resolveConfigPath(
          environment: const {},
          isWindows: false,
          tempPath: '/tmp',
        ),
        equals('/tmp/get_cli/.get_cli.yaml'),
      );
    });

    test('persists and reads daily update check timestamp safely', () async {
      final tempDir =
          await Directory.systemTemp.createTemp('get_cli_config_test');
      addTearDown(() => tempDir.delete(recursive: true));

      final configFile = CliConfig.getFileConfig(
        environment: {'XDG_CONFIG_HOME': tempDir.path},
        isWindows: false,
      );
      expect(
        configFile.path,
        equals(p.join(tempDir.path, 'get_cli', '.get_cli.yaml')),
      );
      expect(CliConfig.updateIsCheckingToday(configFile: configFile), isFalse);

      CliConfig.setUpdateCheckToday(configFile: configFile);
      expect(CliConfig.updateIsCheckingToday(configFile: configFile), isTrue);

      // Overwriting again keeps a single valid entry.
      CliConfig.setUpdateCheckToday(configFile: configFile);
      expect(CliConfig.updateIsCheckingToday(configFile: configFile), isTrue);
      final lines = configFile
          .readAsLinesSync()
          .where((l) => l.startsWith('last_update_check:'))
          .toList();
      expect(lines, hasLength(1));
    });
  });

  group('ShellUtils.resolveUpdateCommand', () {
    test('uses dart install for standalone AOT binaries', () {
      const aotExe =
          '/home/user/.local/state/Dart/install/app-bundles/get_cli/1.9.1/bundle/bin/get';
      final script = Uri.file('/home/user/.local/state/Dart/install/bin/get');

      final hosted = ShellUtils.resolveUpdateCommand(
        isGit: false,
        scriptUri: script,
        resolvedExecutable: aotExe,
      );
      expect(hosted.executable, equals('dart'));
      expect(hosted.arguments, equals(['install', 'get_cli']));

      final git = ShellUtils.resolveUpdateCommand(
        isGit: true,
        scriptUri: script,
        resolvedExecutable: aotExe,
      );
      expect(git.executable, equals('dart'));
      expect(
        git.arguments,
        equals([
          'install',
          'get_cli@{git: {url: https://github.com/jonataslaw/get_cli/}}',
        ]),
      );
    });

    test('uses flutter pub global activate when running on Flutter Dart SDK',
        () {
      const flutterDart = '/opt/flutter/bin/cache/dart-sdk/bin/dart';
      final script = Uri.file(
        '/home/user/.pub-cache/global_packages/get_cli/bin/get.dart.snapshot',
      );

      final hosted = ShellUtils.resolveUpdateCommand(
        isGit: false,
        scriptUri: script,
        resolvedExecutable: flutterDart,
      );
      expect(hosted.executable, equals('flutter'));
      expect(
        hosted.arguments,
        equals(['pub', 'global', 'activate', 'get_cli']),
      );

      final git = ShellUtils.resolveUpdateCommand(
        isGit: true,
        scriptUri: script,
        resolvedExecutable: flutterDart,
      );
      expect(git.executable, equals('flutter'));
      expect(
        git.arguments,
        equals([
          'pub',
          'global',
          'activate',
          '-sgit',
          'https://github.com/jonataslaw/get_cli/',
        ]),
      );
    });

    test('uses dart pub global activate when running on standalone Dart SDK',
        () {
      const dartVm = '/usr/lib/dart/bin/dart';
      final script = Uri.file(
        '/home/user/.pub-cache/global_packages/get_cli/bin/get.dart.snapshot',
      );

      final hosted = ShellUtils.resolveUpdateCommand(
        isGit: false,
        scriptUri: script,
        resolvedExecutable: dartVm,
      );
      expect(hosted.executable, equals('dart'));
      expect(
        hosted.arguments,
        equals(['pub', 'global', 'activate', 'get_cli']),
      );

      final git = ShellUtils.resolveUpdateCommand(
        isGit: true,
        scriptUri: script,
        resolvedExecutable: dartVm,
      );
      expect(git.executable, equals('dart'));
      expect(
        git.arguments,
        equals([
          'pub',
          'global',
          'activate',
          '-sgit',
          'https://github.com/jonataslaw/get_cli/',
        ]),
      );
    });
  });
}
