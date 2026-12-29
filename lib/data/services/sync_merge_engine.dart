import 'dart:convert';

class SyncEntityTypes {
  static const String routineProfiles = 'routineProfiles';
  static const String routineBlocks = 'routineBlocks';
  static const String todos = 'todos';
  static const String pomodoroSessions = 'pomodoroSessions';
  static const String accounts = 'accounts';
  static const String budgets = 'budgets';
  static const String expenseCategories = 'expenseCategories';
  static const String expenseTransactions = 'expenseTransactions';
  static const String workoutSplits = 'workoutSplits';
  static const String workoutExercises = 'workoutExercises';
  static const String completedWorkoutLogs = 'completedWorkoutLogs';

  static const List<String> allTables = [
    routineProfiles,
    routineBlocks,
    todos,
    pomodoroSessions,
    accounts,
    budgets,
    expenseCategories,
    expenseTransactions,
    workoutSplits,
    workoutExercises,
    completedWorkoutLogs,
  ];
}

class SyncTombstoneRecord {
  const SyncTombstoneRecord({
    required this.entityType,
    required this.entityId,
    required this.deletedAt,
  });

  final String entityType;
  final String entityId;
  final DateTime deletedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'entityType': entityType,
    'entityId': entityId,
    'deletedAt': deletedAt.toUtc().toIso8601String(),
  };

  factory SyncTombstoneRecord.fromJson(Map<String, dynamic> json) {
    final entityType = json['entityType'] as String? ?? '';
    final entityId = json['entityId'] as String? ?? '';
    final deletedRaw = json['deletedAt'] as String?;
    if (entityType.isEmpty || entityId.isEmpty || deletedRaw == null) {
      throw const FormatException('Invalid sync tombstone record.');
    }
    return SyncTombstoneRecord(
      entityType: entityType,
      entityId: entityId,
      deletedAt: DateTime.parse(deletedRaw).toUtc(),
    );
  }
}

class SyncPayload {
  SyncPayload({
    this.schemaVersion = currentSchemaVersion,
    required this.exportedAt,
    required this.deviceId,
    required this.syncedSettings,
    required this.syncedSettingsUpdatedAt,
    required this.myDayPrefs,
    required this.myDayPrefsUpdatedAt,
    required this.pomodoroPrefs,
    required this.pomodoroPrefsUpdatedAt,
    Map<String, Object?> pomodoroTimerState = const <String, Object?>{},
    DateTime? pomodoroTimerStateUpdatedAt,
    required Map<String, List<Map<String, Object?>>> tables,
    required List<SyncTombstoneRecord> tombstones,
  }) : pomodoroTimerState = Map<String, Object?>.unmodifiable(
         pomodoroTimerState,
       ),
       pomodoroTimerStateUpdatedAt =
           (pomodoroTimerStateUpdatedAt ??
                   DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))
               .toUtc(),
       tables = _normalizeTables(tables),
       tombstones = List<SyncTombstoneRecord>.unmodifiable(tombstones);

  static const int currentSchemaVersion = 2;

  final int schemaVersion;
  final DateTime exportedAt;
  final String deviceId;
  final Map<String, Object?> syncedSettings;
  final DateTime syncedSettingsUpdatedAt;
  final Map<String, Object?> myDayPrefs;
  final DateTime myDayPrefsUpdatedAt;
  final Map<String, Object?> pomodoroPrefs;
  final DateTime pomodoroPrefsUpdatedAt;
  final Map<String, Object?> pomodoroTimerState;
  final DateTime pomodoroTimerStateUpdatedAt;
  final Map<String, List<Map<String, Object?>>> tables;
  final List<SyncTombstoneRecord> tombstones;

  static Map<String, List<Map<String, Object?>>> _normalizeTables(
    Map<String, List<Map<String, Object?>>> raw,
  ) {
    final normalized = <String, List<Map<String, Object?>>>{};
    for (final table in SyncEntityTypes.allTables) {
      final rows = raw[table] ?? const <Map<String, Object?>>[];
      normalized[table] = List<Map<String, Object?>>.unmodifiable([
        for (final row in rows) Map<String, Object?>.unmodifiable(row),
      ]);
    }
    return Map<String, List<Map<String, Object?>>>.unmodifiable(normalized);
  }

  String toJsonString({bool pretty = false}) {
    final map = toJson();
    return pretty
        ? const JsonEncoder.withIndent('  ').convert(map)
        : jsonEncode(map);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'app': 'HomeBase',
    'schemaVersion': schemaVersion,
    'exportedAt': exportedAt.toUtc().toIso8601String(),
    'deviceId': deviceId,
    'syncedSettings': syncedSettings,
    'syncedSettingsUpdatedAt': syncedSettingsUpdatedAt.toUtc().toIso8601String(),
    'myDayPrefs': myDayPrefs,
    'myDayPrefsUpdatedAt': myDayPrefsUpdatedAt.toUtc().toIso8601String(),
    'pomodoroPrefs': pomodoroPrefs,
    'pomodoroPrefsUpdatedAt': pomodoroPrefsUpdatedAt.toUtc().toIso8601String(),
    'pomodoroTimerState': pomodoroTimerState,
    'pomodoroTimerStateUpdatedAt':
        pomodoroTimerStateUpdatedAt.toUtc().toIso8601String(),
    'data': tables,
    'tombstones': [for (final t in tombstones) t.toJson()],
  };

  factory SyncPayload.fromJsonString(String rawJson) {
    final normalized = rawJson.startsWith('\uFEFF')
        ? rawJson.substring(1)
        : rawJson;
    final Object? decoded;
    try {
      decoded = jsonDecode(normalized);
    } catch (_) {
      throw const FormatException('Invalid sync JSON format.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Sync payload root must be a JSON object.');
    }
    return SyncPayload.fromJson(decoded);
  }

  factory SyncPayload.fromJson(Map<String, dynamic> json) {
    if (json['app'] != 'HomeBase') {
      throw const FormatException('This file is not a HomeBase sync payload.');
    }
    final version = json['schemaVersion'];
    if (version is! int || (version != 1 && version != currentSchemaVersion)) {
      throw const FormatException('Unsupported sync schema version.');
    }

    final exportedRaw = json['exportedAt'] as String?;
    final exportedAt = exportedRaw != null
        ? DateTime.parse(exportedRaw).toUtc()
        : DateTime.now().toUtc();
    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

    DateTime parseOptTime(String key, DateTime fallback) {
      final raw = json[key] as String?;
      if (raw == null || raw.isEmpty) return fallback;
      return DateTime.parse(raw).toUtc();
    }

    Map<String, Object?> parseObjMap(Object? raw) {
      if (raw is Map<String, dynamic>) {
        return Map<String, Object?>.from(raw);
      }
      if (raw is Map) {
        return <String, Object?>{
          for (final entry in raw.entries) entry.key.toString(): entry.value,
        };
      }
      return <String, Object?>{};
    }

    final rawData = json['data'];
    if (rawData is! Map<String, dynamic>) {
      throw const FormatException('Sync payload is missing data.');
    }

    final tables = <String, List<Map<String, Object?>>>{};
    for (final tableName in SyncEntityTypes.allTables) {
      final rawRows = rawData[tableName];
      if (rawRows == null) {
        tables[tableName] = const [];
        continue;
      }
      if (rawRows is! List<dynamic>) {
        throw FormatException('Sync table "$tableName" must be a list.');
      }
      final parsedRows = <Map<String, Object?>>[];
      for (final item in rawRows) {
        if (item is! Map<String, dynamic>) {
          throw FormatException('Entry in "$tableName" must be a JSON object.');
        }
        final copy = Map<String, Object?>.from(item);
        if (version == 1 && copy['updatedAt'] == null) {
          copy['updatedAt'] = exportedAt.toIso8601String();
        }
        parsedRows.add(copy);
      }
      tables[tableName] = parsedRows;
    }

    final rawTombstones = json['tombstones'];
    final tombstones = <SyncTombstoneRecord>[];
    if (rawTombstones is List<dynamic>) {
      for (final item in rawTombstones) {
        if (item is Map<String, dynamic>) {
          tombstones.add(SyncTombstoneRecord.fromJson(item));
        }
      }
    }

    final rawSyncedSettings = json['syncedSettings'] ?? json['settings'];
    final rawMyDayPrefs = json['myDayPrefs'] ?? json['myDayState'];
    final rawPomoPrefs = json['pomodoroPrefs'] ?? json['pomodoroState'];

    final fallbackPrefsTime = version == 1 ? exportedAt : epoch;

    return SyncPayload(
      schemaVersion: currentSchemaVersion,
      exportedAt: exportedAt,
      deviceId: (json['deviceId'] as String?) ?? 'unknown',
      syncedSettings: parseObjMap(rawSyncedSettings),
      syncedSettingsUpdatedAt: parseOptTime(
        'syncedSettingsUpdatedAt',
        fallbackPrefsTime,
      ),
      myDayPrefs: parseObjMap(rawMyDayPrefs),
      myDayPrefsUpdatedAt: parseOptTime(
        'myDayPrefsUpdatedAt',
        fallbackPrefsTime,
      ),
      pomodoroPrefs: parseObjMap(rawPomoPrefs),
      pomodoroPrefsUpdatedAt: parseOptTime(
        'pomodoroPrefsUpdatedAt',
        fallbackPrefsTime,
      ),
      pomodoroTimerState: parseObjMap(json['pomodoroTimerState']),
      pomodoroTimerStateUpdatedAt: parseOptTime(
        'pomodoroTimerStateUpdatedAt',
        epoch,
      ),
      tables: tables,
      tombstones: tombstones,
    );
  }
}

class SyncMergeResult {
  const SyncMergeResult({
    required this.mergedPayload,
    required this.localChanged,
    required this.remoteChanged,
  });

  final SyncPayload mergedPayload;
  final bool localChanged;
  final bool remoteChanged;
}

abstract final class SyncMergeEngine {
  static const Duration tombstoneRetention = Duration(days: 90);

  static SyncMergeResult merge(
    SyncPayload local,
    SyncPayload remote, {
    DateTime? now,
  }) {
    final currentUtc = (now ?? DateTime.now()).toUtc();
    final pruneCutoff = currentUtc.subtract(tombstoneRetention);

    // 1. Merge tombstones per (entityType, entityId), keeping newest deletedAt.
    final tombstoneMap = <(String, String), DateTime>{};
    for (final t in [...local.tombstones, ...remote.tombstones]) {
      if (t.deletedAt.toUtc().isBefore(pruneCutoff)) continue;
      final key = (t.entityType, t.entityId);
      final existing = tombstoneMap[key];
      final candidate = t.deletedAt.toUtc();
      if (existing == null || candidate.isAfter(existing)) {
        tombstoneMap[key] = candidate;
      }
    }

    // 2. Merge each table record-by-record using updatedAt + tombstone order.
    final mergedTables = <String, List<Map<String, Object?>>>{};
    for (final tableName in SyncEntityTypes.allTables) {
      final localRows = local.tables[tableName] ?? const [];
      final remoteRows = remote.tables[tableName] ?? const [];

      final byId = <String, Map<String, Object?>>{};
      for (final row in localRows) {
        final id = row['id'] as String?;
        if (id != null && id.isNotEmpty) {
          byId[id] = row;
        }
      }
      for (final row in remoteRows) {
        final id = row['id'] as String?;
        if (id == null || id.isEmpty) continue;
        final existing = byId[id];
        if (existing == null) {
          byId[id] = row;
        } else {
          byId[id] = _pickNewerRecord(existing, row);
        }
      }

      final surviving = <Map<String, Object?>>[];
      for (final entry in byId.entries) {
        final key = (tableName, entry.key);
        final deletedAt = tombstoneMap[key];
        final recordUpdatedAt = _recordUpdatedAt(entry.value);
        if (deletedAt != null && !recordUpdatedAt.isAfter(deletedAt)) {
          // Tombstone is newer or equal -> record stays deleted.
          continue;
        }
        if (deletedAt != null && recordUpdatedAt.isAfter(deletedAt)) {
          // Record was resurrected/edited after deletion -> drop stale tombstone.
          tombstoneMap.remove(key);
        }
        surviving.add(entry.value);
      }

      surviving.sort((a, b) {
        final aSort = (a['sortOrder'] as num?)?.toInt();
        final bSort = (b['sortOrder'] as num?)?.toInt();
        if (aSort != null && bSort != null && aSort != bSort) {
          return aSort.compareTo(bSort);
        }
        final aId = a['id'] as String? ?? '';
        final bId = b['id'] as String? ?? '';
        return aId.compareTo(bId);
      });

      mergedTables[tableName] = surviving;
    }

    // 3. Enforce referential integrity across parent/child tables.
    final profileIds = {
      for (final p in mergedTables[SyncEntityTypes.routineProfiles]!)
        if (p['id'] is String) p['id'] as String,
    };
    mergedTables[SyncEntityTypes.routineBlocks] = [
      for (final b in mergedTables[SyncEntityTypes.routineBlocks]!)
        if (profileIds.contains(b['profileId'])) b,
    ];

    final splitIds = {
      for (final s in mergedTables[SyncEntityTypes.workoutSplits]!)
        if (s['id'] is String) s['id'] as String,
    };
    mergedTables[SyncEntityTypes.workoutExercises] = [
      for (final ex in mergedTables[SyncEntityTypes.workoutExercises]!)
        if (splitIds.contains(ex['splitId'])) ex,
    ];

    final accountIds = {
      for (final a in mergedTables[SyncEntityTypes.accounts]!)
        if (a['id'] is String) a['id'] as String,
    };
    mergedTables[SyncEntityTypes.expenseTransactions] = [
      for (final tx in mergedTables[SyncEntityTypes.expenseTransactions]!)
        () {
          final accId = tx['accountId'] as String?;
          final toAccId = tx['toAccountId'] as String?;
          final dropAcc = accId != null && !accountIds.contains(accId);
          final dropToAcc = toAccId != null && !accountIds.contains(toAccId);
          if (!dropAcc && !dropToAcc) return tx;
          final copy = Map<String, Object?>.from(tx);
          if (dropAcc) copy['accountId'] = null;
          if (dropToAcc) copy['toAccountId'] = null;
          return copy;
        }(),
    ];

    // 4. Merge cross-device preferences by newer timestamp.
    final (mergedSettings, mergedSettingsAt) = _pickNewerPrefs(
      local.syncedSettings,
      local.syncedSettingsUpdatedAt,
      remote.syncedSettings,
      remote.syncedSettingsUpdatedAt,
    );
    final (mergedMyDayPrefs, mergedMyDayPrefsAt) = _pickNewerPrefs(
      local.myDayPrefs,
      local.myDayPrefsUpdatedAt,
      remote.myDayPrefs,
      remote.myDayPrefsUpdatedAt,
    );
    final (mergedPomoPrefs, mergedPomoPrefsAt) = _pickNewerPrefs(
      local.pomodoroPrefs,
      local.pomodoroPrefsUpdatedAt,
      remote.pomodoroPrefs,
      remote.pomodoroPrefsUpdatedAt,
    );
    final (mergedPomoTimerState, mergedPomoTimerStateAt) = _pickNewerPrefs(
      local.pomodoroTimerState,
      local.pomodoroTimerStateUpdatedAt,
      remote.pomodoroTimerState,
      remote.pomodoroTimerStateUpdatedAt,
    );

    final mergedTombstones = [
      for (final entry in tombstoneMap.entries)
        SyncTombstoneRecord(
          entityType: entry.key.$1,
          entityId: entry.key.$2,
          deletedAt: entry.value,
        ),
    ]..sort((a, b) {
        final typeCmp = a.entityType.compareTo(b.entityType);
        return typeCmp != 0 ? typeCmp : a.entityId.compareTo(b.entityId);
      });

    final mergedPayload = SyncPayload(
      schemaVersion: SyncPayload.currentSchemaVersion,
      exportedAt: currentUtc,
      deviceId: local.deviceId,
      syncedSettings: mergedSettings,
      syncedSettingsUpdatedAt: mergedSettingsAt,
      myDayPrefs: mergedMyDayPrefs,
      myDayPrefsUpdatedAt: mergedMyDayPrefsAt,
      pomodoroPrefs: mergedPomoPrefs,
      pomodoroPrefsUpdatedAt: mergedPomoPrefsAt,
      pomodoroTimerState: mergedPomoTimerState,
      pomodoroTimerStateUpdatedAt: mergedPomoTimerStateAt,
      tables: mergedTables,
      tombstones: mergedTombstones,
    );

    final mergedCanonical = _canonicalContent(mergedPayload);
    final localCanonical = _canonicalContent(local);
    final remoteCanonical = _canonicalContent(remote);

    return SyncMergeResult(
      mergedPayload: mergedPayload,
      localChanged: mergedCanonical != localCanonical,
      remoteChanged: mergedCanonical != remoteCanonical,
    );
  }

  static DateTime _recordUpdatedAt(Map<String, Object?> row) {
    final raw = row['updatedAt'];
    if (raw is String && raw.isNotEmpty) {
      return DateTime.tryParse(raw)?.toUtc() ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }
    return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }

  static Map<String, Object?> _pickNewerRecord(
    Map<String, Object?> a,
    Map<String, Object?> b,
  ) {
    final aTime = _recordUpdatedAt(a);
    final bTime = _recordUpdatedAt(b);
    if (aTime.isAfter(bTime)) return a;
    if (bTime.isAfter(aTime)) return b;
    final aCanon = _canonicalJson(a);
    final bCanon = _canonicalJson(b);
    return bCanon.compareTo(aCanon) >= 0 ? b : a;
  }

  static (Map<String, Object?>, DateTime) _pickNewerPrefs(
    Map<String, Object?> a,
    DateTime aTime,
    Map<String, Object?> b,
    DateTime bTime,
  ) {
    final aUtc = aTime.toUtc();
    final bUtc = bTime.toUtc();
    if (aUtc.isAfter(bUtc)) return (a, aUtc);
    if (bUtc.isAfter(aUtc)) return (b, bUtc);
    final aCanon = _canonicalJson(a);
    final bCanon = _canonicalJson(b);
    if (bCanon.compareTo(aCanon) >= 0) {
      return (b, bUtc);
    }
    return (a, aUtc);
  }

  static String _canonicalContent(SyncPayload payload) {
    final tablesSorted = <String, List<Map<String, Object?>>>{};
    for (final tableName in SyncEntityTypes.allTables) {
      final rows = List<Map<String, Object?>>.of(
        payload.tables[tableName] ?? const [],
      );
      rows.sort((a, b) {
        final aId = a['id'] as String? ?? '';
        final bId = b['id'] as String? ?? '';
        return aId.compareTo(bId);
      });
      tablesSorted[tableName] = rows;
    }

    final tombstonesSorted = List<SyncTombstoneRecord>.of(payload.tombstones)
      ..sort((a, b) {
        final t = a.entityType.compareTo(b.entityType);
        return t != 0 ? t : a.entityId.compareTo(b.entityId);
      });

    return _canonicalJson(<String, Object?>{
      'syncedSettings': payload.syncedSettings,
      'syncedSettingsUpdatedAt':
          payload.syncedSettingsUpdatedAt.toUtc().toIso8601String(),
      'myDayPrefs': payload.myDayPrefs,
      'myDayPrefsUpdatedAt':
          payload.myDayPrefsUpdatedAt.toUtc().toIso8601String(),
      'pomodoroPrefs': payload.pomodoroPrefs,
      'pomodoroPrefsUpdatedAt':
          payload.pomodoroPrefsUpdatedAt.toUtc().toIso8601String(),
      'pomodoroTimerState': payload.pomodoroTimerState,
      'pomodoroTimerStateUpdatedAt':
          payload.pomodoroTimerStateUpdatedAt.toUtc().toIso8601String(),
      'data': tablesSorted,
      'tombstones': [for (final t in tombstonesSorted) t.toJson()],
    });
  }

  static String _canonicalJson(Object? value) {
    return jsonEncode(_sortValue(value));
  }

  static Object? _sortValue(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => k.toString()).toList()..sort();
      return <String, Object?>{
        for (final k in keys) k: _sortValue(value[k]),
      };
    }
    if (value is List) {
      return [for (final item in value) _sortValue(item)];
    }
    return value;
  }
}
