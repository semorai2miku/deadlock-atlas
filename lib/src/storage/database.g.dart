// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'database.dart';

// ignore_for_file: type=lint
class $ResourceEntriesTable extends ResourceEntries
    with TableInfo<$ResourceEntriesTable, ResourceRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ResourceEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _resourceKeyMeta = const VerificationMeta(
    'resourceKey',
  );
  @override
  late final GeneratedColumn<String> resourceKey = GeneratedColumn<String>(
    'resource_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyMeta = const VerificationMeta('body');
  @override
  late final GeneratedColumn<String> body = GeneratedColumn<String>(
    'body',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _etagMeta = const VerificationMeta('etag');
  @override
  late final GeneratedColumn<String> etag = GeneratedColumn<String>(
    'etag',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _checkedMsMeta = const VerificationMeta(
    'checkedMs',
  );
  @override
  late final GeneratedColumn<int> checkedMs = GeneratedColumn<int>(
    'checked_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _expiresMsMeta = const VerificationMeta(
    'expiresMs',
  );
  @override
  late final GeneratedColumn<int> expiresMs = GeneratedColumn<int>(
    'expires_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lifetimeMsMeta = const VerificationMeta(
    'lifetimeMs',
  );
  @override
  late final GeneratedColumn<int> lifetimeMs = GeneratedColumn<int>(
    'lifetime_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _staleUntilMsMeta = const VerificationMeta(
    'staleUntilMs',
  );
  @override
  late final GeneratedColumn<int> staleUntilMs = GeneratedColumn<int>(
    'stale_until_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    resourceKey,
    body,
    etag,
    checkedMs,
    expiresMs,
    lifetimeMs,
    staleUntilMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'resource_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<ResourceRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('resource_key')) {
      context.handle(
        _resourceKeyMeta,
        resourceKey.isAcceptableOrUnknown(
          data['resource_key']!,
          _resourceKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_resourceKeyMeta);
    }
    if (data.containsKey('body')) {
      context.handle(
        _bodyMeta,
        body.isAcceptableOrUnknown(data['body']!, _bodyMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyMeta);
    }
    if (data.containsKey('etag')) {
      context.handle(
        _etagMeta,
        etag.isAcceptableOrUnknown(data['etag']!, _etagMeta),
      );
    }
    if (data.containsKey('checked_ms')) {
      context.handle(
        _checkedMsMeta,
        checkedMs.isAcceptableOrUnknown(data['checked_ms']!, _checkedMsMeta),
      );
    } else if (isInserting) {
      context.missing(_checkedMsMeta);
    }
    if (data.containsKey('expires_ms')) {
      context.handle(
        _expiresMsMeta,
        expiresMs.isAcceptableOrUnknown(data['expires_ms']!, _expiresMsMeta),
      );
    } else if (isInserting) {
      context.missing(_expiresMsMeta);
    }
    if (data.containsKey('lifetime_ms')) {
      context.handle(
        _lifetimeMsMeta,
        lifetimeMs.isAcceptableOrUnknown(data['lifetime_ms']!, _lifetimeMsMeta),
      );
    } else if (isInserting) {
      context.missing(_lifetimeMsMeta);
    }
    if (data.containsKey('stale_until_ms')) {
      context.handle(
        _staleUntilMsMeta,
        staleUntilMs.isAcceptableOrUnknown(
          data['stale_until_ms']!,
          _staleUntilMsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {resourceKey};
  @override
  ResourceRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ResourceRow(
      resourceKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}resource_key'],
      )!,
      body: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body'],
      )!,
      etag: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}etag'],
      ),
      checkedMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}checked_ms'],
      )!,
      expiresMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}expires_ms'],
      )!,
      lifetimeMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}lifetime_ms'],
      )!,
      staleUntilMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}stale_until_ms'],
      ),
    );
  }

  @override
  $ResourceEntriesTable createAlias(String alias) {
    return $ResourceEntriesTable(attachedDatabase, alias);
  }
}

class ResourceRow extends DataClass implements Insertable<ResourceRow> {
  final String resourceKey;
  final String body;
  final String? etag;
  final int checkedMs;
  final int expiresMs;
  final int lifetimeMs;
  final int? staleUntilMs;
  const ResourceRow({
    required this.resourceKey,
    required this.body,
    this.etag,
    required this.checkedMs,
    required this.expiresMs,
    required this.lifetimeMs,
    this.staleUntilMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['resource_key'] = Variable<String>(resourceKey);
    map['body'] = Variable<String>(body);
    if (!nullToAbsent || etag != null) {
      map['etag'] = Variable<String>(etag);
    }
    map['checked_ms'] = Variable<int>(checkedMs);
    map['expires_ms'] = Variable<int>(expiresMs);
    map['lifetime_ms'] = Variable<int>(lifetimeMs);
    if (!nullToAbsent || staleUntilMs != null) {
      map['stale_until_ms'] = Variable<int>(staleUntilMs);
    }
    return map;
  }

  ResourceEntriesCompanion toCompanion(bool nullToAbsent) {
    return ResourceEntriesCompanion(
      resourceKey: Value(resourceKey),
      body: Value(body),
      etag: etag == null && nullToAbsent ? const Value.absent() : Value(etag),
      checkedMs: Value(checkedMs),
      expiresMs: Value(expiresMs),
      lifetimeMs: Value(lifetimeMs),
      staleUntilMs: staleUntilMs == null && nullToAbsent
          ? const Value.absent()
          : Value(staleUntilMs),
    );
  }

  factory ResourceRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ResourceRow(
      resourceKey: serializer.fromJson<String>(json['resourceKey']),
      body: serializer.fromJson<String>(json['body']),
      etag: serializer.fromJson<String?>(json['etag']),
      checkedMs: serializer.fromJson<int>(json['checkedMs']),
      expiresMs: serializer.fromJson<int>(json['expiresMs']),
      lifetimeMs: serializer.fromJson<int>(json['lifetimeMs']),
      staleUntilMs: serializer.fromJson<int?>(json['staleUntilMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'resourceKey': serializer.toJson<String>(resourceKey),
      'body': serializer.toJson<String>(body),
      'etag': serializer.toJson<String?>(etag),
      'checkedMs': serializer.toJson<int>(checkedMs),
      'expiresMs': serializer.toJson<int>(expiresMs),
      'lifetimeMs': serializer.toJson<int>(lifetimeMs),
      'staleUntilMs': serializer.toJson<int?>(staleUntilMs),
    };
  }

  ResourceRow copyWith({
    String? resourceKey,
    String? body,
    Value<String?> etag = const Value.absent(),
    int? checkedMs,
    int? expiresMs,
    int? lifetimeMs,
    Value<int?> staleUntilMs = const Value.absent(),
  }) => ResourceRow(
    resourceKey: resourceKey ?? this.resourceKey,
    body: body ?? this.body,
    etag: etag.present ? etag.value : this.etag,
    checkedMs: checkedMs ?? this.checkedMs,
    expiresMs: expiresMs ?? this.expiresMs,
    lifetimeMs: lifetimeMs ?? this.lifetimeMs,
    staleUntilMs: staleUntilMs.present ? staleUntilMs.value : this.staleUntilMs,
  );
  ResourceRow copyWithCompanion(ResourceEntriesCompanion data) {
    return ResourceRow(
      resourceKey: data.resourceKey.present
          ? data.resourceKey.value
          : this.resourceKey,
      body: data.body.present ? data.body.value : this.body,
      etag: data.etag.present ? data.etag.value : this.etag,
      checkedMs: data.checkedMs.present ? data.checkedMs.value : this.checkedMs,
      expiresMs: data.expiresMs.present ? data.expiresMs.value : this.expiresMs,
      lifetimeMs: data.lifetimeMs.present
          ? data.lifetimeMs.value
          : this.lifetimeMs,
      staleUntilMs: data.staleUntilMs.present
          ? data.staleUntilMs.value
          : this.staleUntilMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ResourceRow(')
          ..write('resourceKey: $resourceKey, ')
          ..write('body: $body, ')
          ..write('etag: $etag, ')
          ..write('checkedMs: $checkedMs, ')
          ..write('expiresMs: $expiresMs, ')
          ..write('lifetimeMs: $lifetimeMs, ')
          ..write('staleUntilMs: $staleUntilMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    resourceKey,
    body,
    etag,
    checkedMs,
    expiresMs,
    lifetimeMs,
    staleUntilMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ResourceRow &&
          other.resourceKey == this.resourceKey &&
          other.body == this.body &&
          other.etag == this.etag &&
          other.checkedMs == this.checkedMs &&
          other.expiresMs == this.expiresMs &&
          other.lifetimeMs == this.lifetimeMs &&
          other.staleUntilMs == this.staleUntilMs);
}

class ResourceEntriesCompanion extends UpdateCompanion<ResourceRow> {
  final Value<String> resourceKey;
  final Value<String> body;
  final Value<String?> etag;
  final Value<int> checkedMs;
  final Value<int> expiresMs;
  final Value<int> lifetimeMs;
  final Value<int?> staleUntilMs;
  final Value<int> rowid;
  const ResourceEntriesCompanion({
    this.resourceKey = const Value.absent(),
    this.body = const Value.absent(),
    this.etag = const Value.absent(),
    this.checkedMs = const Value.absent(),
    this.expiresMs = const Value.absent(),
    this.lifetimeMs = const Value.absent(),
    this.staleUntilMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ResourceEntriesCompanion.insert({
    required String resourceKey,
    required String body,
    this.etag = const Value.absent(),
    required int checkedMs,
    required int expiresMs,
    required int lifetimeMs,
    this.staleUntilMs = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : resourceKey = Value(resourceKey),
       body = Value(body),
       checkedMs = Value(checkedMs),
       expiresMs = Value(expiresMs),
       lifetimeMs = Value(lifetimeMs);
  static Insertable<ResourceRow> custom({
    Expression<String>? resourceKey,
    Expression<String>? body,
    Expression<String>? etag,
    Expression<int>? checkedMs,
    Expression<int>? expiresMs,
    Expression<int>? lifetimeMs,
    Expression<int>? staleUntilMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (resourceKey != null) 'resource_key': resourceKey,
      if (body != null) 'body': body,
      if (etag != null) 'etag': etag,
      if (checkedMs != null) 'checked_ms': checkedMs,
      if (expiresMs != null) 'expires_ms': expiresMs,
      if (lifetimeMs != null) 'lifetime_ms': lifetimeMs,
      if (staleUntilMs != null) 'stale_until_ms': staleUntilMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ResourceEntriesCompanion copyWith({
    Value<String>? resourceKey,
    Value<String>? body,
    Value<String?>? etag,
    Value<int>? checkedMs,
    Value<int>? expiresMs,
    Value<int>? lifetimeMs,
    Value<int?>? staleUntilMs,
    Value<int>? rowid,
  }) {
    return ResourceEntriesCompanion(
      resourceKey: resourceKey ?? this.resourceKey,
      body: body ?? this.body,
      etag: etag ?? this.etag,
      checkedMs: checkedMs ?? this.checkedMs,
      expiresMs: expiresMs ?? this.expiresMs,
      lifetimeMs: lifetimeMs ?? this.lifetimeMs,
      staleUntilMs: staleUntilMs ?? this.staleUntilMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (resourceKey.present) {
      map['resource_key'] = Variable<String>(resourceKey.value);
    }
    if (body.present) {
      map['body'] = Variable<String>(body.value);
    }
    if (etag.present) {
      map['etag'] = Variable<String>(etag.value);
    }
    if (checkedMs.present) {
      map['checked_ms'] = Variable<int>(checkedMs.value);
    }
    if (expiresMs.present) {
      map['expires_ms'] = Variable<int>(expiresMs.value);
    }
    if (lifetimeMs.present) {
      map['lifetime_ms'] = Variable<int>(lifetimeMs.value);
    }
    if (staleUntilMs.present) {
      map['stale_until_ms'] = Variable<int>(staleUntilMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ResourceEntriesCompanion(')
          ..write('resourceKey: $resourceKey, ')
          ..write('body: $body, ')
          ..write('etag: $etag, ')
          ..write('checkedMs: $checkedMs, ')
          ..write('expiresMs: $expiresMs, ')
          ..write('lifetimeMs: $lifetimeMs, ')
          ..write('staleUntilMs: $staleUntilMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PreferenceEntriesTable extends PreferenceEntries
    with TableInfo<$PreferenceEntriesTable, PreferenceRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PreferenceEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _preferenceKeyMeta = const VerificationMeta(
    'preferenceKey',
  );
  @override
  late final GeneratedColumn<String> preferenceKey = GeneratedColumn<String>(
    'preference_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [preferenceKey, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'preference_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<PreferenceRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('preference_key')) {
      context.handle(
        _preferenceKeyMeta,
        preferenceKey.isAcceptableOrUnknown(
          data['preference_key']!,
          _preferenceKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_preferenceKeyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {preferenceKey};
  @override
  PreferenceRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PreferenceRow(
      preferenceKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}preference_key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $PreferenceEntriesTable createAlias(String alias) {
    return $PreferenceEntriesTable(attachedDatabase, alias);
  }
}

class PreferenceRow extends DataClass implements Insertable<PreferenceRow> {
  final String preferenceKey;
  final String value;
  const PreferenceRow({required this.preferenceKey, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['preference_key'] = Variable<String>(preferenceKey);
    map['value'] = Variable<String>(value);
    return map;
  }

  PreferenceEntriesCompanion toCompanion(bool nullToAbsent) {
    return PreferenceEntriesCompanion(
      preferenceKey: Value(preferenceKey),
      value: Value(value),
    );
  }

  factory PreferenceRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PreferenceRow(
      preferenceKey: serializer.fromJson<String>(json['preferenceKey']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'preferenceKey': serializer.toJson<String>(preferenceKey),
      'value': serializer.toJson<String>(value),
    };
  }

  PreferenceRow copyWith({String? preferenceKey, String? value}) =>
      PreferenceRow(
        preferenceKey: preferenceKey ?? this.preferenceKey,
        value: value ?? this.value,
      );
  PreferenceRow copyWithCompanion(PreferenceEntriesCompanion data) {
    return PreferenceRow(
      preferenceKey: data.preferenceKey.present
          ? data.preferenceKey.value
          : this.preferenceKey,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PreferenceRow(')
          ..write('preferenceKey: $preferenceKey, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(preferenceKey, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PreferenceRow &&
          other.preferenceKey == this.preferenceKey &&
          other.value == this.value);
}

class PreferenceEntriesCompanion extends UpdateCompanion<PreferenceRow> {
  final Value<String> preferenceKey;
  final Value<String> value;
  final Value<int> rowid;
  const PreferenceEntriesCompanion({
    this.preferenceKey = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PreferenceEntriesCompanion.insert({
    required String preferenceKey,
    required String value,
    this.rowid = const Value.absent(),
  }) : preferenceKey = Value(preferenceKey),
       value = Value(value);
  static Insertable<PreferenceRow> custom({
    Expression<String>? preferenceKey,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (preferenceKey != null) 'preference_key': preferenceKey,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PreferenceEntriesCompanion copyWith({
    Value<String>? preferenceKey,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return PreferenceEntriesCompanion(
      preferenceKey: preferenceKey ?? this.preferenceKey,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (preferenceKey.present) {
      map['preference_key'] = Variable<String>(preferenceKey.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PreferenceEntriesCompanion(')
          ..write('preferenceKey: $preferenceKey, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$LumaDatabase extends GeneratedDatabase {
  _$LumaDatabase(QueryExecutor e) : super(e);
  $LumaDatabaseManager get managers => $LumaDatabaseManager(this);
  late final $ResourceEntriesTable resourceEntries = $ResourceEntriesTable(
    this,
  );
  late final $PreferenceEntriesTable preferenceEntries =
      $PreferenceEntriesTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    resourceEntries,
    preferenceEntries,
  ];
}

typedef $$ResourceEntriesTableCreateCompanionBuilder =
    ResourceEntriesCompanion Function({
      required String resourceKey,
      required String body,
      Value<String?> etag,
      required int checkedMs,
      required int expiresMs,
      required int lifetimeMs,
      Value<int?> staleUntilMs,
      Value<int> rowid,
    });
typedef $$ResourceEntriesTableUpdateCompanionBuilder =
    ResourceEntriesCompanion Function({
      Value<String> resourceKey,
      Value<String> body,
      Value<String?> etag,
      Value<int> checkedMs,
      Value<int> expiresMs,
      Value<int> lifetimeMs,
      Value<int?> staleUntilMs,
      Value<int> rowid,
    });

class $$ResourceEntriesTableFilterComposer
    extends Composer<_$LumaDatabase, $ResourceEntriesTable> {
  $$ResourceEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get resourceKey => $composableBuilder(
    column: $table.resourceKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get etag => $composableBuilder(
    column: $table.etag,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get checkedMs => $composableBuilder(
    column: $table.checkedMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get expiresMs => $composableBuilder(
    column: $table.expiresMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lifetimeMs => $composableBuilder(
    column: $table.lifetimeMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get staleUntilMs => $composableBuilder(
    column: $table.staleUntilMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ResourceEntriesTableOrderingComposer
    extends Composer<_$LumaDatabase, $ResourceEntriesTable> {
  $$ResourceEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get resourceKey => $composableBuilder(
    column: $table.resourceKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get body => $composableBuilder(
    column: $table.body,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get etag => $composableBuilder(
    column: $table.etag,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get checkedMs => $composableBuilder(
    column: $table.checkedMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get expiresMs => $composableBuilder(
    column: $table.expiresMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lifetimeMs => $composableBuilder(
    column: $table.lifetimeMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get staleUntilMs => $composableBuilder(
    column: $table.staleUntilMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ResourceEntriesTableAnnotationComposer
    extends Composer<_$LumaDatabase, $ResourceEntriesTable> {
  $$ResourceEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get resourceKey => $composableBuilder(
    column: $table.resourceKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get body =>
      $composableBuilder(column: $table.body, builder: (column) => column);

  GeneratedColumn<String> get etag =>
      $composableBuilder(column: $table.etag, builder: (column) => column);

  GeneratedColumn<int> get checkedMs =>
      $composableBuilder(column: $table.checkedMs, builder: (column) => column);

  GeneratedColumn<int> get expiresMs =>
      $composableBuilder(column: $table.expiresMs, builder: (column) => column);

  GeneratedColumn<int> get lifetimeMs => $composableBuilder(
    column: $table.lifetimeMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get staleUntilMs => $composableBuilder(
    column: $table.staleUntilMs,
    builder: (column) => column,
  );
}

class $$ResourceEntriesTableTableManager
    extends
        RootTableManager<
          _$LumaDatabase,
          $ResourceEntriesTable,
          ResourceRow,
          $$ResourceEntriesTableFilterComposer,
          $$ResourceEntriesTableOrderingComposer,
          $$ResourceEntriesTableAnnotationComposer,
          $$ResourceEntriesTableCreateCompanionBuilder,
          $$ResourceEntriesTableUpdateCompanionBuilder,
          (
            ResourceRow,
            BaseReferences<_$LumaDatabase, $ResourceEntriesTable, ResourceRow>,
          ),
          ResourceRow,
          PrefetchHooks Function()
        > {
  $$ResourceEntriesTableTableManager(
    _$LumaDatabase db,
    $ResourceEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ResourceEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ResourceEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ResourceEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> resourceKey = const Value.absent(),
                Value<String> body = const Value.absent(),
                Value<String?> etag = const Value.absent(),
                Value<int> checkedMs = const Value.absent(),
                Value<int> expiresMs = const Value.absent(),
                Value<int> lifetimeMs = const Value.absent(),
                Value<int?> staleUntilMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ResourceEntriesCompanion(
                resourceKey: resourceKey,
                body: body,
                etag: etag,
                checkedMs: checkedMs,
                expiresMs: expiresMs,
                lifetimeMs: lifetimeMs,
                staleUntilMs: staleUntilMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String resourceKey,
                required String body,
                Value<String?> etag = const Value.absent(),
                required int checkedMs,
                required int expiresMs,
                required int lifetimeMs,
                Value<int?> staleUntilMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ResourceEntriesCompanion.insert(
                resourceKey: resourceKey,
                body: body,
                etag: etag,
                checkedMs: checkedMs,
                expiresMs: expiresMs,
                lifetimeMs: lifetimeMs,
                staleUntilMs: staleUntilMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ResourceEntriesTable, ResourceRow>(table),
                  BaseReferences<
                    _$LumaDatabase,
                    $ResourceEntriesTable,
                    ResourceRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ResourceEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$LumaDatabase,
      $ResourceEntriesTable,
      ResourceRow,
      $$ResourceEntriesTableFilterComposer,
      $$ResourceEntriesTableOrderingComposer,
      $$ResourceEntriesTableAnnotationComposer,
      $$ResourceEntriesTableCreateCompanionBuilder,
      $$ResourceEntriesTableUpdateCompanionBuilder,
      (
        ResourceRow,
        BaseReferences<_$LumaDatabase, $ResourceEntriesTable, ResourceRow>,
      ),
      ResourceRow,
      PrefetchHooks Function()
    >;
typedef $$PreferenceEntriesTableCreateCompanionBuilder =
    PreferenceEntriesCompanion Function({
      required String preferenceKey,
      required String value,
      Value<int> rowid,
    });
typedef $$PreferenceEntriesTableUpdateCompanionBuilder =
    PreferenceEntriesCompanion Function({
      Value<String> preferenceKey,
      Value<String> value,
      Value<int> rowid,
    });

class $$PreferenceEntriesTableFilterComposer
    extends Composer<_$LumaDatabase, $PreferenceEntriesTable> {
  $$PreferenceEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get preferenceKey => $composableBuilder(
    column: $table.preferenceKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PreferenceEntriesTableOrderingComposer
    extends Composer<_$LumaDatabase, $PreferenceEntriesTable> {
  $$PreferenceEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get preferenceKey => $composableBuilder(
    column: $table.preferenceKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PreferenceEntriesTableAnnotationComposer
    extends Composer<_$LumaDatabase, $PreferenceEntriesTable> {
  $$PreferenceEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get preferenceKey => $composableBuilder(
    column: $table.preferenceKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$PreferenceEntriesTableTableManager
    extends
        RootTableManager<
          _$LumaDatabase,
          $PreferenceEntriesTable,
          PreferenceRow,
          $$PreferenceEntriesTableFilterComposer,
          $$PreferenceEntriesTableOrderingComposer,
          $$PreferenceEntriesTableAnnotationComposer,
          $$PreferenceEntriesTableCreateCompanionBuilder,
          $$PreferenceEntriesTableUpdateCompanionBuilder,
          (
            PreferenceRow,
            BaseReferences<
              _$LumaDatabase,
              $PreferenceEntriesTable,
              PreferenceRow
            >,
          ),
          PreferenceRow,
          PrefetchHooks Function()
        > {
  $$PreferenceEntriesTableTableManager(
    _$LumaDatabase db,
    $PreferenceEntriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PreferenceEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PreferenceEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PreferenceEntriesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> preferenceKey = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PreferenceEntriesCompanion(
                preferenceKey: preferenceKey,
                value: value,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String preferenceKey,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => PreferenceEntriesCompanion.insert(
                preferenceKey: preferenceKey,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PreferenceEntriesTable, PreferenceRow>(table),
                  BaseReferences<
                    _$LumaDatabase,
                    $PreferenceEntriesTable,
                    PreferenceRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PreferenceEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$LumaDatabase,
      $PreferenceEntriesTable,
      PreferenceRow,
      $$PreferenceEntriesTableFilterComposer,
      $$PreferenceEntriesTableOrderingComposer,
      $$PreferenceEntriesTableAnnotationComposer,
      $$PreferenceEntriesTableCreateCompanionBuilder,
      $$PreferenceEntriesTableUpdateCompanionBuilder,
      (
        PreferenceRow,
        BaseReferences<_$LumaDatabase, $PreferenceEntriesTable, PreferenceRow>,
      ),
      PreferenceRow,
      PrefetchHooks Function()
    >;

class $LumaDatabaseManager {
  final _$LumaDatabase _db;
  $LumaDatabaseManager(this._db);
  $$ResourceEntriesTableTableManager get resourceEntries =>
      $$ResourceEntriesTableTableManager(_db, _db.resourceEntries);
  $$PreferenceEntriesTableTableManager get preferenceEntries =>
      $$PreferenceEntriesTableTableManager(_db, _db.preferenceEntries);
}
