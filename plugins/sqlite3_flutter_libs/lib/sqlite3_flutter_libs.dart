import 'dart:ffi';
import 'dart:io';

import 'package:flutter/services.dart';

const _platform = MethodChannel('sqlite3_flutter_libs');

/// Workaround to open sqlite3 on old Android versions (6.0.1).
Future<void> applyWorkaroundToOpenSqlite3OnOldAndroidVersions() async {
  if (!Platform.isAndroid) return;

  try {
    DynamicLibrary.open('libsqlite3.so');
  } on Object {
    await _platform.invokeMethod<void>('doesnt_matter');
    DynamicLibrary.open('libsqlite3.so');
  }
}
