import 'dart:io';

import 'package:path/path.dart';

bool isDevVersion([Uri? scriptUri]) {
  final script = scriptUri ?? Platform.script;
  if (script.scheme != 'file') return false;
  return basename(script.toFilePath()) == 'get.dart';
}

bool isRunningFromDartVm([String? resolvedExecutable]) {
  final raw = resolvedExecutable ?? Platform.resolvedExecutable;
  final context = Context(
    style: raw.contains('\\') ? Style.windows : Style.posix,
  );
  final exe = context.basenameWithoutExtension(raw).toLowerCase();
  return exe == 'dart' || exe == 'dartaotruntime';
}
