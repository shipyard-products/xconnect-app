import 'dart:ffi';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:xconnect/services/sqlite_node_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory support;

  setUp(() async {
    SqliteNodeStore.resetForTesting();
    support = await Directory.systemTemp.createTemp('xconnect-sqlite-test-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => support.path,
    );
  });

  tearDown(() async {
    SqliteNodeStore.resetForTesting();
    await support.delete(recursive: true);
  });

  test(
      'migrates legacy vpn_nodes table with nullable routing_pool and pricing_group',
      () async {
    if (Platform.isLinux) {
      open.overrideFor(
        OperatingSystem.linux,
        () => DynamicLibrary.open('libsqlite3.so.0'),
      );
    }
    // Create a legacy DB lacking managed_* and routing_pool/pricing_group columns.
    final dbPath = p.join(support.path, 'app.db');
    final legacyDb = sqlite3.open(dbPath);
    legacyDb.execute('''
      CREATE TABLE vpn_nodes (
        name TEXT PRIMARY KEY,
        country_code TEXT NOT NULL,
        config_path TEXT NOT NULL,
        service_name TEXT NOT NULL,
        protocol TEXT NOT NULL,
        transport TEXT NOT NULL,
        security TEXT NOT NULL,
        enabled INTEGER NOT NULL DEFAULT 1,
        updated_at INTEGER NOT NULL
      );
    ''');
    legacyDb.execute('''
      INSERT INTO vpn_nodes (
        name, country_code, config_path, service_name,
        protocol, transport, security, enabled, updated_at
      ) VALUES (
        'legacy-jp', 'JP', '/tmp/jp.json', 'xconnect.sync.jp',
        'vless', 'tcp', 'tls', 1, 1000
      );
    ''');
    legacyDb.dispose();

    final loadedLegacy = await SqliteNodeStore.loadNodes();
    expect(loadedLegacy, hasLength(1));
    expect(loadedLegacy.single['name'], 'legacy-jp');
    expect(loadedLegacy.single['routingPool'], isNull);
    expect(loadedLegacy.single['pricingGroup'], isNull);

    await SqliteNodeStore.replaceAll([
      <String, dynamic>{
        'name': 'synced-plus',
        'countryCode': 'SG',
        'configPath': '/tmp/sg.json',
        'serviceName': 'xconnect.sync.sg',
        'protocol': 'vless',
        'transport': 'xhttp',
        'security': 'tls',
        'enabled': true,
        'managedOwner': 'https://accounts.example|user@example',
        'managedTeamId': 'team-a',
        'managedNodeId': 'node-sg',
        'routingPool': 'plus',
        'pricingGroup': 'pro-monthly',
      },
      <String, dynamic>{
        'name': 'manual-node',
        'countryCode': 'US',
        'configPath': '/tmp/us.json',
        'serviceName': 'manual.us',
        'protocol': 'vless',
        'transport': 'tcp',
        'security': 'tls',
        'enabled': true,
        'routingPool': null,
        'pricingGroup': null,
      },
    ]);

    SqliteNodeStore.resetForTesting();
    final reloaded = await SqliteNodeStore.loadNodes();
    expect(reloaded, hasLength(2));
    final plusNode = reloaded.firstWhere((n) => n['name'] == 'synced-plus');
    expect(plusNode['routingPool'], 'plus');
    expect(plusNode['pricingGroup'], 'pro-monthly');
    expect(plusNode['managedNodeId'], 'node-sg');

    final manualNode = reloaded.firstWhere((n) => n['name'] == 'manual-node');
    expect(manualNode['routingPool'], isNull);
    expect(manualNode['pricingGroup'], isNull);
  });

  test('prefers bundled sqlite3_flutter_libs plugin on Linux when present', () {
    final fakeExecutable = DynamicLibrary.process();
    var fallbackCalled = false;

    final selected = SqliteNodeStore.selectLinuxSqliteLibrary(
      openExecutable: () => fakeExecutable,
      openSystemFallback: () {
        fallbackCalled = true;
        throw StateError('fallback should not be invoked');
      },
      providesSymbol: (_, symbol) =>
          symbol == 'sqlite3_flutter_libs_plugin_register_with_registrar',
    );

    expect(identical(selected, fakeExecutable), isTrue);
    expect(fallbackCalled, isFalse);
  });

  test(
    'falls back to system libsqlite3.so.0 on Linux when plugin is absent',
    () {
      final fakeExecutable = DynamicLibrary.process();
      final fakeFallback = DynamicLibrary.process();
      var fallbackCalled = false;

      final selected = SqliteNodeStore.selectLinuxSqliteLibrary(
        openExecutable: () => fakeExecutable,
        openSystemFallback: () {
          fallbackCalled = true;
          return fakeFallback;
        },
        providesSymbol: (_, __) => false,
      );

      expect(identical(selected, fakeFallback), isTrue);
      expect(fallbackCalled, isTrue);
    },
  );

  test(
    'opens Darwin system /usr/lib/libsqlite3.dylib via selectDarwinSqliteLibrary',
    () {
      final fakeDarwinLib = DynamicLibrary.process();
      String? requestedPath;

      final selected = SqliteNodeStore.selectDarwinSqliteLibrary(
        openPath: (path) {
          requestedPath = path;
          return fakeDarwinLib;
        },
      );

      expect(requestedPath, SqliteNodeStore.darwinSystemSqlitePath);
      expect(identical(selected, fakeDarwinLib), isTrue);
    },
  );

  test(
    'upgrades WAL-mode legacy app.db and exercises full node and app_state CRUD',
    () async {
      if (Platform.isLinux) {
        open.overrideFor(
          OperatingSystem.linux,
          () => DynamicLibrary.open('libsqlite3.so.0'),
        );
      } else if (Platform.isMacOS) {
        open.overrideFor(
          OperatingSystem.macOS,
          () => DynamicLibrary.open(SqliteNodeStore.darwinSystemSqlitePath),
        );
      }

      // Simulate an existing WAL-mode app.db produced by an earlier release
      // (bundled CSQLite 3.52) prior to switching Darwin to system SQLite.
      final dbPath = p.join(support.path, 'app.db');
      final preUpgradeDb = sqlite3.open(dbPath);
      preUpgradeDb.execute('PRAGMA journal_mode=WAL;');
      preUpgradeDb.execute('''
        CREATE TABLE vpn_nodes (
          name TEXT PRIMARY KEY,
          country_code TEXT NOT NULL,
          config_path TEXT NOT NULL,
          service_name TEXT NOT NULL,
          protocol TEXT NOT NULL,
          transport TEXT NOT NULL,
          security TEXT NOT NULL,
          enabled INTEGER NOT NULL DEFAULT 1,
          updated_at INTEGER NOT NULL
        );
      ''');
      preUpgradeDb.execute('''
        CREATE TABLE app_state (
          key TEXT PRIMARY KEY,
          value TEXT NOT NULL,
          updated_at INTEGER NOT NULL
        );
      ''');
      preUpgradeDb.execute('''
        INSERT INTO vpn_nodes (
          name, country_code, config_path, service_name,
          protocol, transport, security, enabled, updated_at
        ) VALUES (
          'wal-hk', 'HK', '/tmp/hk.json', 'xconnect.sync.hk',
          'vless', 'xhttp', 'tls', 1, 2000
        );
      ''');
      preUpgradeDb.execute('''
        INSERT INTO app_state (key, value, updated_at)
        VALUES ('selected_node', 'wal-hk', 2000);
      ''');
      preUpgradeDb.dispose();

      // Reopen via SqliteNodeStore and verify migration + existing data.
      final migratedNodes = await SqliteNodeStore.loadNodes();
      expect(migratedNodes, hasLength(1));
      expect(migratedNodes.single['name'], 'wal-hk');
      expect(await SqliteNodeStore.getAppState('selected_node'), 'wal-hk');
      expect(await SqliteNodeStore.getAppState('missing_key'), isNull);

      // Verify ON CONFLICT DO UPDATE upsert and deleteNode on system SQLite.
      await SqliteNodeStore.setAppState('selected_node', 'node-us');
      await SqliteNodeStore.setAppState('schema_probe', 'ok');
      expect(await SqliteNodeStore.getAppState('selected_node'), 'node-us');
      expect(await SqliteNodeStore.getAppState('schema_probe'), 'ok');

      await SqliteNodeStore.replaceAll([
        <String, dynamic>{
          'name': 'wal-hk',
          'countryCode': 'HK',
          'configPath': '/tmp/hk.json',
          'serviceName': 'xconnect.sync.hk',
          'protocol': 'vless',
          'transport': 'xhttp',
          'security': 'tls',
          'enabled': true,
          'routingPool': 'standard',
          'pricingGroup': 'starter',
        },
        <String, dynamic>{
          'name': 'node-us',
          'countryCode': 'US',
          'configPath': '/tmp/us.json',
          'serviceName': 'xconnect.sync.us',
          'protocol': 'vless',
          'transport': 'tcp',
          'security': 'tls',
          'enabled': false,
        },
      ]);
      await SqliteNodeStore.deleteNode('wal-hk');

      SqliteNodeStore.resetForTesting();
      final afterDelete = await SqliteNodeStore.loadNodes();
      expect(afterDelete, hasLength(1));
      expect(afterDelete.single['name'], 'node-us');
      expect(afterDelete.single['enabled'], isFalse);
      expect(await SqliteNodeStore.getAppState('selected_node'), 'node-us');
    },
  );
}
