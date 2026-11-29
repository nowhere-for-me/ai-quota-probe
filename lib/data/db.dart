import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// 表结构。改动必须同步 `schemaVersion` 与 `_migrate`。
const schemaVersion = 2;

const _createTables = <String>[
  '''
  CREATE TABLE account(
    id TEXT PRIMARY KEY,
    platform TEXT NOT NULL,
    label TEXT NOT NULL,
    auth_kind TEXT NOT NULL,
    base_url TEXT,
    region TEXT,
    quota_per_unit REAL,
    secret_ref TEXT NOT NULL,
    enabled INTEGER NOT NULL DEFAULT 1,
    sort_index INTEGER NOT NULL DEFAULT 0,
    last_ok_at INTEGER,
    status TEXT NOT NULL DEFAULT 'unknown'
  )
  ''',
  '''
  CREATE TABLE quota_window(
    id TEXT PRIMARY KEY,
    account_id TEXT NOT NULL,
    metric TEXT NOT NULL,
    kind TEXT NOT NULL,
    unit TEXT NOT NULL,
    window TEXT NOT NULL,
    limit_value REAL,
    used REAL,
    remaining REAL,
    reset_at INTEGER,
    source TEXT NOT NULL DEFAULT 'api',
    confidence TEXT NOT NULL DEFAULT 'exact',
    status TEXT NOT NULL DEFAULT 'unknown',
    FOREIGN KEY(account_id) REFERENCES account(id) ON DELETE CASCADE
  )
  ''',
  '''
  CREATE TABLE snapshot(
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    window_id TEXT NOT NULL,
    value REAL NOT NULL,
    fetched_at INTEGER NOT NULL
  )
  ''',
  'CREATE INDEX idx_snapshot_window ON snapshot(window_id, fetched_at)',
  '''
  CREATE TABLE checkin_run(
    id TEXT PRIMARY KEY,
    account_id TEXT NOT NULL,
    started_at INTEGER NOT NULL,
    status TEXT NOT NULL,
    gain REAL,
    message TEXT
  )
  ''',
  'CREATE INDEX idx_checkin_account ON checkin_run(account_id, started_at)',
  'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
];

/// 打开数据库。测试里传 `path: inMemoryDatabasePath` 与 ffi 工厂。
Future<Database> openAppDb({
  String? path,
  DatabaseFactory? factory,
  int version = schemaVersion,
}) async {
  final f = factory ?? databaseFactory;
  final dbPath = path ?? p.join(await getDatabasesPath(), 'ai_quota.db');
  return f.openDatabase(
    dbPath,
    options: OpenDatabaseOptions(
      version: version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, v) async {
        for (final sql in _createTables) {
          await db.execute(sql);
        }
      },
      onUpgrade: (db, from, to) async {
        // 加列是安全的；破坏性变更仍走「建新表 → 迁数据 → 删旧表」。
        if (from < 2) {
          await db.execute('ALTER TABLE account ADD COLUMN quota_per_unit REAL');
        }
      },
    ),
  );
}