// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $RoutesTable extends Routes with TableInfo<$RoutesTable, Route> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RoutesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _displayNameMeta = const VerificationMeta('displayName');
  @override
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'display_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _firstLastMeta = const VerificationMeta('firstLast');
  @override
  late final GeneratedColumn<String> firstLast = GeneratedColumn<String>(
    'first_last',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _idIsFallbackMeta = const VerificationMeta('idIsFallback');
  @override
  late final GeneratedColumn<bool> idIsFallback = GeneratedColumn<bool>(
    'id_is_fallback',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("id_is_fallback" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, displayName, firstLast, idIsFallback];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'routes';
  @override
  VerificationContext validateIntegrity(Insertable<Route> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(_nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('display_name')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(data['display_name']!, _displayNameMeta),
      );
    } else if (isInserting) {
      context.missing(_displayNameMeta);
    }
    if (data.containsKey('first_last')) {
      context.handle(
        _firstLastMeta,
        firstLast.isAcceptableOrUnknown(data['first_last']!, _firstLastMeta),
      );
    }
    if (data.containsKey('id_is_fallback')) {
      context.handle(
        _idIsFallbackMeta,
        idIsFallback.isAcceptableOrUnknown(data['id_is_fallback']!, _idIsFallbackMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Route map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Route(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_name'],
      )!,
      firstLast: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}first_last'],
      ),
      idIsFallback: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}id_is_fallback'],
      )!,
    );
  }

  @override
  $RoutesTable createAlias(String alias) {
    return $RoutesTable(attachedDatabase, alias);
  }
}

class Route extends DataClass implements Insertable<Route> {
  final String id;

  /// 原名，带「路」后缀，如 `3路`。
  final String name;

  /// 去掉后缀的展示名，如 `3`。
  final String displayName;

  /// 首末班时间原文（如 `06:20-23:00`）。上游常缺，缺就是 null。
  final String? firstLast;

  /// `id` 是否为「用线路名兜底」得到的推测值。
  final bool idIsFallback;
  const Route({
    required this.id,
    required this.name,
    required this.displayName,
    this.firstLast,
    required this.idIsFallback,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['display_name'] = Variable<String>(displayName);
    if (!nullToAbsent || firstLast != null) {
      map['first_last'] = Variable<String>(firstLast);
    }
    map['id_is_fallback'] = Variable<bool>(idIsFallback);
    return map;
  }

  RoutesCompanion toCompanion(bool nullToAbsent) {
    return RoutesCompanion(
      id: Value(id),
      name: Value(name),
      displayName: Value(displayName),
      firstLast: firstLast == null && nullToAbsent ? const Value.absent() : Value(firstLast),
      idIsFallback: Value(idIsFallback),
    );
  }

  factory Route.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Route(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      displayName: serializer.fromJson<String>(json['displayName']),
      firstLast: serializer.fromJson<String?>(json['firstLast']),
      idIsFallback: serializer.fromJson<bool>(json['idIsFallback']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'displayName': serializer.toJson<String>(displayName),
      'firstLast': serializer.toJson<String?>(firstLast),
      'idIsFallback': serializer.toJson<bool>(idIsFallback),
    };
  }

  Route copyWith({
    String? id,
    String? name,
    String? displayName,
    Value<String?> firstLast = const Value.absent(),
    bool? idIsFallback,
  }) => Route(
    id: id ?? this.id,
    name: name ?? this.name,
    displayName: displayName ?? this.displayName,
    firstLast: firstLast.present ? firstLast.value : this.firstLast,
    idIsFallback: idIsFallback ?? this.idIsFallback,
  );
  Route copyWithCompanion(RoutesCompanion data) {
    return Route(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      displayName: data.displayName.present ? data.displayName.value : this.displayName,
      firstLast: data.firstLast.present ? data.firstLast.value : this.firstLast,
      idIsFallback: data.idIsFallback.present ? data.idIsFallback.value : this.idIsFallback,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Route(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('displayName: $displayName, ')
          ..write('firstLast: $firstLast, ')
          ..write('idIsFallback: $idIsFallback')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, displayName, firstLast, idIsFallback);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Route &&
          other.id == this.id &&
          other.name == this.name &&
          other.displayName == this.displayName &&
          other.firstLast == this.firstLast &&
          other.idIsFallback == this.idIsFallback);
}

class RoutesCompanion extends UpdateCompanion<Route> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> displayName;
  final Value<String?> firstLast;
  final Value<bool> idIsFallback;
  final Value<int> rowid;
  const RoutesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.displayName = const Value.absent(),
    this.firstLast = const Value.absent(),
    this.idIsFallback = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RoutesCompanion.insert({
    required String id,
    required String name,
    required String displayName,
    this.firstLast = const Value.absent(),
    this.idIsFallback = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       displayName = Value(displayName);
  static Insertable<Route> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? displayName,
    Expression<String>? firstLast,
    Expression<bool>? idIsFallback,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (displayName != null) 'display_name': displayName,
      if (firstLast != null) 'first_last': firstLast,
      if (idIsFallback != null) 'id_is_fallback': idIsFallback,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RoutesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? displayName,
    Value<String?>? firstLast,
    Value<bool>? idIsFallback,
    Value<int>? rowid,
  }) {
    return RoutesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      displayName: displayName ?? this.displayName,
      firstLast: firstLast ?? this.firstLast,
      idIsFallback: idIsFallback ?? this.idIsFallback,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (displayName.present) {
      map['display_name'] = Variable<String>(displayName.value);
    }
    if (firstLast.present) {
      map['first_last'] = Variable<String>(firstLast.value);
    }
    if (idIsFallback.present) {
      map['id_is_fallback'] = Variable<bool>(idIsFallback.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RoutesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('displayName: $displayName, ')
          ..write('firstLast: $firstLast, ')
          ..write('idIsFallback: $idIsFallback, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RouteDirectionsTable extends RouteDirections
    with TableInfo<$RouteDirectionsTable, RouteDirection> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RouteDirectionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _routeIdMeta = const VerificationMeta('routeId');
  @override
  late final GeneratedColumn<String> routeId = GeneratedColumn<String>(
    'route_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES routes (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _directionMeta = const VerificationMeta('direction');
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stopCountMeta = const VerificationMeta('stopCount');
  @override
  late final GeneratedColumn<int> stopCount = GeneratedColumn<int>(
    'stop_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _firstTimeMeta = const VerificationMeta('firstTime');
  @override
  late final GeneratedColumn<String> firstTime = GeneratedColumn<String>(
    'first_time',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastTimeMeta = const VerificationMeta('lastTime');
  @override
  late final GeneratedColumn<String> lastTime = GeneratedColumn<String>(
    'last_time',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _segmentCountMeta = const VerificationMeta('segmentCount');
  @override
  late final GeneratedColumn<int> segmentCount = GeneratedColumn<int>(
    'segment_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant<int>(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    routeId,
    direction,
    stopCount,
    firstTime,
    lastTime,
    segmentCount,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'route_directions';
  @override
  VerificationContext validateIntegrity(
    Insertable<RouteDirection> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('route_id')) {
      context.handle(_routeIdMeta, routeId.isAcceptableOrUnknown(data['route_id']!, _routeIdMeta));
    } else if (isInserting) {
      context.missing(_routeIdMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('stop_count')) {
      context.handle(
        _stopCountMeta,
        stopCount.isAcceptableOrUnknown(data['stop_count']!, _stopCountMeta),
      );
    } else if (isInserting) {
      context.missing(_stopCountMeta);
    }
    if (data.containsKey('first_time')) {
      context.handle(
        _firstTimeMeta,
        firstTime.isAcceptableOrUnknown(data['first_time']!, _firstTimeMeta),
      );
    }
    if (data.containsKey('last_time')) {
      context.handle(
        _lastTimeMeta,
        lastTime.isAcceptableOrUnknown(data['last_time']!, _lastTimeMeta),
      );
    }
    if (data.containsKey('segment_count')) {
      context.handle(
        _segmentCountMeta,
        segmentCount.isAcceptableOrUnknown(data['segment_count']!, _segmentCountMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {routeId, direction};
  @override
  RouteDirection map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RouteDirection(
      routeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}route_id'],
      )!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      stopCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}stop_count'],
      )!,
      firstTime: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}first_time'],
      ),
      lastTime: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_time'],
      ),
      segmentCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}segment_count'],
      )!,
    );
  }

  @override
  $RouteDirectionsTable createAlias(String alias) {
    return $RouteDirectionsTable(attachedDatabase, alias);
  }
}

class RouteDirection extends DataClass implements Insertable<RouteDirection> {
  final String routeId;

  /// 只有 `upper` / `down` 两个值（上游 `DIRECTION`）。
  final String direction;

  /// 站数。与 `route_stops` 的行数一致，便于不 join 就能判断包是否完整。
  final int stopCount;

  /// 该方向的首班运营时间，`HH:MM`。没有就是 `null`（不是 `00:00`）。
  ///
  /// **为什么按方向存而不是挂在 `routes` 上**：首末班是「这条线路这个方向」
  /// 的属性。实测 308 条双方向线路里 175 条两个方向不同（B272 上行
  /// 07:40-20:00、下行 08:00-19:00）。存到线路级就只能留一个值，另一个
  /// 方向必然显示错的班次 —— 用户照着走到不了车（R2）。
  ///
  /// 上游原文是 `[{"first":"06:30","last":"22:30"}]`，打包侧已校验成
  /// `HH:MM` 且 `first < last` 才进包（`pipeline/validate.py`
  /// 的 `_check_first_last`），所以这里拿到的一定是可信时间串。
  final String? firstTime;

  /// 该方向的末班运营时间，`HH:MM`。语义同 [firstTime]。
  final String? lastTime;

  /// 运营段数。`1` 表示全天一段，`2` 表示早/晚分两段（实测 12 条方向）。
  ///
  /// 存它而不是只存首末班：`首 06:40 · 末 16:50` 单独看会让人以为这条线
  /// 从早跑到晚，而它实际只跑早晚两段。界面必须能说清「分 N 段」。
  ///
  /// 默认 `0` 而不是 `1`：`0` 表示「这一行没带分段信息」（旧包、或该方向
  /// 没有首末班），`1` 表示「上游明确说是一段」。用 `1` 当默认会把未知
  /// 说成已知（R2）。
  final int segmentCount;
  const RouteDirection({
    required this.routeId,
    required this.direction,
    required this.stopCount,
    this.firstTime,
    this.lastTime,
    required this.segmentCount,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['route_id'] = Variable<String>(routeId);
    map['direction'] = Variable<String>(direction);
    map['stop_count'] = Variable<int>(stopCount);
    if (!nullToAbsent || firstTime != null) {
      map['first_time'] = Variable<String>(firstTime);
    }
    if (!nullToAbsent || lastTime != null) {
      map['last_time'] = Variable<String>(lastTime);
    }
    map['segment_count'] = Variable<int>(segmentCount);
    return map;
  }

  RouteDirectionsCompanion toCompanion(bool nullToAbsent) {
    return RouteDirectionsCompanion(
      routeId: Value(routeId),
      direction: Value(direction),
      stopCount: Value(stopCount),
      firstTime: firstTime == null && nullToAbsent ? const Value.absent() : Value(firstTime),
      lastTime: lastTime == null && nullToAbsent ? const Value.absent() : Value(lastTime),
      segmentCount: Value(segmentCount),
    );
  }

  factory RouteDirection.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RouteDirection(
      routeId: serializer.fromJson<String>(json['routeId']),
      direction: serializer.fromJson<String>(json['direction']),
      stopCount: serializer.fromJson<int>(json['stopCount']),
      firstTime: serializer.fromJson<String?>(json['firstTime']),
      lastTime: serializer.fromJson<String?>(json['lastTime']),
      segmentCount: serializer.fromJson<int>(json['segmentCount']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'routeId': serializer.toJson<String>(routeId),
      'direction': serializer.toJson<String>(direction),
      'stopCount': serializer.toJson<int>(stopCount),
      'firstTime': serializer.toJson<String?>(firstTime),
      'lastTime': serializer.toJson<String?>(lastTime),
      'segmentCount': serializer.toJson<int>(segmentCount),
    };
  }

  RouteDirection copyWith({
    String? routeId,
    String? direction,
    int? stopCount,
    Value<String?> firstTime = const Value.absent(),
    Value<String?> lastTime = const Value.absent(),
    int? segmentCount,
  }) => RouteDirection(
    routeId: routeId ?? this.routeId,
    direction: direction ?? this.direction,
    stopCount: stopCount ?? this.stopCount,
    firstTime: firstTime.present ? firstTime.value : this.firstTime,
    lastTime: lastTime.present ? lastTime.value : this.lastTime,
    segmentCount: segmentCount ?? this.segmentCount,
  );
  RouteDirection copyWithCompanion(RouteDirectionsCompanion data) {
    return RouteDirection(
      routeId: data.routeId.present ? data.routeId.value : this.routeId,
      direction: data.direction.present ? data.direction.value : this.direction,
      stopCount: data.stopCount.present ? data.stopCount.value : this.stopCount,
      firstTime: data.firstTime.present ? data.firstTime.value : this.firstTime,
      lastTime: data.lastTime.present ? data.lastTime.value : this.lastTime,
      segmentCount: data.segmentCount.present ? data.segmentCount.value : this.segmentCount,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RouteDirection(')
          ..write('routeId: $routeId, ')
          ..write('direction: $direction, ')
          ..write('stopCount: $stopCount, ')
          ..write('firstTime: $firstTime, ')
          ..write('lastTime: $lastTime, ')
          ..write('segmentCount: $segmentCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(routeId, direction, stopCount, firstTime, lastTime, segmentCount);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RouteDirection &&
          other.routeId == this.routeId &&
          other.direction == this.direction &&
          other.stopCount == this.stopCount &&
          other.firstTime == this.firstTime &&
          other.lastTime == this.lastTime &&
          other.segmentCount == this.segmentCount);
}

class RouteDirectionsCompanion extends UpdateCompanion<RouteDirection> {
  final Value<String> routeId;
  final Value<String> direction;
  final Value<int> stopCount;
  final Value<String?> firstTime;
  final Value<String?> lastTime;
  final Value<int> segmentCount;
  final Value<int> rowid;
  const RouteDirectionsCompanion({
    this.routeId = const Value.absent(),
    this.direction = const Value.absent(),
    this.stopCount = const Value.absent(),
    this.firstTime = const Value.absent(),
    this.lastTime = const Value.absent(),
    this.segmentCount = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RouteDirectionsCompanion.insert({
    required String routeId,
    required String direction,
    required int stopCount,
    this.firstTime = const Value.absent(),
    this.lastTime = const Value.absent(),
    this.segmentCount = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : routeId = Value(routeId),
       direction = Value(direction),
       stopCount = Value(stopCount);
  static Insertable<RouteDirection> custom({
    Expression<String>? routeId,
    Expression<String>? direction,
    Expression<int>? stopCount,
    Expression<String>? firstTime,
    Expression<String>? lastTime,
    Expression<int>? segmentCount,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (routeId != null) 'route_id': routeId,
      if (direction != null) 'direction': direction,
      if (stopCount != null) 'stop_count': stopCount,
      if (firstTime != null) 'first_time': firstTime,
      if (lastTime != null) 'last_time': lastTime,
      if (segmentCount != null) 'segment_count': segmentCount,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RouteDirectionsCompanion copyWith({
    Value<String>? routeId,
    Value<String>? direction,
    Value<int>? stopCount,
    Value<String?>? firstTime,
    Value<String?>? lastTime,
    Value<int>? segmentCount,
    Value<int>? rowid,
  }) {
    return RouteDirectionsCompanion(
      routeId: routeId ?? this.routeId,
      direction: direction ?? this.direction,
      stopCount: stopCount ?? this.stopCount,
      firstTime: firstTime ?? this.firstTime,
      lastTime: lastTime ?? this.lastTime,
      segmentCount: segmentCount ?? this.segmentCount,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (routeId.present) {
      map['route_id'] = Variable<String>(routeId.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (stopCount.present) {
      map['stop_count'] = Variable<int>(stopCount.value);
    }
    if (firstTime.present) {
      map['first_time'] = Variable<String>(firstTime.value);
    }
    if (lastTime.present) {
      map['last_time'] = Variable<String>(lastTime.value);
    }
    if (segmentCount.present) {
      map['segment_count'] = Variable<int>(segmentCount.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RouteDirectionsCompanion(')
          ..write('routeId: $routeId, ')
          ..write('direction: $direction, ')
          ..write('stopCount: $stopCount, ')
          ..write('firstTime: $firstTime, ')
          ..write('lastTime: $lastTime, ')
          ..write('segmentCount: $segmentCount, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $StopsTable extends Stops with TableInfo<$StopsTable, Stop> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StopsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _latMeta = const VerificationMeta('lat');
  @override
  late final GeneratedColumn<double> lat = GeneratedColumn<double>(
    'lat',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lngMeta = const VerificationMeta('lng');
  @override
  late final GeneratedColumn<double> lng = GeneratedColumn<double>(
    'lng',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, lat, lng];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'stops';
  @override
  VerificationContext validateIntegrity(Insertable<Stop> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(_nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('lat')) {
      context.handle(_latMeta, lat.isAcceptableOrUnknown(data['lat']!, _latMeta));
    } else if (isInserting) {
      context.missing(_latMeta);
    }
    if (data.containsKey('lng')) {
      context.handle(_lngMeta, lng.isAcceptableOrUnknown(data['lng']!, _lngMeta));
    } else if (isInserting) {
      context.missing(_lngMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Stop map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Stop(
      id: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      lat: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}lat'])!,
      lng: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}lng'])!,
    );
  }

  @override
  $StopsTable createAlias(String alias) {
    return $StopsTable(attachedDatabase, alias);
  }
}

class Stop extends DataClass implements Insertable<Stop> {
  final String id;
  final String name;
  final double lat;
  final double lng;
  const Stop({required this.id, required this.name, required this.lat, required this.lng});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['lat'] = Variable<double>(lat);
    map['lng'] = Variable<double>(lng);
    return map;
  }

  StopsCompanion toCompanion(bool nullToAbsent) {
    return StopsCompanion(id: Value(id), name: Value(name), lat: Value(lat), lng: Value(lng));
  }

  factory Stop.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Stop(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      lat: serializer.fromJson<double>(json['lat']),
      lng: serializer.fromJson<double>(json['lng']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'lat': serializer.toJson<double>(lat),
      'lng': serializer.toJson<double>(lng),
    };
  }

  Stop copyWith({String? id, String? name, double? lat, double? lng}) =>
      Stop(id: id ?? this.id, name: name ?? this.name, lat: lat ?? this.lat, lng: lng ?? this.lng);
  Stop copyWithCompanion(StopsCompanion data) {
    return Stop(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      lat: data.lat.present ? data.lat.value : this.lat,
      lng: data.lng.present ? data.lng.value : this.lng,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Stop(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('lat: $lat, ')
          ..write('lng: $lng')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, lat, lng);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Stop &&
          other.id == this.id &&
          other.name == this.name &&
          other.lat == this.lat &&
          other.lng == this.lng);
}

class StopsCompanion extends UpdateCompanion<Stop> {
  final Value<String> id;
  final Value<String> name;
  final Value<double> lat;
  final Value<double> lng;
  final Value<int> rowid;
  const StopsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.lat = const Value.absent(),
    this.lng = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StopsCompanion.insert({
    required String id,
    required String name,
    required double lat,
    required double lng,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       lat = Value(lat),
       lng = Value(lng);
  static Insertable<Stop> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<double>? lat,
    Expression<double>? lng,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StopsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<double>? lat,
    Value<double>? lng,
    Value<int>? rowid,
  }) {
    return StopsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (lat.present) {
      map['lat'] = Variable<double>(lat.value);
    }
    if (lng.present) {
      map['lng'] = Variable<double>(lng.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StopsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('lat: $lat, ')
          ..write('lng: $lng, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RouteStopsTable extends RouteStops with TableInfo<$RouteStopsTable, RouteStop> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RouteStopsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _routeIdMeta = const VerificationMeta('routeId');
  @override
  late final GeneratedColumn<String> routeId = GeneratedColumn<String>(
    'route_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES routes (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _directionMeta = const VerificationMeta('direction');
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stopIdMeta = const VerificationMeta('stopId');
  @override
  late final GeneratedColumn<String> stopId = GeneratedColumn<String>(
    'stop_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES stops (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _sequenceMeta = const VerificationMeta('sequence');
  @override
  late final GeneratedColumn<int> sequence = GeneratedColumn<int>(
    'sequence',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [routeId, direction, stopId, sequence];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'route_stops';
  @override
  VerificationContext validateIntegrity(
    Insertable<RouteStop> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('route_id')) {
      context.handle(_routeIdMeta, routeId.isAcceptableOrUnknown(data['route_id']!, _routeIdMeta));
    } else if (isInserting) {
      context.missing(_routeIdMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('stop_id')) {
      context.handle(_stopIdMeta, stopId.isAcceptableOrUnknown(data['stop_id']!, _stopIdMeta));
    } else if (isInserting) {
      context.missing(_stopIdMeta);
    }
    if (data.containsKey('sequence')) {
      context.handle(
        _sequenceMeta,
        sequence.isAcceptableOrUnknown(data['sequence']!, _sequenceMeta),
      );
    } else if (isInserting) {
      context.missing(_sequenceMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {routeId, direction, sequence};
  @override
  RouteStop map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RouteStop(
      routeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}route_id'],
      )!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      stopId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stop_id'],
      )!,
      sequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sequence'],
      )!,
    );
  }

  @override
  $RouteStopsTable createAlias(String alias) {
    return $RouteStopsTable(attachedDatabase, alias);
  }
}

class RouteStop extends DataClass implements Insertable<RouteStop> {
  final String routeId;
  final String direction;
  final String stopId;

  /// 1 基站序。
  final int sequence;
  const RouteStop({
    required this.routeId,
    required this.direction,
    required this.stopId,
    required this.sequence,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['route_id'] = Variable<String>(routeId);
    map['direction'] = Variable<String>(direction);
    map['stop_id'] = Variable<String>(stopId);
    map['sequence'] = Variable<int>(sequence);
    return map;
  }

  RouteStopsCompanion toCompanion(bool nullToAbsent) {
    return RouteStopsCompanion(
      routeId: Value(routeId),
      direction: Value(direction),
      stopId: Value(stopId),
      sequence: Value(sequence),
    );
  }

  factory RouteStop.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RouteStop(
      routeId: serializer.fromJson<String>(json['routeId']),
      direction: serializer.fromJson<String>(json['direction']),
      stopId: serializer.fromJson<String>(json['stopId']),
      sequence: serializer.fromJson<int>(json['sequence']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'routeId': serializer.toJson<String>(routeId),
      'direction': serializer.toJson<String>(direction),
      'stopId': serializer.toJson<String>(stopId),
      'sequence': serializer.toJson<int>(sequence),
    };
  }

  RouteStop copyWith({String? routeId, String? direction, String? stopId, int? sequence}) =>
      RouteStop(
        routeId: routeId ?? this.routeId,
        direction: direction ?? this.direction,
        stopId: stopId ?? this.stopId,
        sequence: sequence ?? this.sequence,
      );
  RouteStop copyWithCompanion(RouteStopsCompanion data) {
    return RouteStop(
      routeId: data.routeId.present ? data.routeId.value : this.routeId,
      direction: data.direction.present ? data.direction.value : this.direction,
      stopId: data.stopId.present ? data.stopId.value : this.stopId,
      sequence: data.sequence.present ? data.sequence.value : this.sequence,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RouteStop(')
          ..write('routeId: $routeId, ')
          ..write('direction: $direction, ')
          ..write('stopId: $stopId, ')
          ..write('sequence: $sequence')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(routeId, direction, stopId, sequence);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RouteStop &&
          other.routeId == this.routeId &&
          other.direction == this.direction &&
          other.stopId == this.stopId &&
          other.sequence == this.sequence);
}

class RouteStopsCompanion extends UpdateCompanion<RouteStop> {
  final Value<String> routeId;
  final Value<String> direction;
  final Value<String> stopId;
  final Value<int> sequence;
  final Value<int> rowid;
  const RouteStopsCompanion({
    this.routeId = const Value.absent(),
    this.direction = const Value.absent(),
    this.stopId = const Value.absent(),
    this.sequence = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RouteStopsCompanion.insert({
    required String routeId,
    required String direction,
    required String stopId,
    required int sequence,
    this.rowid = const Value.absent(),
  }) : routeId = Value(routeId),
       direction = Value(direction),
       stopId = Value(stopId),
       sequence = Value(sequence);
  static Insertable<RouteStop> custom({
    Expression<String>? routeId,
    Expression<String>? direction,
    Expression<String>? stopId,
    Expression<int>? sequence,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (routeId != null) 'route_id': routeId,
      if (direction != null) 'direction': direction,
      if (stopId != null) 'stop_id': stopId,
      if (sequence != null) 'sequence': sequence,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RouteStopsCompanion copyWith({
    Value<String>? routeId,
    Value<String>? direction,
    Value<String>? stopId,
    Value<int>? sequence,
    Value<int>? rowid,
  }) {
    return RouteStopsCompanion(
      routeId: routeId ?? this.routeId,
      direction: direction ?? this.direction,
      stopId: stopId ?? this.stopId,
      sequence: sequence ?? this.sequence,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (routeId.present) {
      map['route_id'] = Variable<String>(routeId.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (stopId.present) {
      map['stop_id'] = Variable<String>(stopId.value);
    }
    if (sequence.present) {
      map['sequence'] = Variable<int>(sequence.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RouteStopsCompanion(')
          ..write('routeId: $routeId, ')
          ..write('direction: $direction, ')
          ..write('stopId: $stopId, ')
          ..write('sequence: $sequence, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RoutePolylinesTable extends RoutePolylines
    with TableInfo<$RoutePolylinesTable, RoutePolyline> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RoutePolylinesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _routeIdMeta = const VerificationMeta('routeId');
  @override
  late final GeneratedColumn<String> routeId = GeneratedColumn<String>(
    'route_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES routes (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _directionMeta = const VerificationMeta('direction');
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _encodedMeta = const VerificationMeta('encoded');
  @override
  late final GeneratedColumn<String> encoded = GeneratedColumn<String>(
    'encoded',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _pointCountMeta = const VerificationMeta('pointCount');
  @override
  late final GeneratedColumn<int> pointCount = GeneratedColumn<int>(
    'point_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [routeId, direction, encoded, pointCount];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'route_polylines';
  @override
  VerificationContext validateIntegrity(
    Insertable<RoutePolyline> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('route_id')) {
      context.handle(_routeIdMeta, routeId.isAcceptableOrUnknown(data['route_id']!, _routeIdMeta));
    } else if (isInserting) {
      context.missing(_routeIdMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('encoded')) {
      context.handle(_encodedMeta, encoded.isAcceptableOrUnknown(data['encoded']!, _encodedMeta));
    } else if (isInserting) {
      context.missing(_encodedMeta);
    }
    if (data.containsKey('point_count')) {
      context.handle(
        _pointCountMeta,
        pointCount.isAcceptableOrUnknown(data['point_count']!, _pointCountMeta),
      );
    } else if (isInserting) {
      context.missing(_pointCountMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {routeId, direction};
  @override
  RoutePolyline map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RoutePolyline(
      routeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}route_id'],
      )!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      encoded: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}encoded'],
      )!,
      pointCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}point_count'],
      )!,
    );
  }

  @override
  $RoutePolylinesTable createAlias(String alias) {
    return $RoutePolylinesTable(attachedDatabase, alias);
  }
}

class RoutePolyline extends DataClass implements Insertable<RoutePolyline> {
  final String routeId;

  /// 只有 `upper` / `down` 两个值（上游 `DIRECTION`）。
  final String direction;

  /// 编码后的折线。**空串不允许入库** —— 空串在客户端是「没有折线」，
  /// 而「没有折线」这个事实由「这一行不存在」表达，两套表达会打架。
  final String encoded;

  /// 点的数量。存它是为了让「这条折线有多密」不 join 就能看到，
  /// 也方便地图侧预估解码成本；解码本身不需要它。
  final int pointCount;
  const RoutePolyline({
    required this.routeId,
    required this.direction,
    required this.encoded,
    required this.pointCount,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['route_id'] = Variable<String>(routeId);
    map['direction'] = Variable<String>(direction);
    map['encoded'] = Variable<String>(encoded);
    map['point_count'] = Variable<int>(pointCount);
    return map;
  }

  RoutePolylinesCompanion toCompanion(bool nullToAbsent) {
    return RoutePolylinesCompanion(
      routeId: Value(routeId),
      direction: Value(direction),
      encoded: Value(encoded),
      pointCount: Value(pointCount),
    );
  }

  factory RoutePolyline.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RoutePolyline(
      routeId: serializer.fromJson<String>(json['routeId']),
      direction: serializer.fromJson<String>(json['direction']),
      encoded: serializer.fromJson<String>(json['encoded']),
      pointCount: serializer.fromJson<int>(json['pointCount']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'routeId': serializer.toJson<String>(routeId),
      'direction': serializer.toJson<String>(direction),
      'encoded': serializer.toJson<String>(encoded),
      'pointCount': serializer.toJson<int>(pointCount),
    };
  }

  RoutePolyline copyWith({String? routeId, String? direction, String? encoded, int? pointCount}) =>
      RoutePolyline(
        routeId: routeId ?? this.routeId,
        direction: direction ?? this.direction,
        encoded: encoded ?? this.encoded,
        pointCount: pointCount ?? this.pointCount,
      );
  RoutePolyline copyWithCompanion(RoutePolylinesCompanion data) {
    return RoutePolyline(
      routeId: data.routeId.present ? data.routeId.value : this.routeId,
      direction: data.direction.present ? data.direction.value : this.direction,
      encoded: data.encoded.present ? data.encoded.value : this.encoded,
      pointCount: data.pointCount.present ? data.pointCount.value : this.pointCount,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RoutePolyline(')
          ..write('routeId: $routeId, ')
          ..write('direction: $direction, ')
          ..write('encoded: $encoded, ')
          ..write('pointCount: $pointCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(routeId, direction, encoded, pointCount);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RoutePolyline &&
          other.routeId == this.routeId &&
          other.direction == this.direction &&
          other.encoded == this.encoded &&
          other.pointCount == this.pointCount);
}

class RoutePolylinesCompanion extends UpdateCompanion<RoutePolyline> {
  final Value<String> routeId;
  final Value<String> direction;
  final Value<String> encoded;
  final Value<int> pointCount;
  final Value<int> rowid;
  const RoutePolylinesCompanion({
    this.routeId = const Value.absent(),
    this.direction = const Value.absent(),
    this.encoded = const Value.absent(),
    this.pointCount = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RoutePolylinesCompanion.insert({
    required String routeId,
    required String direction,
    required String encoded,
    required int pointCount,
    this.rowid = const Value.absent(),
  }) : routeId = Value(routeId),
       direction = Value(direction),
       encoded = Value(encoded),
       pointCount = Value(pointCount);
  static Insertable<RoutePolyline> custom({
    Expression<String>? routeId,
    Expression<String>? direction,
    Expression<String>? encoded,
    Expression<int>? pointCount,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (routeId != null) 'route_id': routeId,
      if (direction != null) 'direction': direction,
      if (encoded != null) 'encoded': encoded,
      if (pointCount != null) 'point_count': pointCount,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RoutePolylinesCompanion copyWith({
    Value<String>? routeId,
    Value<String>? direction,
    Value<String>? encoded,
    Value<int>? pointCount,
    Value<int>? rowid,
  }) {
    return RoutePolylinesCompanion(
      routeId: routeId ?? this.routeId,
      direction: direction ?? this.direction,
      encoded: encoded ?? this.encoded,
      pointCount: pointCount ?? this.pointCount,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (routeId.present) {
      map['route_id'] = Variable<String>(routeId.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (encoded.present) {
      map['encoded'] = Variable<String>(encoded.value);
    }
    if (pointCount.present) {
      map['point_count'] = Variable<int>(pointCount.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RoutePolylinesCompanion(')
          ..write('routeId: $routeId, ')
          ..write('direction: $direction, ')
          ..write('encoded: $encoded, ')
          ..write('pointCount: $pointCount, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $MetroLinksTable extends MetroLinks with TableInfo<$MetroLinksTable, MetroLink> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MetroLinksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _routeIdMeta = const VerificationMeta('routeId');
  @override
  late final GeneratedColumn<String> routeId = GeneratedColumn<String>(
    'route_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES routes (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _directionMeta = const VerificationMeta('direction');
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stationSequenceMeta = const VerificationMeta('stationSequence');
  @override
  late final GeneratedColumn<int> stationSequence = GeneratedColumn<int>(
    'station_sequence',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _metroLineMeta = const VerificationMeta('metroLine');
  @override
  late final GeneratedColumn<String> metroLine = GeneratedColumn<String>(
    'metro_line',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _metroColorMeta = const VerificationMeta('metroColor');
  @override
  late final GeneratedColumn<String> metroColor = GeneratedColumn<String>(
    'metro_color',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    routeId,
    direction,
    stationSequence,
    metroLine,
    metroColor,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'metro_links';
  @override
  VerificationContext validateIntegrity(
    Insertable<MetroLink> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('route_id')) {
      context.handle(_routeIdMeta, routeId.isAcceptableOrUnknown(data['route_id']!, _routeIdMeta));
    } else if (isInserting) {
      context.missing(_routeIdMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('station_sequence')) {
      context.handle(
        _stationSequenceMeta,
        stationSequence.isAcceptableOrUnknown(data['station_sequence']!, _stationSequenceMeta),
      );
    } else if (isInserting) {
      context.missing(_stationSequenceMeta);
    }
    if (data.containsKey('metro_line')) {
      context.handle(
        _metroLineMeta,
        metroLine.isAcceptableOrUnknown(data['metro_line']!, _metroLineMeta),
      );
    } else if (isInserting) {
      context.missing(_metroLineMeta);
    }
    if (data.containsKey('metro_color')) {
      context.handle(
        _metroColorMeta,
        metroColor.isAcceptableOrUnknown(data['metro_color']!, _metroColorMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {routeId, direction, stationSequence, metroLine};
  @override
  MetroLink map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MetroLink(
      routeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}route_id'],
      )!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      stationSequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}station_sequence'],
      )!,
      metroLine: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}metro_line'],
      )!,
      metroColor: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}metro_color'],
      )!,
    );
  }

  @override
  $MetroLinksTable createAlias(String alias) {
    return $MetroLinksTable(attachedDatabase, alias);
  }
}

class MetroLink extends DataClass implements Insertable<MetroLink> {
  final String routeId;
  final String direction;

  /// 1 基站序（与 `RouteStops.sequence` 同口径）。
  final int stationSequence;

  /// 地铁线路短名，如 `3号线`（上游 `routename`）。
  final String metroLine;

  /// 地铁官方色，六位十六进制（上游 `route_color`，如 3 号线 `f11b04`）。
  /// 保持字符串，转 `Color` 在 UI 层做 —— 色值不属于数据层。
  final String metroColor;
  const MetroLink({
    required this.routeId,
    required this.direction,
    required this.stationSequence,
    required this.metroLine,
    required this.metroColor,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['route_id'] = Variable<String>(routeId);
    map['direction'] = Variable<String>(direction);
    map['station_sequence'] = Variable<int>(stationSequence);
    map['metro_line'] = Variable<String>(metroLine);
    map['metro_color'] = Variable<String>(metroColor);
    return map;
  }

  MetroLinksCompanion toCompanion(bool nullToAbsent) {
    return MetroLinksCompanion(
      routeId: Value(routeId),
      direction: Value(direction),
      stationSequence: Value(stationSequence),
      metroLine: Value(metroLine),
      metroColor: Value(metroColor),
    );
  }

  factory MetroLink.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MetroLink(
      routeId: serializer.fromJson<String>(json['routeId']),
      direction: serializer.fromJson<String>(json['direction']),
      stationSequence: serializer.fromJson<int>(json['stationSequence']),
      metroLine: serializer.fromJson<String>(json['metroLine']),
      metroColor: serializer.fromJson<String>(json['metroColor']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'routeId': serializer.toJson<String>(routeId),
      'direction': serializer.toJson<String>(direction),
      'stationSequence': serializer.toJson<int>(stationSequence),
      'metroLine': serializer.toJson<String>(metroLine),
      'metroColor': serializer.toJson<String>(metroColor),
    };
  }

  MetroLink copyWith({
    String? routeId,
    String? direction,
    int? stationSequence,
    String? metroLine,
    String? metroColor,
  }) => MetroLink(
    routeId: routeId ?? this.routeId,
    direction: direction ?? this.direction,
    stationSequence: stationSequence ?? this.stationSequence,
    metroLine: metroLine ?? this.metroLine,
    metroColor: metroColor ?? this.metroColor,
  );
  MetroLink copyWithCompanion(MetroLinksCompanion data) {
    return MetroLink(
      routeId: data.routeId.present ? data.routeId.value : this.routeId,
      direction: data.direction.present ? data.direction.value : this.direction,
      stationSequence: data.stationSequence.present
          ? data.stationSequence.value
          : this.stationSequence,
      metroLine: data.metroLine.present ? data.metroLine.value : this.metroLine,
      metroColor: data.metroColor.present ? data.metroColor.value : this.metroColor,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MetroLink(')
          ..write('routeId: $routeId, ')
          ..write('direction: $direction, ')
          ..write('stationSequence: $stationSequence, ')
          ..write('metroLine: $metroLine, ')
          ..write('metroColor: $metroColor')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(routeId, direction, stationSequence, metroLine, metroColor);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MetroLink &&
          other.routeId == this.routeId &&
          other.direction == this.direction &&
          other.stationSequence == this.stationSequence &&
          other.metroLine == this.metroLine &&
          other.metroColor == this.metroColor);
}

class MetroLinksCompanion extends UpdateCompanion<MetroLink> {
  final Value<String> routeId;
  final Value<String> direction;
  final Value<int> stationSequence;
  final Value<String> metroLine;
  final Value<String> metroColor;
  final Value<int> rowid;
  const MetroLinksCompanion({
    this.routeId = const Value.absent(),
    this.direction = const Value.absent(),
    this.stationSequence = const Value.absent(),
    this.metroLine = const Value.absent(),
    this.metroColor = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MetroLinksCompanion.insert({
    required String routeId,
    required String direction,
    required int stationSequence,
    required String metroLine,
    this.metroColor = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : routeId = Value(routeId),
       direction = Value(direction),
       stationSequence = Value(stationSequence),
       metroLine = Value(metroLine);
  static Insertable<MetroLink> custom({
    Expression<String>? routeId,
    Expression<String>? direction,
    Expression<int>? stationSequence,
    Expression<String>? metroLine,
    Expression<String>? metroColor,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (routeId != null) 'route_id': routeId,
      if (direction != null) 'direction': direction,
      if (stationSequence != null) 'station_sequence': stationSequence,
      if (metroLine != null) 'metro_line': metroLine,
      if (metroColor != null) 'metro_color': metroColor,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MetroLinksCompanion copyWith({
    Value<String>? routeId,
    Value<String>? direction,
    Value<int>? stationSequence,
    Value<String>? metroLine,
    Value<String>? metroColor,
    Value<int>? rowid,
  }) {
    return MetroLinksCompanion(
      routeId: routeId ?? this.routeId,
      direction: direction ?? this.direction,
      stationSequence: stationSequence ?? this.stationSequence,
      metroLine: metroLine ?? this.metroLine,
      metroColor: metroColor ?? this.metroColor,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (routeId.present) {
      map['route_id'] = Variable<String>(routeId.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (stationSequence.present) {
      map['station_sequence'] = Variable<int>(stationSequence.value);
    }
    if (metroLine.present) {
      map['metro_line'] = Variable<String>(metroLine.value);
    }
    if (metroColor.present) {
      map['metro_color'] = Variable<String>(metroColor.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MetroLinksCompanion(')
          ..write('routeId: $routeId, ')
          ..write('direction: $direction, ')
          ..write('stationSequence: $stationSequence, ')
          ..write('metroLine: $metroLine, ')
          ..write('metroColor: $metroColor, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RouteFaresTable extends RouteFares with TableInfo<$RouteFaresTable, RouteFare> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RouteFaresTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _routeIdMeta = const VerificationMeta('routeId');
  @override
  late final GeneratedColumn<String> routeId = GeneratedColumn<String>(
    'route_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES routes (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _directionMeta = const VerificationMeta('direction');
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fareYuanMeta = const VerificationMeta('fareYuan');
  @override
  late final GeneratedColumn<double> fareYuan = GeneratedColumn<double>(
    'fare_yuan',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fareRawMeta = const VerificationMeta('fareRaw');
  @override
  late final GeneratedColumn<String> fareRaw = GeneratedColumn<String>(
    'fare_raw',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [routeId, direction, fareYuan, fareRaw];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'route_fares';
  @override
  VerificationContext validateIntegrity(
    Insertable<RouteFare> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('route_id')) {
      context.handle(_routeIdMeta, routeId.isAcceptableOrUnknown(data['route_id']!, _routeIdMeta));
    } else if (isInserting) {
      context.missing(_routeIdMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('fare_yuan')) {
      context.handle(
        _fareYuanMeta,
        fareYuan.isAcceptableOrUnknown(data['fare_yuan']!, _fareYuanMeta),
      );
    }
    if (data.containsKey('fare_raw')) {
      context.handle(_fareRawMeta, fareRaw.isAcceptableOrUnknown(data['fare_raw']!, _fareRawMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {routeId, direction};
  @override
  RouteFare map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RouteFare(
      routeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}route_id'],
      )!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      fareYuan: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}fare_yuan'],
      ),
      fareRaw: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fare_raw'],
      )!,
    );
  }

  @override
  $RouteFaresTable createAlias(String alias) {
    return $RouteFaresTable(attachedDatabase, alias);
  }
}

class RouteFare extends DataClass implements Insertable<RouteFare> {
  final String routeId;

  /// 只有 `upper` / `down` 两个值（上游 `DIRECTION`）。
  final String direction;

  /// 票价（元）。`null` = 上游有说明但认不出金额，**不是**免费、不是 0 元。
  final double? fareYuan;

  /// 上游段 0 原话（去 ☆）。空串 = 上游没给这段说明。
  final String fareRaw;
  const RouteFare({
    required this.routeId,
    required this.direction,
    this.fareYuan,
    required this.fareRaw,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['route_id'] = Variable<String>(routeId);
    map['direction'] = Variable<String>(direction);
    if (!nullToAbsent || fareYuan != null) {
      map['fare_yuan'] = Variable<double>(fareYuan);
    }
    map['fare_raw'] = Variable<String>(fareRaw);
    return map;
  }

  RouteFaresCompanion toCompanion(bool nullToAbsent) {
    return RouteFaresCompanion(
      routeId: Value(routeId),
      direction: Value(direction),
      fareYuan: fareYuan == null && nullToAbsent ? const Value.absent() : Value(fareYuan),
      fareRaw: Value(fareRaw),
    );
  }

  factory RouteFare.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RouteFare(
      routeId: serializer.fromJson<String>(json['routeId']),
      direction: serializer.fromJson<String>(json['direction']),
      fareYuan: serializer.fromJson<double?>(json['fareYuan']),
      fareRaw: serializer.fromJson<String>(json['fareRaw']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'routeId': serializer.toJson<String>(routeId),
      'direction': serializer.toJson<String>(direction),
      'fareYuan': serializer.toJson<double?>(fareYuan),
      'fareRaw': serializer.toJson<String>(fareRaw),
    };
  }

  RouteFare copyWith({
    String? routeId,
    String? direction,
    Value<double?> fareYuan = const Value.absent(),
    String? fareRaw,
  }) => RouteFare(
    routeId: routeId ?? this.routeId,
    direction: direction ?? this.direction,
    fareYuan: fareYuan.present ? fareYuan.value : this.fareYuan,
    fareRaw: fareRaw ?? this.fareRaw,
  );
  RouteFare copyWithCompanion(RouteFaresCompanion data) {
    return RouteFare(
      routeId: data.routeId.present ? data.routeId.value : this.routeId,
      direction: data.direction.present ? data.direction.value : this.direction,
      fareYuan: data.fareYuan.present ? data.fareYuan.value : this.fareYuan,
      fareRaw: data.fareRaw.present ? data.fareRaw.value : this.fareRaw,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RouteFare(')
          ..write('routeId: $routeId, ')
          ..write('direction: $direction, ')
          ..write('fareYuan: $fareYuan, ')
          ..write('fareRaw: $fareRaw')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(routeId, direction, fareYuan, fareRaw);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RouteFare &&
          other.routeId == this.routeId &&
          other.direction == this.direction &&
          other.fareYuan == this.fareYuan &&
          other.fareRaw == this.fareRaw);
}

class RouteFaresCompanion extends UpdateCompanion<RouteFare> {
  final Value<String> routeId;
  final Value<String> direction;
  final Value<double?> fareYuan;
  final Value<String> fareRaw;
  final Value<int> rowid;
  const RouteFaresCompanion({
    this.routeId = const Value.absent(),
    this.direction = const Value.absent(),
    this.fareYuan = const Value.absent(),
    this.fareRaw = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RouteFaresCompanion.insert({
    required String routeId,
    required String direction,
    this.fareYuan = const Value.absent(),
    this.fareRaw = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : routeId = Value(routeId),
       direction = Value(direction);
  static Insertable<RouteFare> custom({
    Expression<String>? routeId,
    Expression<String>? direction,
    Expression<double>? fareYuan,
    Expression<String>? fareRaw,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (routeId != null) 'route_id': routeId,
      if (direction != null) 'direction': direction,
      if (fareYuan != null) 'fare_yuan': fareYuan,
      if (fareRaw != null) 'fare_raw': fareRaw,
      if (rowid != null) 'rowid': rowid,
    });
  }

  RouteFaresCompanion copyWith({
    Value<String>? routeId,
    Value<String>? direction,
    Value<double?>? fareYuan,
    Value<String>? fareRaw,
    Value<int>? rowid,
  }) {
    return RouteFaresCompanion(
      routeId: routeId ?? this.routeId,
      direction: direction ?? this.direction,
      fareYuan: fareYuan ?? this.fareYuan,
      fareRaw: fareRaw ?? this.fareRaw,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (routeId.present) {
      map['route_id'] = Variable<String>(routeId.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (fareYuan.present) {
      map['fare_yuan'] = Variable<double>(fareYuan.value);
    }
    if (fareRaw.present) {
      map['fare_raw'] = Variable<String>(fareRaw.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('RouteFaresCompanion(')
          ..write('routeId: $routeId, ')
          ..write('direction: $direction, ')
          ..write('fareYuan: $fareYuan, ')
          ..write('fareRaw: $fareRaw, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $FavoritesTable extends Favorites with TableInfo<$FavoritesTable, Favorite> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FavoritesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'),
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetIdMeta = const VerificationMeta('targetId');
  @override
  late final GeneratedColumn<String> targetId = GeneratedColumn<String>(
    'target_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _displayNameMeta = const VerificationMeta('displayName');
  @override
  late final GeneratedColumn<String> displayName = GeneratedColumn<String>(
    'display_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _routeDirectionMeta = const VerificationMeta('routeDirection');
  @override
  late final GeneratedColumn<String> routeDirection = GeneratedColumn<String>(
    'route_direction',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _stationSequenceMeta = const VerificationMeta('stationSequence');
  @override
  late final GeneratedColumn<int> stationSequence = GeneratedColumn<int>(
    'station_sequence',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMsMeta = const VerificationMeta('createdAtMs');
  @override
  late final GeneratedColumn<int> createdAtMs = GeneratedColumn<int>(
    'created_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta('sortOrder');
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    kind,
    targetId,
    displayName,
    routeDirection,
    stationSequence,
    createdAtMs,
    sortOrder,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'favorites';
  @override
  VerificationContext validateIntegrity(Insertable<Favorite> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('kind')) {
      context.handle(_kindMeta, kind.isAcceptableOrUnknown(data['kind']!, _kindMeta));
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('target_id')) {
      context.handle(
        _targetIdMeta,
        targetId.isAcceptableOrUnknown(data['target_id']!, _targetIdMeta),
      );
    } else if (isInserting) {
      context.missing(_targetIdMeta);
    }
    if (data.containsKey('display_name')) {
      context.handle(
        _displayNameMeta,
        displayName.isAcceptableOrUnknown(data['display_name']!, _displayNameMeta),
      );
    } else if (isInserting) {
      context.missing(_displayNameMeta);
    }
    if (data.containsKey('route_direction')) {
      context.handle(
        _routeDirectionMeta,
        routeDirection.isAcceptableOrUnknown(data['route_direction']!, _routeDirectionMeta),
      );
    }
    if (data.containsKey('station_sequence')) {
      context.handle(
        _stationSequenceMeta,
        stationSequence.isAcceptableOrUnknown(data['station_sequence']!, _stationSequenceMeta),
      );
    }
    if (data.containsKey('created_at_ms')) {
      context.handle(
        _createdAtMsMeta,
        createdAtMs.isAcceptableOrUnknown(data['created_at_ms']!, _createdAtMsMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMsMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {kind, targetId, routeDirection, stationSequence},
  ];
  @override
  Favorite map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Favorite(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      kind: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}kind'])!,
      targetId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target_id'],
      )!,
      displayName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_name'],
      )!,
      routeDirection: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}route_direction'],
      ),
      stationSequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}station_sequence'],
      ),
      createdAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_ms'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
    );
  }

  @override
  $FavoritesTable createAlias(String alias) {
    return $FavoritesTable(attachedDatabase, alias);
  }
}

class Favorite extends DataClass implements Insertable<Favorite> {
  final int id;

  /// `route` / `direction` / `stop`。
  final String kind;

  /// `kind == route` 时是 `routes.id`；`stop` 时是 `stops.id`；
  /// `direction` 时是 `routes.id`（方向另存 `route_direction`）。
  final String targetId;

  /// 展示名快照。收藏时把名字抄一份，避免静态包换版后收藏项变成一串 id。
  final String displayName;

  /// 仅 `kind == direction` 时非空：`upper` / `down`。
  final String? routeDirection;

  /// 收藏那一刻地图上的**焦点站站序**（1 基，`STATIONORDER` 口径）。
  ///
  /// 为什么需要它：ETA 只能按站序查（`CMD=104` 的 `STATIONORDER` 是 1 基），
  /// 而项目里没有任何别的办法从「3路上行」这两个字推出用户要等哪一站。
  /// 没有这一列时，方向收藏只能显示「未关联线路」—— 那等于 v0.3.0 的
  /// 「首页显示收藏线路的下一班」这条验收永远做不到。
  ///
  /// `null` 的含义必须与「站序 0」区分开：`null` 是**收藏时地图上没有焦点站**
  /// （用户还没点过任何站），此时如实显示「未选择具体站点」；0 是非法值
  /// （站序 1 基），不允许写进来。
  final int? stationSequence;

  /// 收藏时刻（毫秒）。
  final int createdAtMs;

  /// 用户在收藏列表里排出来的位置，**升序**即展示顺序。
  ///
  /// 为什么需要它：`created_at_ms` 只能表达「什么时候收藏的」，表达不了
  /// 「用户把它拖到第几位」。没有这一列时，拖动排序只能存在内存里，
  /// 关掉 App 就退回按时间排（`docs/UI-DESIGN.md` D2 与 §8 第 2 步）。
  ///
  /// 语义（与设计一致，别自己发明）：
  /// - 连续整数，0 是最上面那条；迁移时按 `created_at_ms DESC, id ASC` 回填 0..n-1。
  /// - 新收藏取 `max + 1`，追加到末尾。
  /// - 删除**不重排**，允许出现间隙；下一次拖动时由控制器统一重写 0..n-1。
  ///
  /// `NOT NULL DEFAULT 0` 而不是 nullable：`sort_order` 为 null 与 0 是两种
  /// 含义（「没有顺序」与「排第一」），而列表必须有一个确定的顺序。默认值
  /// 只服务于 `ALTER TABLE ADD COLUMN` 这条路径，迁移事务随后立刻回填真实值。
  final int sortOrder;
  const Favorite({
    required this.id,
    required this.kind,
    required this.targetId,
    required this.displayName,
    this.routeDirection,
    this.stationSequence,
    required this.createdAtMs,
    required this.sortOrder,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['kind'] = Variable<String>(kind);
    map['target_id'] = Variable<String>(targetId);
    map['display_name'] = Variable<String>(displayName);
    if (!nullToAbsent || routeDirection != null) {
      map['route_direction'] = Variable<String>(routeDirection);
    }
    if (!nullToAbsent || stationSequence != null) {
      map['station_sequence'] = Variable<int>(stationSequence);
    }
    map['created_at_ms'] = Variable<int>(createdAtMs);
    map['sort_order'] = Variable<int>(sortOrder);
    return map;
  }

  FavoritesCompanion toCompanion(bool nullToAbsent) {
    return FavoritesCompanion(
      id: Value(id),
      kind: Value(kind),
      targetId: Value(targetId),
      displayName: Value(displayName),
      routeDirection: routeDirection == null && nullToAbsent
          ? const Value.absent()
          : Value(routeDirection),
      stationSequence: stationSequence == null && nullToAbsent
          ? const Value.absent()
          : Value(stationSequence),
      createdAtMs: Value(createdAtMs),
      sortOrder: Value(sortOrder),
    );
  }

  factory Favorite.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Favorite(
      id: serializer.fromJson<int>(json['id']),
      kind: serializer.fromJson<String>(json['kind']),
      targetId: serializer.fromJson<String>(json['targetId']),
      displayName: serializer.fromJson<String>(json['displayName']),
      routeDirection: serializer.fromJson<String?>(json['routeDirection']),
      stationSequence: serializer.fromJson<int?>(json['stationSequence']),
      createdAtMs: serializer.fromJson<int>(json['createdAtMs']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'kind': serializer.toJson<String>(kind),
      'targetId': serializer.toJson<String>(targetId),
      'displayName': serializer.toJson<String>(displayName),
      'routeDirection': serializer.toJson<String?>(routeDirection),
      'stationSequence': serializer.toJson<int?>(stationSequence),
      'createdAtMs': serializer.toJson<int>(createdAtMs),
      'sortOrder': serializer.toJson<int>(sortOrder),
    };
  }

  Favorite copyWith({
    int? id,
    String? kind,
    String? targetId,
    String? displayName,
    Value<String?> routeDirection = const Value.absent(),
    Value<int?> stationSequence = const Value.absent(),
    int? createdAtMs,
    int? sortOrder,
  }) => Favorite(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    targetId: targetId ?? this.targetId,
    displayName: displayName ?? this.displayName,
    routeDirection: routeDirection.present ? routeDirection.value : this.routeDirection,
    stationSequence: stationSequence.present ? stationSequence.value : this.stationSequence,
    createdAtMs: createdAtMs ?? this.createdAtMs,
    sortOrder: sortOrder ?? this.sortOrder,
  );
  Favorite copyWithCompanion(FavoritesCompanion data) {
    return Favorite(
      id: data.id.present ? data.id.value : this.id,
      kind: data.kind.present ? data.kind.value : this.kind,
      targetId: data.targetId.present ? data.targetId.value : this.targetId,
      displayName: data.displayName.present ? data.displayName.value : this.displayName,
      routeDirection: data.routeDirection.present ? data.routeDirection.value : this.routeDirection,
      stationSequence: data.stationSequence.present
          ? data.stationSequence.value
          : this.stationSequence,
      createdAtMs: data.createdAtMs.present ? data.createdAtMs.value : this.createdAtMs,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Favorite(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('targetId: $targetId, ')
          ..write('displayName: $displayName, ')
          ..write('routeDirection: $routeDirection, ')
          ..write('stationSequence: $stationSequence, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    targetId,
    displayName,
    routeDirection,
    stationSequence,
    createdAtMs,
    sortOrder,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Favorite &&
          other.id == this.id &&
          other.kind == this.kind &&
          other.targetId == this.targetId &&
          other.displayName == this.displayName &&
          other.routeDirection == this.routeDirection &&
          other.stationSequence == this.stationSequence &&
          other.createdAtMs == this.createdAtMs &&
          other.sortOrder == this.sortOrder);
}

class FavoritesCompanion extends UpdateCompanion<Favorite> {
  final Value<int> id;
  final Value<String> kind;
  final Value<String> targetId;
  final Value<String> displayName;
  final Value<String?> routeDirection;
  final Value<int?> stationSequence;
  final Value<int> createdAtMs;
  final Value<int> sortOrder;
  const FavoritesCompanion({
    this.id = const Value.absent(),
    this.kind = const Value.absent(),
    this.targetId = const Value.absent(),
    this.displayName = const Value.absent(),
    this.routeDirection = const Value.absent(),
    this.stationSequence = const Value.absent(),
    this.createdAtMs = const Value.absent(),
    this.sortOrder = const Value.absent(),
  });
  FavoritesCompanion.insert({
    this.id = const Value.absent(),
    required String kind,
    required String targetId,
    required String displayName,
    this.routeDirection = const Value.absent(),
    this.stationSequence = const Value.absent(),
    required int createdAtMs,
    this.sortOrder = const Value.absent(),
  }) : kind = Value(kind),
       targetId = Value(targetId),
       displayName = Value(displayName),
       createdAtMs = Value(createdAtMs);
  static Insertable<Favorite> custom({
    Expression<int>? id,
    Expression<String>? kind,
    Expression<String>? targetId,
    Expression<String>? displayName,
    Expression<String>? routeDirection,
    Expression<int>? stationSequence,
    Expression<int>? createdAtMs,
    Expression<int>? sortOrder,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (kind != null) 'kind': kind,
      if (targetId != null) 'target_id': targetId,
      if (displayName != null) 'display_name': displayName,
      if (routeDirection != null) 'route_direction': routeDirection,
      if (stationSequence != null) 'station_sequence': stationSequence,
      if (createdAtMs != null) 'created_at_ms': createdAtMs,
      if (sortOrder != null) 'sort_order': sortOrder,
    });
  }

  FavoritesCompanion copyWith({
    Value<int>? id,
    Value<String>? kind,
    Value<String>? targetId,
    Value<String>? displayName,
    Value<String?>? routeDirection,
    Value<int?>? stationSequence,
    Value<int>? createdAtMs,
    Value<int>? sortOrder,
  }) {
    return FavoritesCompanion(
      id: id ?? this.id,
      kind: kind ?? this.kind,
      targetId: targetId ?? this.targetId,
      displayName: displayName ?? this.displayName,
      routeDirection: routeDirection ?? this.routeDirection,
      stationSequence: stationSequence ?? this.stationSequence,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (targetId.present) {
      map['target_id'] = Variable<String>(targetId.value);
    }
    if (displayName.present) {
      map['display_name'] = Variable<String>(displayName.value);
    }
    if (routeDirection.present) {
      map['route_direction'] = Variable<String>(routeDirection.value);
    }
    if (stationSequence.present) {
      map['station_sequence'] = Variable<int>(stationSequence.value);
    }
    if (createdAtMs.present) {
      map['created_at_ms'] = Variable<int>(createdAtMs.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FavoritesCompanion(')
          ..write('id: $id, ')
          ..write('kind: $kind, ')
          ..write('targetId: $targetId, ')
          ..write('displayName: $displayName, ')
          ..write('routeDirection: $routeDirection, ')
          ..write('stationSequence: $stationSequence, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('sortOrder: $sortOrder')
          ..write(')'))
        .toString();
  }
}

class $VehicleCacheTable extends VehicleCache with TableInfo<$VehicleCacheTable, VehicleCacheData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $VehicleCacheTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'),
  );
  static const VerificationMeta _lineNameMeta = const VerificationMeta('lineName');
  @override
  late final GeneratedColumn<String> lineName = GeneratedColumn<String>(
    'line_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _directionMeta = const VerificationMeta('direction');
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _busNumberMeta = const VerificationMeta('busNumber');
  @override
  late final GeneratedColumn<String> busNumber = GeneratedColumn<String>(
    'bus_number',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusTypeRawMeta = const VerificationMeta('statusTypeRaw');
  @override
  late final GeneratedColumn<String> statusTypeRaw = GeneratedColumn<String>(
    'status_type_raw',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _latMeta = const VerificationMeta('lat');
  @override
  late final GeneratedColumn<double> lat = GeneratedColumn<double>(
    'lat',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lngMeta = const VerificationMeta('lng');
  @override
  late final GeneratedColumn<double> lng = GeneratedColumn<double>(
    'lng',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _focusStationNameMeta = const VerificationMeta('focusStationName');
  @override
  late final GeneratedColumn<String> focusStationName = GeneratedColumn<String>(
    'focus_station_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _distanceToNextStopMMeta = const VerificationMeta(
    'distanceToNextStopM',
  );
  @override
  late final GeneratedColumn<double> distanceToNextStopM = GeneratedColumn<double>(
    'distance_to_next_stop_m',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _headingDegreesMeta = const VerificationMeta('headingDegrees');
  @override
  late final GeneratedColumn<double> headingDegrees = GeneratedColumn<double>(
    'heading_degrees',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _stationIndexMeta = const VerificationMeta('stationIndex');
  @override
  late final GeneratedColumn<int> stationIndex = GeneratedColumn<int>(
    'station_index',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _busTypeMeta = const VerificationMeta('busType');
  @override
  late final GeneratedColumn<String> busType = GeneratedColumn<String>(
    'bus_type',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _observedAtMsMeta = const VerificationMeta('observedAtMs');
  @override
  late final GeneratedColumn<int> observedAtMs = GeneratedColumn<int>(
    'observed_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fetchedAtMsMeta = const VerificationMeta('fetchedAtMs');
  @override
  late final GeneratedColumn<int> fetchedAtMs = GeneratedColumn<int>(
    'fetched_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    lineName,
    direction,
    busNumber,
    status,
    statusTypeRaw,
    lat,
    lng,
    focusStationName,
    distanceToNextStopM,
    headingDegrees,
    stationIndex,
    busType,
    observedAtMs,
    fetchedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'vehicle_cache';
  @override
  VerificationContext validateIntegrity(
    Insertable<VehicleCacheData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('line_name')) {
      context.handle(
        _lineNameMeta,
        lineName.isAcceptableOrUnknown(data['line_name']!, _lineNameMeta),
      );
    } else if (isInserting) {
      context.missing(_lineNameMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('bus_number')) {
      context.handle(
        _busNumberMeta,
        busNumber.isAcceptableOrUnknown(data['bus_number']!, _busNumberMeta),
      );
    } else if (isInserting) {
      context.missing(_busNumberMeta);
    }
    if (data.containsKey('status')) {
      context.handle(_statusMeta, status.isAcceptableOrUnknown(data['status']!, _statusMeta));
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('status_type_raw')) {
      context.handle(
        _statusTypeRawMeta,
        statusTypeRaw.isAcceptableOrUnknown(data['status_type_raw']!, _statusTypeRawMeta),
      );
    } else if (isInserting) {
      context.missing(_statusTypeRawMeta);
    }
    if (data.containsKey('lat')) {
      context.handle(_latMeta, lat.isAcceptableOrUnknown(data['lat']!, _latMeta));
    } else if (isInserting) {
      context.missing(_latMeta);
    }
    if (data.containsKey('lng')) {
      context.handle(_lngMeta, lng.isAcceptableOrUnknown(data['lng']!, _lngMeta));
    } else if (isInserting) {
      context.missing(_lngMeta);
    }
    if (data.containsKey('focus_station_name')) {
      context.handle(
        _focusStationNameMeta,
        focusStationName.isAcceptableOrUnknown(data['focus_station_name']!, _focusStationNameMeta),
      );
    }
    if (data.containsKey('distance_to_next_stop_m')) {
      context.handle(
        _distanceToNextStopMMeta,
        distanceToNextStopM.isAcceptableOrUnknown(
          data['distance_to_next_stop_m']!,
          _distanceToNextStopMMeta,
        ),
      );
    }
    if (data.containsKey('heading_degrees')) {
      context.handle(
        _headingDegreesMeta,
        headingDegrees.isAcceptableOrUnknown(data['heading_degrees']!, _headingDegreesMeta),
      );
    }
    if (data.containsKey('station_index')) {
      context.handle(
        _stationIndexMeta,
        stationIndex.isAcceptableOrUnknown(data['station_index']!, _stationIndexMeta),
      );
    }
    if (data.containsKey('bus_type')) {
      context.handle(_busTypeMeta, busType.isAcceptableOrUnknown(data['bus_type']!, _busTypeMeta));
    }
    if (data.containsKey('observed_at_ms')) {
      context.handle(
        _observedAtMsMeta,
        observedAtMs.isAcceptableOrUnknown(data['observed_at_ms']!, _observedAtMsMeta),
      );
    } else if (isInserting) {
      context.missing(_observedAtMsMeta);
    }
    if (data.containsKey('fetched_at_ms')) {
      context.handle(
        _fetchedAtMsMeta,
        fetchedAtMs.isAcceptableOrUnknown(data['fetched_at_ms']!, _fetchedAtMsMeta),
      );
    } else if (isInserting) {
      context.missing(_fetchedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {lineName, direction, busNumber},
  ];
  @override
  VehicleCacheData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return VehicleCacheData(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      lineName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}line_name'],
      )!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      busNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bus_number'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      statusTypeRaw: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status_type_raw'],
      )!,
      lat: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}lat'])!,
      lng: attachedDatabase.typeMapping.read(DriftSqlType.double, data['${effectivePrefix}lng'])!,
      focusStationName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}focus_station_name'],
      ),
      distanceToNextStopM: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}distance_to_next_stop_m'],
      ),
      headingDegrees: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}heading_degrees'],
      ),
      stationIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}station_index'],
      ),
      busType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bus_type'],
      ),
      observedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}observed_at_ms'],
      )!,
      fetchedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fetched_at_ms'],
      )!,
    );
  }

  @override
  $VehicleCacheTable createAlias(String alias) {
    return $VehicleCacheTable(attachedDatabase, alias);
  }
}

class VehicleCacheData extends DataClass implements Insertable<VehicleCacheData> {
  final int id;
  final String lineName;
  final String direction;

  /// 车牌，字符串保留前导零（如 `004657`）。
  final String busNumber;

  /// `arrived` / `moving` / `unknown`（`VehicleStatus.name`）。
  final String status;

  /// 上游 `statusType` 原值。`status` 归一成三态后会丢掉「到底返回了什么」，
  /// 排障与「状态未知」文案都需要原文。
  final String statusTypeRaw;

  /// GCJ-02，原样落库不做偏移。
  final double lat;
  final double lng;

  /// 关注站名称（上游 `stationName`）。上游可能不给。
  final String? focusStationName;

  /// 距下一站的直线距离（米）。**null = 上游没给，不是 0 米。**
  final double? distanceToNextStopM;

  /// 车头朝向（度，上游 `angle`）。null = 未知。
  final double? headingDegrees;

  /// 上游 `index`，**0 基**。null = 上游没给。
  final int? stationIndex;

  /// 车型标注（如 `无障碍`）。上游空串已在解析层归一为 null。
  final String? busType;

  /// 上游 `_recTime`，毫秒。车辆数据自身的采集时刻。
  final int observedAtMs;

  /// 本地落库时刻，毫秒。
  final int fetchedAtMs;
  const VehicleCacheData({
    required this.id,
    required this.lineName,
    required this.direction,
    required this.busNumber,
    required this.status,
    required this.statusTypeRaw,
    required this.lat,
    required this.lng,
    this.focusStationName,
    this.distanceToNextStopM,
    this.headingDegrees,
    this.stationIndex,
    this.busType,
    required this.observedAtMs,
    required this.fetchedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['line_name'] = Variable<String>(lineName);
    map['direction'] = Variable<String>(direction);
    map['bus_number'] = Variable<String>(busNumber);
    map['status'] = Variable<String>(status);
    map['status_type_raw'] = Variable<String>(statusTypeRaw);
    map['lat'] = Variable<double>(lat);
    map['lng'] = Variable<double>(lng);
    if (!nullToAbsent || focusStationName != null) {
      map['focus_station_name'] = Variable<String>(focusStationName);
    }
    if (!nullToAbsent || distanceToNextStopM != null) {
      map['distance_to_next_stop_m'] = Variable<double>(distanceToNextStopM);
    }
    if (!nullToAbsent || headingDegrees != null) {
      map['heading_degrees'] = Variable<double>(headingDegrees);
    }
    if (!nullToAbsent || stationIndex != null) {
      map['station_index'] = Variable<int>(stationIndex);
    }
    if (!nullToAbsent || busType != null) {
      map['bus_type'] = Variable<String>(busType);
    }
    map['observed_at_ms'] = Variable<int>(observedAtMs);
    map['fetched_at_ms'] = Variable<int>(fetchedAtMs);
    return map;
  }

  VehicleCacheCompanion toCompanion(bool nullToAbsent) {
    return VehicleCacheCompanion(
      id: Value(id),
      lineName: Value(lineName),
      direction: Value(direction),
      busNumber: Value(busNumber),
      status: Value(status),
      statusTypeRaw: Value(statusTypeRaw),
      lat: Value(lat),
      lng: Value(lng),
      focusStationName: focusStationName == null && nullToAbsent
          ? const Value.absent()
          : Value(focusStationName),
      distanceToNextStopM: distanceToNextStopM == null && nullToAbsent
          ? const Value.absent()
          : Value(distanceToNextStopM),
      headingDegrees: headingDegrees == null && nullToAbsent
          ? const Value.absent()
          : Value(headingDegrees),
      stationIndex: stationIndex == null && nullToAbsent
          ? const Value.absent()
          : Value(stationIndex),
      busType: busType == null && nullToAbsent ? const Value.absent() : Value(busType),
      observedAtMs: Value(observedAtMs),
      fetchedAtMs: Value(fetchedAtMs),
    );
  }

  factory VehicleCacheData.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return VehicleCacheData(
      id: serializer.fromJson<int>(json['id']),
      lineName: serializer.fromJson<String>(json['lineName']),
      direction: serializer.fromJson<String>(json['direction']),
      busNumber: serializer.fromJson<String>(json['busNumber']),
      status: serializer.fromJson<String>(json['status']),
      statusTypeRaw: serializer.fromJson<String>(json['statusTypeRaw']),
      lat: serializer.fromJson<double>(json['lat']),
      lng: serializer.fromJson<double>(json['lng']),
      focusStationName: serializer.fromJson<String?>(json['focusStationName']),
      distanceToNextStopM: serializer.fromJson<double?>(json['distanceToNextStopM']),
      headingDegrees: serializer.fromJson<double?>(json['headingDegrees']),
      stationIndex: serializer.fromJson<int?>(json['stationIndex']),
      busType: serializer.fromJson<String?>(json['busType']),
      observedAtMs: serializer.fromJson<int>(json['observedAtMs']),
      fetchedAtMs: serializer.fromJson<int>(json['fetchedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lineName': serializer.toJson<String>(lineName),
      'direction': serializer.toJson<String>(direction),
      'busNumber': serializer.toJson<String>(busNumber),
      'status': serializer.toJson<String>(status),
      'statusTypeRaw': serializer.toJson<String>(statusTypeRaw),
      'lat': serializer.toJson<double>(lat),
      'lng': serializer.toJson<double>(lng),
      'focusStationName': serializer.toJson<String?>(focusStationName),
      'distanceToNextStopM': serializer.toJson<double?>(distanceToNextStopM),
      'headingDegrees': serializer.toJson<double?>(headingDegrees),
      'stationIndex': serializer.toJson<int?>(stationIndex),
      'busType': serializer.toJson<String?>(busType),
      'observedAtMs': serializer.toJson<int>(observedAtMs),
      'fetchedAtMs': serializer.toJson<int>(fetchedAtMs),
    };
  }

  VehicleCacheData copyWith({
    int? id,
    String? lineName,
    String? direction,
    String? busNumber,
    String? status,
    String? statusTypeRaw,
    double? lat,
    double? lng,
    Value<String?> focusStationName = const Value.absent(),
    Value<double?> distanceToNextStopM = const Value.absent(),
    Value<double?> headingDegrees = const Value.absent(),
    Value<int?> stationIndex = const Value.absent(),
    Value<String?> busType = const Value.absent(),
    int? observedAtMs,
    int? fetchedAtMs,
  }) => VehicleCacheData(
    id: id ?? this.id,
    lineName: lineName ?? this.lineName,
    direction: direction ?? this.direction,
    busNumber: busNumber ?? this.busNumber,
    status: status ?? this.status,
    statusTypeRaw: statusTypeRaw ?? this.statusTypeRaw,
    lat: lat ?? this.lat,
    lng: lng ?? this.lng,
    focusStationName: focusStationName.present ? focusStationName.value : this.focusStationName,
    distanceToNextStopM: distanceToNextStopM.present
        ? distanceToNextStopM.value
        : this.distanceToNextStopM,
    headingDegrees: headingDegrees.present ? headingDegrees.value : this.headingDegrees,
    stationIndex: stationIndex.present ? stationIndex.value : this.stationIndex,
    busType: busType.present ? busType.value : this.busType,
    observedAtMs: observedAtMs ?? this.observedAtMs,
    fetchedAtMs: fetchedAtMs ?? this.fetchedAtMs,
  );
  VehicleCacheData copyWithCompanion(VehicleCacheCompanion data) {
    return VehicleCacheData(
      id: data.id.present ? data.id.value : this.id,
      lineName: data.lineName.present ? data.lineName.value : this.lineName,
      direction: data.direction.present ? data.direction.value : this.direction,
      busNumber: data.busNumber.present ? data.busNumber.value : this.busNumber,
      status: data.status.present ? data.status.value : this.status,
      statusTypeRaw: data.statusTypeRaw.present ? data.statusTypeRaw.value : this.statusTypeRaw,
      lat: data.lat.present ? data.lat.value : this.lat,
      lng: data.lng.present ? data.lng.value : this.lng,
      focusStationName: data.focusStationName.present
          ? data.focusStationName.value
          : this.focusStationName,
      distanceToNextStopM: data.distanceToNextStopM.present
          ? data.distanceToNextStopM.value
          : this.distanceToNextStopM,
      headingDegrees: data.headingDegrees.present ? data.headingDegrees.value : this.headingDegrees,
      stationIndex: data.stationIndex.present ? data.stationIndex.value : this.stationIndex,
      busType: data.busType.present ? data.busType.value : this.busType,
      observedAtMs: data.observedAtMs.present ? data.observedAtMs.value : this.observedAtMs,
      fetchedAtMs: data.fetchedAtMs.present ? data.fetchedAtMs.value : this.fetchedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('VehicleCacheData(')
          ..write('id: $id, ')
          ..write('lineName: $lineName, ')
          ..write('direction: $direction, ')
          ..write('busNumber: $busNumber, ')
          ..write('status: $status, ')
          ..write('statusTypeRaw: $statusTypeRaw, ')
          ..write('lat: $lat, ')
          ..write('lng: $lng, ')
          ..write('focusStationName: $focusStationName, ')
          ..write('distanceToNextStopM: $distanceToNextStopM, ')
          ..write('headingDegrees: $headingDegrees, ')
          ..write('stationIndex: $stationIndex, ')
          ..write('busType: $busType, ')
          ..write('observedAtMs: $observedAtMs, ')
          ..write('fetchedAtMs: $fetchedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    lineName,
    direction,
    busNumber,
    status,
    statusTypeRaw,
    lat,
    lng,
    focusStationName,
    distanceToNextStopM,
    headingDegrees,
    stationIndex,
    busType,
    observedAtMs,
    fetchedAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VehicleCacheData &&
          other.id == this.id &&
          other.lineName == this.lineName &&
          other.direction == this.direction &&
          other.busNumber == this.busNumber &&
          other.status == this.status &&
          other.statusTypeRaw == this.statusTypeRaw &&
          other.lat == this.lat &&
          other.lng == this.lng &&
          other.focusStationName == this.focusStationName &&
          other.distanceToNextStopM == this.distanceToNextStopM &&
          other.headingDegrees == this.headingDegrees &&
          other.stationIndex == this.stationIndex &&
          other.busType == this.busType &&
          other.observedAtMs == this.observedAtMs &&
          other.fetchedAtMs == this.fetchedAtMs);
}

class VehicleCacheCompanion extends UpdateCompanion<VehicleCacheData> {
  final Value<int> id;
  final Value<String> lineName;
  final Value<String> direction;
  final Value<String> busNumber;
  final Value<String> status;
  final Value<String> statusTypeRaw;
  final Value<double> lat;
  final Value<double> lng;
  final Value<String?> focusStationName;
  final Value<double?> distanceToNextStopM;
  final Value<double?> headingDegrees;
  final Value<int?> stationIndex;
  final Value<String?> busType;
  final Value<int> observedAtMs;
  final Value<int> fetchedAtMs;
  const VehicleCacheCompanion({
    this.id = const Value.absent(),
    this.lineName = const Value.absent(),
    this.direction = const Value.absent(),
    this.busNumber = const Value.absent(),
    this.status = const Value.absent(),
    this.statusTypeRaw = const Value.absent(),
    this.lat = const Value.absent(),
    this.lng = const Value.absent(),
    this.focusStationName = const Value.absent(),
    this.distanceToNextStopM = const Value.absent(),
    this.headingDegrees = const Value.absent(),
    this.stationIndex = const Value.absent(),
    this.busType = const Value.absent(),
    this.observedAtMs = const Value.absent(),
    this.fetchedAtMs = const Value.absent(),
  });
  VehicleCacheCompanion.insert({
    this.id = const Value.absent(),
    required String lineName,
    required String direction,
    required String busNumber,
    required String status,
    required String statusTypeRaw,
    required double lat,
    required double lng,
    this.focusStationName = const Value.absent(),
    this.distanceToNextStopM = const Value.absent(),
    this.headingDegrees = const Value.absent(),
    this.stationIndex = const Value.absent(),
    this.busType = const Value.absent(),
    required int observedAtMs,
    required int fetchedAtMs,
  }) : lineName = Value(lineName),
       direction = Value(direction),
       busNumber = Value(busNumber),
       status = Value(status),
       statusTypeRaw = Value(statusTypeRaw),
       lat = Value(lat),
       lng = Value(lng),
       observedAtMs = Value(observedAtMs),
       fetchedAtMs = Value(fetchedAtMs);
  static Insertable<VehicleCacheData> custom({
    Expression<int>? id,
    Expression<String>? lineName,
    Expression<String>? direction,
    Expression<String>? busNumber,
    Expression<String>? status,
    Expression<String>? statusTypeRaw,
    Expression<double>? lat,
    Expression<double>? lng,
    Expression<String>? focusStationName,
    Expression<double>? distanceToNextStopM,
    Expression<double>? headingDegrees,
    Expression<int>? stationIndex,
    Expression<String>? busType,
    Expression<int>? observedAtMs,
    Expression<int>? fetchedAtMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lineName != null) 'line_name': lineName,
      if (direction != null) 'direction': direction,
      if (busNumber != null) 'bus_number': busNumber,
      if (status != null) 'status': status,
      if (statusTypeRaw != null) 'status_type_raw': statusTypeRaw,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      if (focusStationName != null) 'focus_station_name': focusStationName,
      if (distanceToNextStopM != null) 'distance_to_next_stop_m': distanceToNextStopM,
      if (headingDegrees != null) 'heading_degrees': headingDegrees,
      if (stationIndex != null) 'station_index': stationIndex,
      if (busType != null) 'bus_type': busType,
      if (observedAtMs != null) 'observed_at_ms': observedAtMs,
      if (fetchedAtMs != null) 'fetched_at_ms': fetchedAtMs,
    });
  }

  VehicleCacheCompanion copyWith({
    Value<int>? id,
    Value<String>? lineName,
    Value<String>? direction,
    Value<String>? busNumber,
    Value<String>? status,
    Value<String>? statusTypeRaw,
    Value<double>? lat,
    Value<double>? lng,
    Value<String?>? focusStationName,
    Value<double?>? distanceToNextStopM,
    Value<double?>? headingDegrees,
    Value<int?>? stationIndex,
    Value<String?>? busType,
    Value<int>? observedAtMs,
    Value<int>? fetchedAtMs,
  }) {
    return VehicleCacheCompanion(
      id: id ?? this.id,
      lineName: lineName ?? this.lineName,
      direction: direction ?? this.direction,
      busNumber: busNumber ?? this.busNumber,
      status: status ?? this.status,
      statusTypeRaw: statusTypeRaw ?? this.statusTypeRaw,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      focusStationName: focusStationName ?? this.focusStationName,
      distanceToNextStopM: distanceToNextStopM ?? this.distanceToNextStopM,
      headingDegrees: headingDegrees ?? this.headingDegrees,
      stationIndex: stationIndex ?? this.stationIndex,
      busType: busType ?? this.busType,
      observedAtMs: observedAtMs ?? this.observedAtMs,
      fetchedAtMs: fetchedAtMs ?? this.fetchedAtMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (lineName.present) {
      map['line_name'] = Variable<String>(lineName.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (busNumber.present) {
      map['bus_number'] = Variable<String>(busNumber.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (statusTypeRaw.present) {
      map['status_type_raw'] = Variable<String>(statusTypeRaw.value);
    }
    if (lat.present) {
      map['lat'] = Variable<double>(lat.value);
    }
    if (lng.present) {
      map['lng'] = Variable<double>(lng.value);
    }
    if (focusStationName.present) {
      map['focus_station_name'] = Variable<String>(focusStationName.value);
    }
    if (distanceToNextStopM.present) {
      map['distance_to_next_stop_m'] = Variable<double>(distanceToNextStopM.value);
    }
    if (headingDegrees.present) {
      map['heading_degrees'] = Variable<double>(headingDegrees.value);
    }
    if (stationIndex.present) {
      map['station_index'] = Variable<int>(stationIndex.value);
    }
    if (busType.present) {
      map['bus_type'] = Variable<String>(busType.value);
    }
    if (observedAtMs.present) {
      map['observed_at_ms'] = Variable<int>(observedAtMs.value);
    }
    if (fetchedAtMs.present) {
      map['fetched_at_ms'] = Variable<int>(fetchedAtMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('VehicleCacheCompanion(')
          ..write('id: $id, ')
          ..write('lineName: $lineName, ')
          ..write('direction: $direction, ')
          ..write('busNumber: $busNumber, ')
          ..write('status: $status, ')
          ..write('statusTypeRaw: $statusTypeRaw, ')
          ..write('lat: $lat, ')
          ..write('lng: $lng, ')
          ..write('focusStationName: $focusStationName, ')
          ..write('distanceToNextStopM: $distanceToNextStopM, ')
          ..write('headingDegrees: $headingDegrees, ')
          ..write('stationIndex: $stationIndex, ')
          ..write('busType: $busType, ')
          ..write('observedAtMs: $observedAtMs, ')
          ..write('fetchedAtMs: $fetchedAtMs')
          ..write(')'))
        .toString();
  }
}

class $EtaHistoryTable extends EtaHistory with TableInfo<$EtaHistoryTable, EtaHistoryData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $EtaHistoryTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'),
  );
  static const VerificationMeta _lineNameMeta = const VerificationMeta('lineName');
  @override
  late final GeneratedColumn<String> lineName = GeneratedColumn<String>(
    'line_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _directionMeta = const VerificationMeta('direction');
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stopNameMeta = const VerificationMeta('stopName');
  @override
  late final GeneratedColumn<String> stopName = GeneratedColumn<String>(
    'stop_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _predictedArrivalAtMsMeta = const VerificationMeta(
    'predictedArrivalAtMs',
  );
  @override
  late final GeneratedColumn<int> predictedArrivalAtMs = GeneratedColumn<int>(
    'predicted_arrival_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _predictedEtaSecondsMeta = const VerificationMeta(
    'predictedEtaSeconds',
  );
  @override
  late final GeneratedColumn<int> predictedEtaSeconds = GeneratedColumn<int>(
    'predicted_eta_seconds',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _modelMeta = const VerificationMeta('model');
  @override
  late final GeneratedColumn<String> model = GeneratedColumn<String>(
    'model',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _observedArrivalAtMsMeta = const VerificationMeta(
    'observedArrivalAtMs',
  );
  @override
  late final GeneratedColumn<int> observedArrivalAtMs = GeneratedColumn<int>(
    'observed_arrival_at_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deviationSecondsMeta = const VerificationMeta('deviationSeconds');
  @override
  late final GeneratedColumn<int> deviationSeconds = GeneratedColumn<int>(
    'deviation_seconds',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _recordedAtMsMeta = const VerificationMeta('recordedAtMs');
  @override
  late final GeneratedColumn<int> recordedAtMs = GeneratedColumn<int>(
    'recorded_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    lineName,
    direction,
    stopName,
    predictedArrivalAtMs,
    predictedEtaSeconds,
    model,
    observedArrivalAtMs,
    deviationSeconds,
    recordedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'eta_history';
  @override
  VerificationContext validateIntegrity(
    Insertable<EtaHistoryData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('line_name')) {
      context.handle(
        _lineNameMeta,
        lineName.isAcceptableOrUnknown(data['line_name']!, _lineNameMeta),
      );
    } else if (isInserting) {
      context.missing(_lineNameMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('stop_name')) {
      context.handle(
        _stopNameMeta,
        stopName.isAcceptableOrUnknown(data['stop_name']!, _stopNameMeta),
      );
    } else if (isInserting) {
      context.missing(_stopNameMeta);
    }
    if (data.containsKey('predicted_arrival_at_ms')) {
      context.handle(
        _predictedArrivalAtMsMeta,
        predictedArrivalAtMs.isAcceptableOrUnknown(
          data['predicted_arrival_at_ms']!,
          _predictedArrivalAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_predictedArrivalAtMsMeta);
    }
    if (data.containsKey('predicted_eta_seconds')) {
      context.handle(
        _predictedEtaSecondsMeta,
        predictedEtaSeconds.isAcceptableOrUnknown(
          data['predicted_eta_seconds']!,
          _predictedEtaSecondsMeta,
        ),
      );
    }
    if (data.containsKey('model')) {
      context.handle(_modelMeta, model.isAcceptableOrUnknown(data['model']!, _modelMeta));
    } else if (isInserting) {
      context.missing(_modelMeta);
    }
    if (data.containsKey('observed_arrival_at_ms')) {
      context.handle(
        _observedArrivalAtMsMeta,
        observedArrivalAtMs.isAcceptableOrUnknown(
          data['observed_arrival_at_ms']!,
          _observedArrivalAtMsMeta,
        ),
      );
    }
    if (data.containsKey('deviation_seconds')) {
      context.handle(
        _deviationSecondsMeta,
        deviationSeconds.isAcceptableOrUnknown(data['deviation_seconds']!, _deviationSecondsMeta),
      );
    }
    if (data.containsKey('recorded_at_ms')) {
      context.handle(
        _recordedAtMsMeta,
        recordedAtMs.isAcceptableOrUnknown(data['recorded_at_ms']!, _recordedAtMsMeta),
      );
    } else if (isInserting) {
      context.missing(_recordedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  EtaHistoryData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return EtaHistoryData(
      id: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      lineName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}line_name'],
      )!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      stopName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stop_name'],
      )!,
      predictedArrivalAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}predicted_arrival_at_ms'],
      )!,
      predictedEtaSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}predicted_eta_seconds'],
      ),
      model: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model'],
      )!,
      observedArrivalAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}observed_arrival_at_ms'],
      ),
      deviationSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deviation_seconds'],
      ),
      recordedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}recorded_at_ms'],
      )!,
    );
  }

  @override
  $EtaHistoryTable createAlias(String alias) {
    return $EtaHistoryTable(attachedDatabase, alias);
  }
}

class EtaHistoryData extends DataClass implements Insertable<EtaHistoryData> {
  final int id;
  final String lineName;
  final String direction;
  final String stopName;

  /// 预测到达时刻（毫秒）。
  final int predictedArrivalAtMs;

  /// 预测的「还有多少秒」。null = 当时就没有数值估计（如只有站数没有时间）。
  final int? predictedEtaSeconds;

  /// 产生这条预测的模型标识（如 `upstream` / `p50-v1`），便于将来分模型比较。
  final String model;

  /// 实际到站时刻（毫秒）。null = 还没观测到。
  final int? observedArrivalAtMs;

  /// 偏差秒数 = 实际 - 预测。null = 还没观测到。
  /// 正数表示晚到，负数表示早到。
  final int? deviationSeconds;

  /// 这条记录写入的时刻（毫秒）。
  final int recordedAtMs;
  const EtaHistoryData({
    required this.id,
    required this.lineName,
    required this.direction,
    required this.stopName,
    required this.predictedArrivalAtMs,
    this.predictedEtaSeconds,
    required this.model,
    this.observedArrivalAtMs,
    this.deviationSeconds,
    required this.recordedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['line_name'] = Variable<String>(lineName);
    map['direction'] = Variable<String>(direction);
    map['stop_name'] = Variable<String>(stopName);
    map['predicted_arrival_at_ms'] = Variable<int>(predictedArrivalAtMs);
    if (!nullToAbsent || predictedEtaSeconds != null) {
      map['predicted_eta_seconds'] = Variable<int>(predictedEtaSeconds);
    }
    map['model'] = Variable<String>(model);
    if (!nullToAbsent || observedArrivalAtMs != null) {
      map['observed_arrival_at_ms'] = Variable<int>(observedArrivalAtMs);
    }
    if (!nullToAbsent || deviationSeconds != null) {
      map['deviation_seconds'] = Variable<int>(deviationSeconds);
    }
    map['recorded_at_ms'] = Variable<int>(recordedAtMs);
    return map;
  }

  EtaHistoryCompanion toCompanion(bool nullToAbsent) {
    return EtaHistoryCompanion(
      id: Value(id),
      lineName: Value(lineName),
      direction: Value(direction),
      stopName: Value(stopName),
      predictedArrivalAtMs: Value(predictedArrivalAtMs),
      predictedEtaSeconds: predictedEtaSeconds == null && nullToAbsent
          ? const Value.absent()
          : Value(predictedEtaSeconds),
      model: Value(model),
      observedArrivalAtMs: observedArrivalAtMs == null && nullToAbsent
          ? const Value.absent()
          : Value(observedArrivalAtMs),
      deviationSeconds: deviationSeconds == null && nullToAbsent
          ? const Value.absent()
          : Value(deviationSeconds),
      recordedAtMs: Value(recordedAtMs),
    );
  }

  factory EtaHistoryData.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return EtaHistoryData(
      id: serializer.fromJson<int>(json['id']),
      lineName: serializer.fromJson<String>(json['lineName']),
      direction: serializer.fromJson<String>(json['direction']),
      stopName: serializer.fromJson<String>(json['stopName']),
      predictedArrivalAtMs: serializer.fromJson<int>(json['predictedArrivalAtMs']),
      predictedEtaSeconds: serializer.fromJson<int?>(json['predictedEtaSeconds']),
      model: serializer.fromJson<String>(json['model']),
      observedArrivalAtMs: serializer.fromJson<int?>(json['observedArrivalAtMs']),
      deviationSeconds: serializer.fromJson<int?>(json['deviationSeconds']),
      recordedAtMs: serializer.fromJson<int>(json['recordedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'lineName': serializer.toJson<String>(lineName),
      'direction': serializer.toJson<String>(direction),
      'stopName': serializer.toJson<String>(stopName),
      'predictedArrivalAtMs': serializer.toJson<int>(predictedArrivalAtMs),
      'predictedEtaSeconds': serializer.toJson<int?>(predictedEtaSeconds),
      'model': serializer.toJson<String>(model),
      'observedArrivalAtMs': serializer.toJson<int?>(observedArrivalAtMs),
      'deviationSeconds': serializer.toJson<int?>(deviationSeconds),
      'recordedAtMs': serializer.toJson<int>(recordedAtMs),
    };
  }

  EtaHistoryData copyWith({
    int? id,
    String? lineName,
    String? direction,
    String? stopName,
    int? predictedArrivalAtMs,
    Value<int?> predictedEtaSeconds = const Value.absent(),
    String? model,
    Value<int?> observedArrivalAtMs = const Value.absent(),
    Value<int?> deviationSeconds = const Value.absent(),
    int? recordedAtMs,
  }) => EtaHistoryData(
    id: id ?? this.id,
    lineName: lineName ?? this.lineName,
    direction: direction ?? this.direction,
    stopName: stopName ?? this.stopName,
    predictedArrivalAtMs: predictedArrivalAtMs ?? this.predictedArrivalAtMs,
    predictedEtaSeconds: predictedEtaSeconds.present
        ? predictedEtaSeconds.value
        : this.predictedEtaSeconds,
    model: model ?? this.model,
    observedArrivalAtMs: observedArrivalAtMs.present
        ? observedArrivalAtMs.value
        : this.observedArrivalAtMs,
    deviationSeconds: deviationSeconds.present ? deviationSeconds.value : this.deviationSeconds,
    recordedAtMs: recordedAtMs ?? this.recordedAtMs,
  );
  EtaHistoryData copyWithCompanion(EtaHistoryCompanion data) {
    return EtaHistoryData(
      id: data.id.present ? data.id.value : this.id,
      lineName: data.lineName.present ? data.lineName.value : this.lineName,
      direction: data.direction.present ? data.direction.value : this.direction,
      stopName: data.stopName.present ? data.stopName.value : this.stopName,
      predictedArrivalAtMs: data.predictedArrivalAtMs.present
          ? data.predictedArrivalAtMs.value
          : this.predictedArrivalAtMs,
      predictedEtaSeconds: data.predictedEtaSeconds.present
          ? data.predictedEtaSeconds.value
          : this.predictedEtaSeconds,
      model: data.model.present ? data.model.value : this.model,
      observedArrivalAtMs: data.observedArrivalAtMs.present
          ? data.observedArrivalAtMs.value
          : this.observedArrivalAtMs,
      deviationSeconds: data.deviationSeconds.present
          ? data.deviationSeconds.value
          : this.deviationSeconds,
      recordedAtMs: data.recordedAtMs.present ? data.recordedAtMs.value : this.recordedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('EtaHistoryData(')
          ..write('id: $id, ')
          ..write('lineName: $lineName, ')
          ..write('direction: $direction, ')
          ..write('stopName: $stopName, ')
          ..write('predictedArrivalAtMs: $predictedArrivalAtMs, ')
          ..write('predictedEtaSeconds: $predictedEtaSeconds, ')
          ..write('model: $model, ')
          ..write('observedArrivalAtMs: $observedArrivalAtMs, ')
          ..write('deviationSeconds: $deviationSeconds, ')
          ..write('recordedAtMs: $recordedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    lineName,
    direction,
    stopName,
    predictedArrivalAtMs,
    predictedEtaSeconds,
    model,
    observedArrivalAtMs,
    deviationSeconds,
    recordedAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is EtaHistoryData &&
          other.id == this.id &&
          other.lineName == this.lineName &&
          other.direction == this.direction &&
          other.stopName == this.stopName &&
          other.predictedArrivalAtMs == this.predictedArrivalAtMs &&
          other.predictedEtaSeconds == this.predictedEtaSeconds &&
          other.model == this.model &&
          other.observedArrivalAtMs == this.observedArrivalAtMs &&
          other.deviationSeconds == this.deviationSeconds &&
          other.recordedAtMs == this.recordedAtMs);
}

class EtaHistoryCompanion extends UpdateCompanion<EtaHistoryData> {
  final Value<int> id;
  final Value<String> lineName;
  final Value<String> direction;
  final Value<String> stopName;
  final Value<int> predictedArrivalAtMs;
  final Value<int?> predictedEtaSeconds;
  final Value<String> model;
  final Value<int?> observedArrivalAtMs;
  final Value<int?> deviationSeconds;
  final Value<int> recordedAtMs;
  const EtaHistoryCompanion({
    this.id = const Value.absent(),
    this.lineName = const Value.absent(),
    this.direction = const Value.absent(),
    this.stopName = const Value.absent(),
    this.predictedArrivalAtMs = const Value.absent(),
    this.predictedEtaSeconds = const Value.absent(),
    this.model = const Value.absent(),
    this.observedArrivalAtMs = const Value.absent(),
    this.deviationSeconds = const Value.absent(),
    this.recordedAtMs = const Value.absent(),
  });
  EtaHistoryCompanion.insert({
    this.id = const Value.absent(),
    required String lineName,
    required String direction,
    required String stopName,
    required int predictedArrivalAtMs,
    this.predictedEtaSeconds = const Value.absent(),
    required String model,
    this.observedArrivalAtMs = const Value.absent(),
    this.deviationSeconds = const Value.absent(),
    required int recordedAtMs,
  }) : lineName = Value(lineName),
       direction = Value(direction),
       stopName = Value(stopName),
       predictedArrivalAtMs = Value(predictedArrivalAtMs),
       model = Value(model),
       recordedAtMs = Value(recordedAtMs);
  static Insertable<EtaHistoryData> custom({
    Expression<int>? id,
    Expression<String>? lineName,
    Expression<String>? direction,
    Expression<String>? stopName,
    Expression<int>? predictedArrivalAtMs,
    Expression<int>? predictedEtaSeconds,
    Expression<String>? model,
    Expression<int>? observedArrivalAtMs,
    Expression<int>? deviationSeconds,
    Expression<int>? recordedAtMs,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lineName != null) 'line_name': lineName,
      if (direction != null) 'direction': direction,
      if (stopName != null) 'stop_name': stopName,
      if (predictedArrivalAtMs != null) 'predicted_arrival_at_ms': predictedArrivalAtMs,
      if (predictedEtaSeconds != null) 'predicted_eta_seconds': predictedEtaSeconds,
      if (model != null) 'model': model,
      if (observedArrivalAtMs != null) 'observed_arrival_at_ms': observedArrivalAtMs,
      if (deviationSeconds != null) 'deviation_seconds': deviationSeconds,
      if (recordedAtMs != null) 'recorded_at_ms': recordedAtMs,
    });
  }

  EtaHistoryCompanion copyWith({
    Value<int>? id,
    Value<String>? lineName,
    Value<String>? direction,
    Value<String>? stopName,
    Value<int>? predictedArrivalAtMs,
    Value<int?>? predictedEtaSeconds,
    Value<String>? model,
    Value<int?>? observedArrivalAtMs,
    Value<int?>? deviationSeconds,
    Value<int>? recordedAtMs,
  }) {
    return EtaHistoryCompanion(
      id: id ?? this.id,
      lineName: lineName ?? this.lineName,
      direction: direction ?? this.direction,
      stopName: stopName ?? this.stopName,
      predictedArrivalAtMs: predictedArrivalAtMs ?? this.predictedArrivalAtMs,
      predictedEtaSeconds: predictedEtaSeconds ?? this.predictedEtaSeconds,
      model: model ?? this.model,
      observedArrivalAtMs: observedArrivalAtMs ?? this.observedArrivalAtMs,
      deviationSeconds: deviationSeconds ?? this.deviationSeconds,
      recordedAtMs: recordedAtMs ?? this.recordedAtMs,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (lineName.present) {
      map['line_name'] = Variable<String>(lineName.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (stopName.present) {
      map['stop_name'] = Variable<String>(stopName.value);
    }
    if (predictedArrivalAtMs.present) {
      map['predicted_arrival_at_ms'] = Variable<int>(predictedArrivalAtMs.value);
    }
    if (predictedEtaSeconds.present) {
      map['predicted_eta_seconds'] = Variable<int>(predictedEtaSeconds.value);
    }
    if (model.present) {
      map['model'] = Variable<String>(model.value);
    }
    if (observedArrivalAtMs.present) {
      map['observed_arrival_at_ms'] = Variable<int>(observedArrivalAtMs.value);
    }
    if (deviationSeconds.present) {
      map['deviation_seconds'] = Variable<int>(deviationSeconds.value);
    }
    if (recordedAtMs.present) {
      map['recorded_at_ms'] = Variable<int>(recordedAtMs.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('EtaHistoryCompanion(')
          ..write('id: $id, ')
          ..write('lineName: $lineName, ')
          ..write('direction: $direction, ')
          ..write('stopName: $stopName, ')
          ..write('predictedArrivalAtMs: $predictedArrivalAtMs, ')
          ..write('predictedEtaSeconds: $predictedEtaSeconds, ')
          ..write('model: $model, ')
          ..write('observedArrivalAtMs: $observedArrivalAtMs, ')
          ..write('deviationSeconds: $deviationSeconds, ')
          ..write('recordedAtMs: $recordedAtMs')
          ..write(')'))
        .toString();
  }
}

class $PackMetaTable extends PackMeta with TableInfo<$PackMetaTable, PackMetaData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PackMetaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _versionMeta = const VerificationMeta('version');
  @override
  late final GeneratedColumn<String> version = GeneratedColumn<String>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _generatedAtMsMeta = const VerificationMeta('generatedAtMs');
  @override
  late final GeneratedColumn<int> generatedAtMs = GeneratedColumn<int>(
    'generated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverageFromMsMeta = const VerificationMeta('coverageFromMs');
  @override
  late final GeneratedColumn<int> coverageFromMs = GeneratedColumn<int>(
    'coverage_from_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _coverageToMsMeta = const VerificationMeta('coverageToMs');
  @override
  late final GeneratedColumn<int> coverageToMs = GeneratedColumn<int>(
    'coverage_to_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _signatureMeta = const VerificationMeta('signature');
  @override
  late final GeneratedColumn<String> signature = GeneratedColumn<String>(
    'signature',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fileCountMeta = const VerificationMeta('fileCount');
  @override
  late final GeneratedColumn<int> fileCount = GeneratedColumn<int>(
    'file_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _importedAtMsMeta = const VerificationMeta('importedAtMs');
  @override
  late final GeneratedColumn<int> importedAtMs = GeneratedColumn<int>(
    'imported_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isActiveMeta = const VerificationMeta('isActive');
  @override
  late final GeneratedColumn<bool> isActive = GeneratedColumn<bool>(
    'is_active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("is_active" IN (0, 1))'),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    version,
    generatedAtMs,
    coverageFromMs,
    coverageToMs,
    signature,
    fileCount,
    importedAtMs,
    isActive,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pack_meta';
  @override
  VerificationContext validateIntegrity(
    Insertable<PackMetaData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('version')) {
      context.handle(_versionMeta, version.isAcceptableOrUnknown(data['version']!, _versionMeta));
    } else if (isInserting) {
      context.missing(_versionMeta);
    }
    if (data.containsKey('generated_at_ms')) {
      context.handle(
        _generatedAtMsMeta,
        generatedAtMs.isAcceptableOrUnknown(data['generated_at_ms']!, _generatedAtMsMeta),
      );
    } else if (isInserting) {
      context.missing(_generatedAtMsMeta);
    }
    if (data.containsKey('coverage_from_ms')) {
      context.handle(
        _coverageFromMsMeta,
        coverageFromMs.isAcceptableOrUnknown(data['coverage_from_ms']!, _coverageFromMsMeta),
      );
    }
    if (data.containsKey('coverage_to_ms')) {
      context.handle(
        _coverageToMsMeta,
        coverageToMs.isAcceptableOrUnknown(data['coverage_to_ms']!, _coverageToMsMeta),
      );
    }
    if (data.containsKey('signature')) {
      context.handle(
        _signatureMeta,
        signature.isAcceptableOrUnknown(data['signature']!, _signatureMeta),
      );
    } else if (isInserting) {
      context.missing(_signatureMeta);
    }
    if (data.containsKey('file_count')) {
      context.handle(
        _fileCountMeta,
        fileCount.isAcceptableOrUnknown(data['file_count']!, _fileCountMeta),
      );
    } else if (isInserting) {
      context.missing(_fileCountMeta);
    }
    if (data.containsKey('imported_at_ms')) {
      context.handle(
        _importedAtMsMeta,
        importedAtMs.isAcceptableOrUnknown(data['imported_at_ms']!, _importedAtMsMeta),
      );
    } else if (isInserting) {
      context.missing(_importedAtMsMeta);
    }
    if (data.containsKey('is_active')) {
      context.handle(
        _isActiveMeta,
        isActive.isAcceptableOrUnknown(data['is_active']!, _isActiveMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {version};
  @override
  PackMetaData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PackMetaData(
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}version'],
      )!,
      generatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}generated_at_ms'],
      )!,
      coverageFromMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}coverage_from_ms'],
      ),
      coverageToMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}coverage_to_ms'],
      ),
      signature: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}signature'],
      )!,
      fileCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}file_count'],
      )!,
      importedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}imported_at_ms'],
      )!,
      isActive: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_active'],
      )!,
    );
  }

  @override
  $PackMetaTable createAlias(String alias) {
    return $PackMetaTable(attachedDatabase, alias);
  }
}

class PackMetaData extends DataClass implements Insertable<PackMetaData> {
  /// manifest 的 `version`。ADR-0010 用的是日期字符串 `2026.11.01`
  /// （`ARCHITECTURE.md` §6 写成数字 `1`，以 ADR-0010 为准，见 TASKS T1.7 备注）。
  final String version;

  /// manifest 的 `generated_at`（毫秒）。
  final int generatedAtMs;

  /// `coverage.from`（毫秒）。null = manifest 没写覆盖区间。
  final int? coverageFromMs;

  /// `coverage.to`（毫秒）。null 同上。
  final int? coverageToMs;

  /// manifest 的 `signature`（base64 原文），留着是为了排障时比对。
  final String signature;

  /// manifest `files[]` 的条目数，用来快速判断包是否下载完整。
  final int fileCount;

  /// 本地导入完成的时刻（毫秒）。
  final int importedAtMs;

  /// 当前生效的包。同一时刻最多一行为 true。
  final bool isActive;
  const PackMetaData({
    required this.version,
    required this.generatedAtMs,
    this.coverageFromMs,
    this.coverageToMs,
    required this.signature,
    required this.fileCount,
    required this.importedAtMs,
    required this.isActive,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['version'] = Variable<String>(version);
    map['generated_at_ms'] = Variable<int>(generatedAtMs);
    if (!nullToAbsent || coverageFromMs != null) {
      map['coverage_from_ms'] = Variable<int>(coverageFromMs);
    }
    if (!nullToAbsent || coverageToMs != null) {
      map['coverage_to_ms'] = Variable<int>(coverageToMs);
    }
    map['signature'] = Variable<String>(signature);
    map['file_count'] = Variable<int>(fileCount);
    map['imported_at_ms'] = Variable<int>(importedAtMs);
    map['is_active'] = Variable<bool>(isActive);
    return map;
  }

  PackMetaCompanion toCompanion(bool nullToAbsent) {
    return PackMetaCompanion(
      version: Value(version),
      generatedAtMs: Value(generatedAtMs),
      coverageFromMs: coverageFromMs == null && nullToAbsent
          ? const Value.absent()
          : Value(coverageFromMs),
      coverageToMs: coverageToMs == null && nullToAbsent
          ? const Value.absent()
          : Value(coverageToMs),
      signature: Value(signature),
      fileCount: Value(fileCount),
      importedAtMs: Value(importedAtMs),
      isActive: Value(isActive),
    );
  }

  factory PackMetaData.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PackMetaData(
      version: serializer.fromJson<String>(json['version']),
      generatedAtMs: serializer.fromJson<int>(json['generatedAtMs']),
      coverageFromMs: serializer.fromJson<int?>(json['coverageFromMs']),
      coverageToMs: serializer.fromJson<int?>(json['coverageToMs']),
      signature: serializer.fromJson<String>(json['signature']),
      fileCount: serializer.fromJson<int>(json['fileCount']),
      importedAtMs: serializer.fromJson<int>(json['importedAtMs']),
      isActive: serializer.fromJson<bool>(json['isActive']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'version': serializer.toJson<String>(version),
      'generatedAtMs': serializer.toJson<int>(generatedAtMs),
      'coverageFromMs': serializer.toJson<int?>(coverageFromMs),
      'coverageToMs': serializer.toJson<int?>(coverageToMs),
      'signature': serializer.toJson<String>(signature),
      'fileCount': serializer.toJson<int>(fileCount),
      'importedAtMs': serializer.toJson<int>(importedAtMs),
      'isActive': serializer.toJson<bool>(isActive),
    };
  }

  PackMetaData copyWith({
    String? version,
    int? generatedAtMs,
    Value<int?> coverageFromMs = const Value.absent(),
    Value<int?> coverageToMs = const Value.absent(),
    String? signature,
    int? fileCount,
    int? importedAtMs,
    bool? isActive,
  }) => PackMetaData(
    version: version ?? this.version,
    generatedAtMs: generatedAtMs ?? this.generatedAtMs,
    coverageFromMs: coverageFromMs.present ? coverageFromMs.value : this.coverageFromMs,
    coverageToMs: coverageToMs.present ? coverageToMs.value : this.coverageToMs,
    signature: signature ?? this.signature,
    fileCount: fileCount ?? this.fileCount,
    importedAtMs: importedAtMs ?? this.importedAtMs,
    isActive: isActive ?? this.isActive,
  );
  PackMetaData copyWithCompanion(PackMetaCompanion data) {
    return PackMetaData(
      version: data.version.present ? data.version.value : this.version,
      generatedAtMs: data.generatedAtMs.present ? data.generatedAtMs.value : this.generatedAtMs,
      coverageFromMs: data.coverageFromMs.present ? data.coverageFromMs.value : this.coverageFromMs,
      coverageToMs: data.coverageToMs.present ? data.coverageToMs.value : this.coverageToMs,
      signature: data.signature.present ? data.signature.value : this.signature,
      fileCount: data.fileCount.present ? data.fileCount.value : this.fileCount,
      importedAtMs: data.importedAtMs.present ? data.importedAtMs.value : this.importedAtMs,
      isActive: data.isActive.present ? data.isActive.value : this.isActive,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PackMetaData(')
          ..write('version: $version, ')
          ..write('generatedAtMs: $generatedAtMs, ')
          ..write('coverageFromMs: $coverageFromMs, ')
          ..write('coverageToMs: $coverageToMs, ')
          ..write('signature: $signature, ')
          ..write('fileCount: $fileCount, ')
          ..write('importedAtMs: $importedAtMs, ')
          ..write('isActive: $isActive')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    version,
    generatedAtMs,
    coverageFromMs,
    coverageToMs,
    signature,
    fileCount,
    importedAtMs,
    isActive,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PackMetaData &&
          other.version == this.version &&
          other.generatedAtMs == this.generatedAtMs &&
          other.coverageFromMs == this.coverageFromMs &&
          other.coverageToMs == this.coverageToMs &&
          other.signature == this.signature &&
          other.fileCount == this.fileCount &&
          other.importedAtMs == this.importedAtMs &&
          other.isActive == this.isActive);
}

class PackMetaCompanion extends UpdateCompanion<PackMetaData> {
  final Value<String> version;
  final Value<int> generatedAtMs;
  final Value<int?> coverageFromMs;
  final Value<int?> coverageToMs;
  final Value<String> signature;
  final Value<int> fileCount;
  final Value<int> importedAtMs;
  final Value<bool> isActive;
  final Value<int> rowid;
  const PackMetaCompanion({
    this.version = const Value.absent(),
    this.generatedAtMs = const Value.absent(),
    this.coverageFromMs = const Value.absent(),
    this.coverageToMs = const Value.absent(),
    this.signature = const Value.absent(),
    this.fileCount = const Value.absent(),
    this.importedAtMs = const Value.absent(),
    this.isActive = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PackMetaCompanion.insert({
    required String version,
    required int generatedAtMs,
    this.coverageFromMs = const Value.absent(),
    this.coverageToMs = const Value.absent(),
    required String signature,
    required int fileCount,
    required int importedAtMs,
    this.isActive = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : version = Value(version),
       generatedAtMs = Value(generatedAtMs),
       signature = Value(signature),
       fileCount = Value(fileCount),
       importedAtMs = Value(importedAtMs);
  static Insertable<PackMetaData> custom({
    Expression<String>? version,
    Expression<int>? generatedAtMs,
    Expression<int>? coverageFromMs,
    Expression<int>? coverageToMs,
    Expression<String>? signature,
    Expression<int>? fileCount,
    Expression<int>? importedAtMs,
    Expression<bool>? isActive,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (version != null) 'version': version,
      if (generatedAtMs != null) 'generated_at_ms': generatedAtMs,
      if (coverageFromMs != null) 'coverage_from_ms': coverageFromMs,
      if (coverageToMs != null) 'coverage_to_ms': coverageToMs,
      if (signature != null) 'signature': signature,
      if (fileCount != null) 'file_count': fileCount,
      if (importedAtMs != null) 'imported_at_ms': importedAtMs,
      if (isActive != null) 'is_active': isActive,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PackMetaCompanion copyWith({
    Value<String>? version,
    Value<int>? generatedAtMs,
    Value<int?>? coverageFromMs,
    Value<int?>? coverageToMs,
    Value<String>? signature,
    Value<int>? fileCount,
    Value<int>? importedAtMs,
    Value<bool>? isActive,
    Value<int>? rowid,
  }) {
    return PackMetaCompanion(
      version: version ?? this.version,
      generatedAtMs: generatedAtMs ?? this.generatedAtMs,
      coverageFromMs: coverageFromMs ?? this.coverageFromMs,
      coverageToMs: coverageToMs ?? this.coverageToMs,
      signature: signature ?? this.signature,
      fileCount: fileCount ?? this.fileCount,
      importedAtMs: importedAtMs ?? this.importedAtMs,
      isActive: isActive ?? this.isActive,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (version.present) {
      map['version'] = Variable<String>(version.value);
    }
    if (generatedAtMs.present) {
      map['generated_at_ms'] = Variable<int>(generatedAtMs.value);
    }
    if (coverageFromMs.present) {
      map['coverage_from_ms'] = Variable<int>(coverageFromMs.value);
    }
    if (coverageToMs.present) {
      map['coverage_to_ms'] = Variable<int>(coverageToMs.value);
    }
    if (signature.present) {
      map['signature'] = Variable<String>(signature.value);
    }
    if (fileCount.present) {
      map['file_count'] = Variable<int>(fileCount.value);
    }
    if (importedAtMs.present) {
      map['imported_at_ms'] = Variable<int>(importedAtMs.value);
    }
    if (isActive.present) {
      map['is_active'] = Variable<bool>(isActive.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PackMetaCompanion(')
          ..write('version: $version, ')
          ..write('generatedAtMs: $generatedAtMs, ')
          ..write('coverageFromMs: $coverageFromMs, ')
          ..write('coverageToMs: $coverageToMs, ')
          ..write('signature: $signature, ')
          ..write('fileCount: $fileCount, ')
          ..write('importedAtMs: $importedAtMs, ')
          ..write('isActive: $isActive, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PunctualityBucketsTable extends PunctualityBuckets
    with TableInfo<$PunctualityBucketsTable, PunctualityBucket> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PunctualityBucketsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _lineMeta = const VerificationMeta('line');
  @override
  late final GeneratedColumn<String> line = GeneratedColumn<String>(
    'line',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _directionMeta = const VerificationMeta('direction');
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _periodMeta = const VerificationMeta('period');
  @override
  late final GeneratedColumn<String> period = GeneratedColumn<String>(
    'period',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _samplesMeta = const VerificationMeta('samples');
  @override
  late final GeneratedColumn<int> samples = GeneratedColumn<int>(
    'samples',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _undecidedSamplesMeta = const VerificationMeta('undecidedSamples');
  @override
  late final GeneratedColumn<int> undecidedSamples = GeneratedColumn<int>(
    'undecided_samples',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _unmatchedSamplesMeta = const VerificationMeta('unmatchedSamples');
  @override
  late final GeneratedColumn<int> unmatchedSamples = GeneratedColumn<int>(
    'unmatched_samples',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _ambiguousSamplesMeta = const VerificationMeta('ambiguousSamples');
  @override
  late final GeneratedColumn<int> ambiguousSamples = GeneratedColumn<int>(
    'ambiguous_samples',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _onTimeRatioMeta = const VerificationMeta('onTimeRatio');
  @override
  late final GeneratedColumn<double> onTimeRatio = GeneratedColumn<double>(
    'on_time_ratio',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _medianDeviationSecondsMeta = const VerificationMeta(
    'medianDeviationSeconds',
  );
  @override
  late final GeneratedColumn<int> medianDeviationSeconds = GeneratedColumn<int>(
    'median_deviation_seconds',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _p90DeviationSecondsMeta = const VerificationMeta(
    'p90DeviationSeconds',
  );
  @override
  late final GeneratedColumn<int> p90DeviationSeconds = GeneratedColumn<int>(
    'p90_deviation_seconds',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    line,
    direction,
    period,
    samples,
    undecidedSamples,
    unmatchedSamples,
    ambiguousSamples,
    onTimeRatio,
    medianDeviationSeconds,
    p90DeviationSeconds,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'punctuality_buckets';
  @override
  VerificationContext validateIntegrity(
    Insertable<PunctualityBucket> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('line')) {
      context.handle(_lineMeta, line.isAcceptableOrUnknown(data['line']!, _lineMeta));
    } else if (isInserting) {
      context.missing(_lineMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('period')) {
      context.handle(_periodMeta, period.isAcceptableOrUnknown(data['period']!, _periodMeta));
    } else if (isInserting) {
      context.missing(_periodMeta);
    }
    if (data.containsKey('samples')) {
      context.handle(_samplesMeta, samples.isAcceptableOrUnknown(data['samples']!, _samplesMeta));
    } else if (isInserting) {
      context.missing(_samplesMeta);
    }
    if (data.containsKey('undecided_samples')) {
      context.handle(
        _undecidedSamplesMeta,
        undecidedSamples.isAcceptableOrUnknown(data['undecided_samples']!, _undecidedSamplesMeta),
      );
    }
    if (data.containsKey('unmatched_samples')) {
      context.handle(
        _unmatchedSamplesMeta,
        unmatchedSamples.isAcceptableOrUnknown(data['unmatched_samples']!, _unmatchedSamplesMeta),
      );
    }
    if (data.containsKey('ambiguous_samples')) {
      context.handle(
        _ambiguousSamplesMeta,
        ambiguousSamples.isAcceptableOrUnknown(data['ambiguous_samples']!, _ambiguousSamplesMeta),
      );
    }
    if (data.containsKey('on_time_ratio')) {
      context.handle(
        _onTimeRatioMeta,
        onTimeRatio.isAcceptableOrUnknown(data['on_time_ratio']!, _onTimeRatioMeta),
      );
    }
    if (data.containsKey('median_deviation_seconds')) {
      context.handle(
        _medianDeviationSecondsMeta,
        medianDeviationSeconds.isAcceptableOrUnknown(
          data['median_deviation_seconds']!,
          _medianDeviationSecondsMeta,
        ),
      );
    }
    if (data.containsKey('p90_deviation_seconds')) {
      context.handle(
        _p90DeviationSecondsMeta,
        p90DeviationSeconds.isAcceptableOrUnknown(
          data['p90_deviation_seconds']!,
          _p90DeviationSecondsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {line, direction, period};
  @override
  PunctualityBucket map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PunctualityBucket(
      line: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}line'])!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      period: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}period'],
      )!,
      samples: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}samples'],
      )!,
      undecidedSamples: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}undecided_samples'],
      )!,
      unmatchedSamples: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}unmatched_samples'],
      )!,
      ambiguousSamples: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ambiguous_samples'],
      )!,
      onTimeRatio: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}on_time_ratio'],
      ),
      medianDeviationSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}median_deviation_seconds'],
      ),
      p90DeviationSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}p90_deviation_seconds'],
      ),
    );
  }

  @override
  $PunctualityBucketsTable createAlias(String alias) {
    return $PunctualityBucketsTable(attachedDatabase, alias);
  }
}

class PunctualityBucket extends DataClass implements Insertable<PunctualityBucket> {
  /// 带「路」的线路名（包里的 `line`，与 `routes.name` 同源）。
  final String line;

  /// `upper` / `down`。
  final String direction;

  /// 时段标签原文，如 `06:00-10:00`（北京时间的固定四段）。
  final String period;

  /// 已判定样本数（= 比率的**分母**）。不含下面三个排除计数。
  final int samples;

  /// 偏差区间跨过阈值、无法判定的样本数。
  final int undecidedSamples;

  /// 配对容差内没有任何候选班次的样本数。
  final int unmatchedSamples;

  /// 容差内有多个候选班次的样本数。
  final int ambiguousSamples;

  /// 准点率 0.0–1.0。null = 样本不足。
  final double? onTimeRatio;

  /// 偏差中位数（秒，正数=晚到）。null = 样本不足。
  final int? medianDeviationSeconds;

  /// 偏差 P90（秒）。null = 样本不足。
  final int? p90DeviationSeconds;
  const PunctualityBucket({
    required this.line,
    required this.direction,
    required this.period,
    required this.samples,
    required this.undecidedSamples,
    required this.unmatchedSamples,
    required this.ambiguousSamples,
    this.onTimeRatio,
    this.medianDeviationSeconds,
    this.p90DeviationSeconds,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['line'] = Variable<String>(line);
    map['direction'] = Variable<String>(direction);
    map['period'] = Variable<String>(period);
    map['samples'] = Variable<int>(samples);
    map['undecided_samples'] = Variable<int>(undecidedSamples);
    map['unmatched_samples'] = Variable<int>(unmatchedSamples);
    map['ambiguous_samples'] = Variable<int>(ambiguousSamples);
    if (!nullToAbsent || onTimeRatio != null) {
      map['on_time_ratio'] = Variable<double>(onTimeRatio);
    }
    if (!nullToAbsent || medianDeviationSeconds != null) {
      map['median_deviation_seconds'] = Variable<int>(medianDeviationSeconds);
    }
    if (!nullToAbsent || p90DeviationSeconds != null) {
      map['p90_deviation_seconds'] = Variable<int>(p90DeviationSeconds);
    }
    return map;
  }

  PunctualityBucketsCompanion toCompanion(bool nullToAbsent) {
    return PunctualityBucketsCompanion(
      line: Value(line),
      direction: Value(direction),
      period: Value(period),
      samples: Value(samples),
      undecidedSamples: Value(undecidedSamples),
      unmatchedSamples: Value(unmatchedSamples),
      ambiguousSamples: Value(ambiguousSamples),
      onTimeRatio: onTimeRatio == null && nullToAbsent ? const Value.absent() : Value(onTimeRatio),
      medianDeviationSeconds: medianDeviationSeconds == null && nullToAbsent
          ? const Value.absent()
          : Value(medianDeviationSeconds),
      p90DeviationSeconds: p90DeviationSeconds == null && nullToAbsent
          ? const Value.absent()
          : Value(p90DeviationSeconds),
    );
  }

  factory PunctualityBucket.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PunctualityBucket(
      line: serializer.fromJson<String>(json['line']),
      direction: serializer.fromJson<String>(json['direction']),
      period: serializer.fromJson<String>(json['period']),
      samples: serializer.fromJson<int>(json['samples']),
      undecidedSamples: serializer.fromJson<int>(json['undecidedSamples']),
      unmatchedSamples: serializer.fromJson<int>(json['unmatchedSamples']),
      ambiguousSamples: serializer.fromJson<int>(json['ambiguousSamples']),
      onTimeRatio: serializer.fromJson<double?>(json['onTimeRatio']),
      medianDeviationSeconds: serializer.fromJson<int?>(json['medianDeviationSeconds']),
      p90DeviationSeconds: serializer.fromJson<int?>(json['p90DeviationSeconds']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'line': serializer.toJson<String>(line),
      'direction': serializer.toJson<String>(direction),
      'period': serializer.toJson<String>(period),
      'samples': serializer.toJson<int>(samples),
      'undecidedSamples': serializer.toJson<int>(undecidedSamples),
      'unmatchedSamples': serializer.toJson<int>(unmatchedSamples),
      'ambiguousSamples': serializer.toJson<int>(ambiguousSamples),
      'onTimeRatio': serializer.toJson<double?>(onTimeRatio),
      'medianDeviationSeconds': serializer.toJson<int?>(medianDeviationSeconds),
      'p90DeviationSeconds': serializer.toJson<int?>(p90DeviationSeconds),
    };
  }

  PunctualityBucket copyWith({
    String? line,
    String? direction,
    String? period,
    int? samples,
    int? undecidedSamples,
    int? unmatchedSamples,
    int? ambiguousSamples,
    Value<double?> onTimeRatio = const Value.absent(),
    Value<int?> medianDeviationSeconds = const Value.absent(),
    Value<int?> p90DeviationSeconds = const Value.absent(),
  }) => PunctualityBucket(
    line: line ?? this.line,
    direction: direction ?? this.direction,
    period: period ?? this.period,
    samples: samples ?? this.samples,
    undecidedSamples: undecidedSamples ?? this.undecidedSamples,
    unmatchedSamples: unmatchedSamples ?? this.unmatchedSamples,
    ambiguousSamples: ambiguousSamples ?? this.ambiguousSamples,
    onTimeRatio: onTimeRatio.present ? onTimeRatio.value : this.onTimeRatio,
    medianDeviationSeconds: medianDeviationSeconds.present
        ? medianDeviationSeconds.value
        : this.medianDeviationSeconds,
    p90DeviationSeconds: p90DeviationSeconds.present
        ? p90DeviationSeconds.value
        : this.p90DeviationSeconds,
  );
  PunctualityBucket copyWithCompanion(PunctualityBucketsCompanion data) {
    return PunctualityBucket(
      line: data.line.present ? data.line.value : this.line,
      direction: data.direction.present ? data.direction.value : this.direction,
      period: data.period.present ? data.period.value : this.period,
      samples: data.samples.present ? data.samples.value : this.samples,
      undecidedSamples: data.undecidedSamples.present
          ? data.undecidedSamples.value
          : this.undecidedSamples,
      unmatchedSamples: data.unmatchedSamples.present
          ? data.unmatchedSamples.value
          : this.unmatchedSamples,
      ambiguousSamples: data.ambiguousSamples.present
          ? data.ambiguousSamples.value
          : this.ambiguousSamples,
      onTimeRatio: data.onTimeRatio.present ? data.onTimeRatio.value : this.onTimeRatio,
      medianDeviationSeconds: data.medianDeviationSeconds.present
          ? data.medianDeviationSeconds.value
          : this.medianDeviationSeconds,
      p90DeviationSeconds: data.p90DeviationSeconds.present
          ? data.p90DeviationSeconds.value
          : this.p90DeviationSeconds,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PunctualityBucket(')
          ..write('line: $line, ')
          ..write('direction: $direction, ')
          ..write('period: $period, ')
          ..write('samples: $samples, ')
          ..write('undecidedSamples: $undecidedSamples, ')
          ..write('unmatchedSamples: $unmatchedSamples, ')
          ..write('ambiguousSamples: $ambiguousSamples, ')
          ..write('onTimeRatio: $onTimeRatio, ')
          ..write('medianDeviationSeconds: $medianDeviationSeconds, ')
          ..write('p90DeviationSeconds: $p90DeviationSeconds')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    line,
    direction,
    period,
    samples,
    undecidedSamples,
    unmatchedSamples,
    ambiguousSamples,
    onTimeRatio,
    medianDeviationSeconds,
    p90DeviationSeconds,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PunctualityBucket &&
          other.line == this.line &&
          other.direction == this.direction &&
          other.period == this.period &&
          other.samples == this.samples &&
          other.undecidedSamples == this.undecidedSamples &&
          other.unmatchedSamples == this.unmatchedSamples &&
          other.ambiguousSamples == this.ambiguousSamples &&
          other.onTimeRatio == this.onTimeRatio &&
          other.medianDeviationSeconds == this.medianDeviationSeconds &&
          other.p90DeviationSeconds == this.p90DeviationSeconds);
}

class PunctualityBucketsCompanion extends UpdateCompanion<PunctualityBucket> {
  final Value<String> line;
  final Value<String> direction;
  final Value<String> period;
  final Value<int> samples;
  final Value<int> undecidedSamples;
  final Value<int> unmatchedSamples;
  final Value<int> ambiguousSamples;
  final Value<double?> onTimeRatio;
  final Value<int?> medianDeviationSeconds;
  final Value<int?> p90DeviationSeconds;
  final Value<int> rowid;
  const PunctualityBucketsCompanion({
    this.line = const Value.absent(),
    this.direction = const Value.absent(),
    this.period = const Value.absent(),
    this.samples = const Value.absent(),
    this.undecidedSamples = const Value.absent(),
    this.unmatchedSamples = const Value.absent(),
    this.ambiguousSamples = const Value.absent(),
    this.onTimeRatio = const Value.absent(),
    this.medianDeviationSeconds = const Value.absent(),
    this.p90DeviationSeconds = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PunctualityBucketsCompanion.insert({
    required String line,
    required String direction,
    required String period,
    required int samples,
    this.undecidedSamples = const Value.absent(),
    this.unmatchedSamples = const Value.absent(),
    this.ambiguousSamples = const Value.absent(),
    this.onTimeRatio = const Value.absent(),
    this.medianDeviationSeconds = const Value.absent(),
    this.p90DeviationSeconds = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : line = Value(line),
       direction = Value(direction),
       period = Value(period),
       samples = Value(samples);
  static Insertable<PunctualityBucket> custom({
    Expression<String>? line,
    Expression<String>? direction,
    Expression<String>? period,
    Expression<int>? samples,
    Expression<int>? undecidedSamples,
    Expression<int>? unmatchedSamples,
    Expression<int>? ambiguousSamples,
    Expression<double>? onTimeRatio,
    Expression<int>? medianDeviationSeconds,
    Expression<int>? p90DeviationSeconds,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (line != null) 'line': line,
      if (direction != null) 'direction': direction,
      if (period != null) 'period': period,
      if (samples != null) 'samples': samples,
      if (undecidedSamples != null) 'undecided_samples': undecidedSamples,
      if (unmatchedSamples != null) 'unmatched_samples': unmatchedSamples,
      if (ambiguousSamples != null) 'ambiguous_samples': ambiguousSamples,
      if (onTimeRatio != null) 'on_time_ratio': onTimeRatio,
      if (medianDeviationSeconds != null) 'median_deviation_seconds': medianDeviationSeconds,
      if (p90DeviationSeconds != null) 'p90_deviation_seconds': p90DeviationSeconds,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PunctualityBucketsCompanion copyWith({
    Value<String>? line,
    Value<String>? direction,
    Value<String>? period,
    Value<int>? samples,
    Value<int>? undecidedSamples,
    Value<int>? unmatchedSamples,
    Value<int>? ambiguousSamples,
    Value<double?>? onTimeRatio,
    Value<int?>? medianDeviationSeconds,
    Value<int?>? p90DeviationSeconds,
    Value<int>? rowid,
  }) {
    return PunctualityBucketsCompanion(
      line: line ?? this.line,
      direction: direction ?? this.direction,
      period: period ?? this.period,
      samples: samples ?? this.samples,
      undecidedSamples: undecidedSamples ?? this.undecidedSamples,
      unmatchedSamples: unmatchedSamples ?? this.unmatchedSamples,
      ambiguousSamples: ambiguousSamples ?? this.ambiguousSamples,
      onTimeRatio: onTimeRatio ?? this.onTimeRatio,
      medianDeviationSeconds: medianDeviationSeconds ?? this.medianDeviationSeconds,
      p90DeviationSeconds: p90DeviationSeconds ?? this.p90DeviationSeconds,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (line.present) {
      map['line'] = Variable<String>(line.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (period.present) {
      map['period'] = Variable<String>(period.value);
    }
    if (samples.present) {
      map['samples'] = Variable<int>(samples.value);
    }
    if (undecidedSamples.present) {
      map['undecided_samples'] = Variable<int>(undecidedSamples.value);
    }
    if (unmatchedSamples.present) {
      map['unmatched_samples'] = Variable<int>(unmatchedSamples.value);
    }
    if (ambiguousSamples.present) {
      map['ambiguous_samples'] = Variable<int>(ambiguousSamples.value);
    }
    if (onTimeRatio.present) {
      map['on_time_ratio'] = Variable<double>(onTimeRatio.value);
    }
    if (medianDeviationSeconds.present) {
      map['median_deviation_seconds'] = Variable<int>(medianDeviationSeconds.value);
    }
    if (p90DeviationSeconds.present) {
      map['p90_deviation_seconds'] = Variable<int>(p90DeviationSeconds.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PunctualityBucketsCompanion(')
          ..write('line: $line, ')
          ..write('direction: $direction, ')
          ..write('period: $period, ')
          ..write('samples: $samples, ')
          ..write('undecidedSamples: $undecidedSamples, ')
          ..write('unmatchedSamples: $unmatchedSamples, ')
          ..write('ambiguousSamples: $ambiguousSamples, ')
          ..write('onTimeRatio: $onTimeRatio, ')
          ..write('medianDeviationSeconds: $medianDeviationSeconds, ')
          ..write('p90DeviationSeconds: $p90DeviationSeconds, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AttendanceDaysTable extends AttendanceDays
    with TableInfo<$AttendanceDaysTable, AttendanceDay> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AttendanceDaysTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _lineMeta = const VerificationMeta('line');
  @override
  late final GeneratedColumn<String> line = GeneratedColumn<String>(
    'line',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _directionMeta = const VerificationMeta('direction');
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<String> date = GeneratedColumn<String>(
    'date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _vehiclesMeta = const VerificationMeta('vehicles');
  @override
  late final GeneratedColumn<int> vehicles = GeneratedColumn<int>(
    'vehicles',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _observationsMeta = const VerificationMeta('observations');
  @override
  late final GeneratedColumn<int> observations = GeneratedColumn<int>(
    'observations',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [line, direction, date, vehicles, observations];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'attendance_days';
  @override
  VerificationContext validateIntegrity(
    Insertable<AttendanceDay> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('line')) {
      context.handle(_lineMeta, line.isAcceptableOrUnknown(data['line']!, _lineMeta));
    } else if (isInserting) {
      context.missing(_lineMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('date')) {
      context.handle(_dateMeta, date.isAcceptableOrUnknown(data['date']!, _dateMeta));
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('vehicles')) {
      context.handle(
        _vehiclesMeta,
        vehicles.isAcceptableOrUnknown(data['vehicles']!, _vehiclesMeta),
      );
    } else if (isInserting) {
      context.missing(_vehiclesMeta);
    }
    if (data.containsKey('observations')) {
      context.handle(
        _observationsMeta,
        observations.isAcceptableOrUnknown(data['observations']!, _observationsMeta),
      );
    } else if (isInserting) {
      context.missing(_observationsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {line, direction, date};
  @override
  AttendanceDay map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AttendanceDay(
      line: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}line'])!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      date: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}date'])!,
      vehicles: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}vehicles'],
      )!,
      observations: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}observations'],
      )!,
    );
  }

  @override
  $AttendanceDaysTable createAlias(String alias) {
    return $AttendanceDaysTable(attachedDatabase, alias);
  }
}

class AttendanceDay extends DataClass implements Insertable<AttendanceDay> {
  final String line;
  final String direction;

  /// 日历日期，`yyyy-mm-dd`。**不用毫秒**：这是一个没有时区的日历日，
  /// 存成毫秒就必须选一个时区来解释它，而「2026-10-01 这一天」在任何时区
  /// 都是同一天。表里其它 `*_ms` 列都是**时刻**，不是日历日。
  final String date;

  /// 当天被观测到的不同车号数。
  final int vehicles;

  /// 当天该方向的观测条数。
  final int observations;
  const AttendanceDay({
    required this.line,
    required this.direction,
    required this.date,
    required this.vehicles,
    required this.observations,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['line'] = Variable<String>(line);
    map['direction'] = Variable<String>(direction);
    map['date'] = Variable<String>(date);
    map['vehicles'] = Variable<int>(vehicles);
    map['observations'] = Variable<int>(observations);
    return map;
  }

  AttendanceDaysCompanion toCompanion(bool nullToAbsent) {
    return AttendanceDaysCompanion(
      line: Value(line),
      direction: Value(direction),
      date: Value(date),
      vehicles: Value(vehicles),
      observations: Value(observations),
    );
  }

  factory AttendanceDay.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AttendanceDay(
      line: serializer.fromJson<String>(json['line']),
      direction: serializer.fromJson<String>(json['direction']),
      date: serializer.fromJson<String>(json['date']),
      vehicles: serializer.fromJson<int>(json['vehicles']),
      observations: serializer.fromJson<int>(json['observations']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'line': serializer.toJson<String>(line),
      'direction': serializer.toJson<String>(direction),
      'date': serializer.toJson<String>(date),
      'vehicles': serializer.toJson<int>(vehicles),
      'observations': serializer.toJson<int>(observations),
    };
  }

  AttendanceDay copyWith({
    String? line,
    String? direction,
    String? date,
    int? vehicles,
    int? observations,
  }) => AttendanceDay(
    line: line ?? this.line,
    direction: direction ?? this.direction,
    date: date ?? this.date,
    vehicles: vehicles ?? this.vehicles,
    observations: observations ?? this.observations,
  );
  AttendanceDay copyWithCompanion(AttendanceDaysCompanion data) {
    return AttendanceDay(
      line: data.line.present ? data.line.value : this.line,
      direction: data.direction.present ? data.direction.value : this.direction,
      date: data.date.present ? data.date.value : this.date,
      vehicles: data.vehicles.present ? data.vehicles.value : this.vehicles,
      observations: data.observations.present ? data.observations.value : this.observations,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AttendanceDay(')
          ..write('line: $line, ')
          ..write('direction: $direction, ')
          ..write('date: $date, ')
          ..write('vehicles: $vehicles, ')
          ..write('observations: $observations')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(line, direction, date, vehicles, observations);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AttendanceDay &&
          other.line == this.line &&
          other.direction == this.direction &&
          other.date == this.date &&
          other.vehicles == this.vehicles &&
          other.observations == this.observations);
}

class AttendanceDaysCompanion extends UpdateCompanion<AttendanceDay> {
  final Value<String> line;
  final Value<String> direction;
  final Value<String> date;
  final Value<int> vehicles;
  final Value<int> observations;
  final Value<int> rowid;
  const AttendanceDaysCompanion({
    this.line = const Value.absent(),
    this.direction = const Value.absent(),
    this.date = const Value.absent(),
    this.vehicles = const Value.absent(),
    this.observations = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AttendanceDaysCompanion.insert({
    required String line,
    required String direction,
    required String date,
    required int vehicles,
    required int observations,
    this.rowid = const Value.absent(),
  }) : line = Value(line),
       direction = Value(direction),
       date = Value(date),
       vehicles = Value(vehicles),
       observations = Value(observations);
  static Insertable<AttendanceDay> custom({
    Expression<String>? line,
    Expression<String>? direction,
    Expression<String>? date,
    Expression<int>? vehicles,
    Expression<int>? observations,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (line != null) 'line': line,
      if (direction != null) 'direction': direction,
      if (date != null) 'date': date,
      if (vehicles != null) 'vehicles': vehicles,
      if (observations != null) 'observations': observations,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AttendanceDaysCompanion copyWith({
    Value<String>? line,
    Value<String>? direction,
    Value<String>? date,
    Value<int>? vehicles,
    Value<int>? observations,
    Value<int>? rowid,
  }) {
    return AttendanceDaysCompanion(
      line: line ?? this.line,
      direction: direction ?? this.direction,
      date: date ?? this.date,
      vehicles: vehicles ?? this.vehicles,
      observations: observations ?? this.observations,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (line.present) {
      map['line'] = Variable<String>(line.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (date.present) {
      map['date'] = Variable<String>(date.value);
    }
    if (vehicles.present) {
      map['vehicles'] = Variable<int>(vehicles.value);
    }
    if (observations.present) {
      map['observations'] = Variable<int>(observations.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AttendanceDaysCompanion(')
          ..write('line: $line, ')
          ..write('direction: $direction, ')
          ..write('date: $date, ')
          ..write('vehicles: $vehicles, ')
          ..write('observations: $observations, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AttendanceSummariesTable extends AttendanceSummaries
    with TableInfo<$AttendanceSummariesTable, AttendanceSummary> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AttendanceSummariesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _lineMeta = const VerificationMeta('line');
  @override
  late final GeneratedColumn<String> line = GeneratedColumn<String>(
    'line',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _directionMeta = const VerificationMeta('direction');
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _medianVehiclesPerDayMeta = const VerificationMeta(
    'medianVehiclesPerDay',
  );
  @override
  late final GeneratedColumn<int> medianVehiclesPerDay = GeneratedColumn<int>(
    'median_vehicles_per_day',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [line, direction, medianVehiclesPerDay];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'attendance_summaries';
  @override
  VerificationContext validateIntegrity(
    Insertable<AttendanceSummary> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('line')) {
      context.handle(_lineMeta, line.isAcceptableOrUnknown(data['line']!, _lineMeta));
    } else if (isInserting) {
      context.missing(_lineMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('median_vehicles_per_day')) {
      context.handle(
        _medianVehiclesPerDayMeta,
        medianVehiclesPerDay.isAcceptableOrUnknown(
          data['median_vehicles_per_day']!,
          _medianVehiclesPerDayMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {line, direction};
  @override
  AttendanceSummary map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AttendanceSummary(
      line: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}line'])!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      medianVehiclesPerDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}median_vehicles_per_day'],
      ),
    );
  }

  @override
  $AttendanceSummariesTable createAlias(String alias) {
    return $AttendanceSummariesTable(attachedDatabase, alias);
  }
}

class AttendanceSummary extends DataClass implements Insertable<AttendanceSummary> {
  final String line;
  final String direction;

  /// 有观测日期上取的中位数。null = 该方向没有任何有观测的日期。
  final int? medianVehiclesPerDay;
  const AttendanceSummary({required this.line, required this.direction, this.medianVehiclesPerDay});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['line'] = Variable<String>(line);
    map['direction'] = Variable<String>(direction);
    if (!nullToAbsent || medianVehiclesPerDay != null) {
      map['median_vehicles_per_day'] = Variable<int>(medianVehiclesPerDay);
    }
    return map;
  }

  AttendanceSummariesCompanion toCompanion(bool nullToAbsent) {
    return AttendanceSummariesCompanion(
      line: Value(line),
      direction: Value(direction),
      medianVehiclesPerDay: medianVehiclesPerDay == null && nullToAbsent
          ? const Value.absent()
          : Value(medianVehiclesPerDay),
    );
  }

  factory AttendanceSummary.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AttendanceSummary(
      line: serializer.fromJson<String>(json['line']),
      direction: serializer.fromJson<String>(json['direction']),
      medianVehiclesPerDay: serializer.fromJson<int?>(json['medianVehiclesPerDay']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'line': serializer.toJson<String>(line),
      'direction': serializer.toJson<String>(direction),
      'medianVehiclesPerDay': serializer.toJson<int?>(medianVehiclesPerDay),
    };
  }

  AttendanceSummary copyWith({
    String? line,
    String? direction,
    Value<int?> medianVehiclesPerDay = const Value.absent(),
  }) => AttendanceSummary(
    line: line ?? this.line,
    direction: direction ?? this.direction,
    medianVehiclesPerDay: medianVehiclesPerDay.present
        ? medianVehiclesPerDay.value
        : this.medianVehiclesPerDay,
  );
  AttendanceSummary copyWithCompanion(AttendanceSummariesCompanion data) {
    return AttendanceSummary(
      line: data.line.present ? data.line.value : this.line,
      direction: data.direction.present ? data.direction.value : this.direction,
      medianVehiclesPerDay: data.medianVehiclesPerDay.present
          ? data.medianVehiclesPerDay.value
          : this.medianVehiclesPerDay,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AttendanceSummary(')
          ..write('line: $line, ')
          ..write('direction: $direction, ')
          ..write('medianVehiclesPerDay: $medianVehiclesPerDay')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(line, direction, medianVehiclesPerDay);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AttendanceSummary &&
          other.line == this.line &&
          other.direction == this.direction &&
          other.medianVehiclesPerDay == this.medianVehiclesPerDay);
}

class AttendanceSummariesCompanion extends UpdateCompanion<AttendanceSummary> {
  final Value<String> line;
  final Value<String> direction;
  final Value<int?> medianVehiclesPerDay;
  final Value<int> rowid;
  const AttendanceSummariesCompanion({
    this.line = const Value.absent(),
    this.direction = const Value.absent(),
    this.medianVehiclesPerDay = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AttendanceSummariesCompanion.insert({
    required String line,
    required String direction,
    this.medianVehiclesPerDay = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : line = Value(line),
       direction = Value(direction);
  static Insertable<AttendanceSummary> custom({
    Expression<String>? line,
    Expression<String>? direction,
    Expression<int>? medianVehiclesPerDay,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (line != null) 'line': line,
      if (direction != null) 'direction': direction,
      if (medianVehiclesPerDay != null) 'median_vehicles_per_day': medianVehiclesPerDay,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AttendanceSummariesCompanion copyWith({
    Value<String>? line,
    Value<String>? direction,
    Value<int?>? medianVehiclesPerDay,
    Value<int>? rowid,
  }) {
    return AttendanceSummariesCompanion(
      line: line ?? this.line,
      direction: direction ?? this.direction,
      medianVehiclesPerDay: medianVehiclesPerDay ?? this.medianVehiclesPerDay,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (line.present) {
      map['line'] = Variable<String>(line.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (medianVehiclesPerDay.present) {
      map['median_vehicles_per_day'] = Variable<int>(medianVehiclesPerDay.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AttendanceSummariesCompanion(')
          ..write('line: $line, ')
          ..write('direction: $direction, ')
          ..write('medianVehiclesPerDay: $medianVehiclesPerDay, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CompareEntriesTable extends CompareEntries
    with TableInfo<$CompareEntriesTable, CompareEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CompareEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _routeIdMeta = const VerificationMeta('routeId');
  @override
  late final GeneratedColumn<String> routeId = GeneratedColumn<String>(
    'route_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _directionMeta = const VerificationMeta('direction');
  @override
  late final GeneratedColumn<String> direction = GeneratedColumn<String>(
    'direction',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _slotMeta = const VerificationMeta('slot');
  @override
  late final GeneratedColumn<int> slot = GeneratedColumn<int>(
    'slot',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _colorVariantMeta = const VerificationMeta('colorVariant');
  @override
  late final GeneratedColumn<int> colorVariant = GeneratedColumn<int>(
    'color_variant',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _visibleMeta = const VerificationMeta('visible');
  @override
  late final GeneratedColumn<bool> visible = GeneratedColumn<bool>(
    'visible',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways('CHECK ("visible" IN (0, 1))'),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _addedAtMsMeta = const VerificationMeta('addedAtMs');
  @override
  late final GeneratedColumn<int> addedAtMs = GeneratedColumn<int>(
    'added_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    routeId,
    direction,
    slot,
    colorVariant,
    visible,
    addedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'compare_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<CompareEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('route_id')) {
      context.handle(_routeIdMeta, routeId.isAcceptableOrUnknown(data['route_id']!, _routeIdMeta));
    } else if (isInserting) {
      context.missing(_routeIdMeta);
    }
    if (data.containsKey('direction')) {
      context.handle(
        _directionMeta,
        direction.isAcceptableOrUnknown(data['direction']!, _directionMeta),
      );
    } else if (isInserting) {
      context.missing(_directionMeta);
    }
    if (data.containsKey('slot')) {
      context.handle(_slotMeta, slot.isAcceptableOrUnknown(data['slot']!, _slotMeta));
    } else if (isInserting) {
      context.missing(_slotMeta);
    }
    if (data.containsKey('color_variant')) {
      context.handle(
        _colorVariantMeta,
        colorVariant.isAcceptableOrUnknown(data['color_variant']!, _colorVariantMeta),
      );
    }
    if (data.containsKey('visible')) {
      context.handle(_visibleMeta, visible.isAcceptableOrUnknown(data['visible']!, _visibleMeta));
    }
    if (data.containsKey('added_at_ms')) {
      context.handle(
        _addedAtMsMeta,
        addedAtMs.isAcceptableOrUnknown(data['added_at_ms']!, _addedAtMsMeta),
      );
    } else if (isInserting) {
      context.missing(_addedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {routeId, direction};
  @override
  CompareEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CompareEntry(
      routeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}route_id'],
      )!,
      direction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}direction'],
      )!,
      slot: attachedDatabase.typeMapping.read(DriftSqlType.int, data['${effectivePrefix}slot'])!,
      colorVariant: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}color_variant'],
      )!,
      visible: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}visible'],
      )!,
      addedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}added_at_ms'],
      )!,
    );
  }

  @override
  $CompareEntriesTable createAlias(String alias) {
    return $CompareEntriesTable(attachedDatabase, alias);
  }
}

class CompareEntry extends DataClass implements Insertable<CompareEntry> {
  /// 线路 id。与 `Routes.id` 同一口径（上游 `routeId`，缺失时是线路名兜底值）。
  final String routeId;

  /// 方向，存 `Direction` 的枚举名（`upper` / `down`）。
  ///
  /// 不存上游的 `"1"` / `"2"`：那是请求参数的编码，不是本项目的值域；
  /// 读取侧用 `Direction.values.byName` 严格解析，表外值直接抛错而不是
  /// 悄悄回落到上行（AGENTS.md R2）。
  final String direction;

  /// 槽位 0..4。0 是最上面那条，同时决定线型。
  final int slot;

  /// 撞色时用的深色变体序号：0 = 基础色，1..3 = 第 1/2/3 档加深。
  ///
  /// 存序号而不是 `#B71C1C` 这样的色值：色值属于设计系统，改配色时不应该
  /// 需要迁移数据；序号是「这条线路在它那个槽位里是第几个撞上来的」这个
  /// 稳定事实。
  final int colorVariant;

  /// 是否可见。false = 被 👁 隐藏，仍在对比集合里。
  final bool visible;

  /// 加入对比的时刻（毫秒）。只用于排障与「最近加入」的稳定顺序，
  /// **不是**展示顺序 —— 展示顺序看 `slot`。
  final int addedAtMs;
  const CompareEntry({
    required this.routeId,
    required this.direction,
    required this.slot,
    required this.colorVariant,
    required this.visible,
    required this.addedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['route_id'] = Variable<String>(routeId);
    map['direction'] = Variable<String>(direction);
    map['slot'] = Variable<int>(slot);
    map['color_variant'] = Variable<int>(colorVariant);
    map['visible'] = Variable<bool>(visible);
    map['added_at_ms'] = Variable<int>(addedAtMs);
    return map;
  }

  CompareEntriesCompanion toCompanion(bool nullToAbsent) {
    return CompareEntriesCompanion(
      routeId: Value(routeId),
      direction: Value(direction),
      slot: Value(slot),
      colorVariant: Value(colorVariant),
      visible: Value(visible),
      addedAtMs: Value(addedAtMs),
    );
  }

  factory CompareEntry.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CompareEntry(
      routeId: serializer.fromJson<String>(json['routeId']),
      direction: serializer.fromJson<String>(json['direction']),
      slot: serializer.fromJson<int>(json['slot']),
      colorVariant: serializer.fromJson<int>(json['colorVariant']),
      visible: serializer.fromJson<bool>(json['visible']),
      addedAtMs: serializer.fromJson<int>(json['addedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'routeId': serializer.toJson<String>(routeId),
      'direction': serializer.toJson<String>(direction),
      'slot': serializer.toJson<int>(slot),
      'colorVariant': serializer.toJson<int>(colorVariant),
      'visible': serializer.toJson<bool>(visible),
      'addedAtMs': serializer.toJson<int>(addedAtMs),
    };
  }

  CompareEntry copyWith({
    String? routeId,
    String? direction,
    int? slot,
    int? colorVariant,
    bool? visible,
    int? addedAtMs,
  }) => CompareEntry(
    routeId: routeId ?? this.routeId,
    direction: direction ?? this.direction,
    slot: slot ?? this.slot,
    colorVariant: colorVariant ?? this.colorVariant,
    visible: visible ?? this.visible,
    addedAtMs: addedAtMs ?? this.addedAtMs,
  );
  CompareEntry copyWithCompanion(CompareEntriesCompanion data) {
    return CompareEntry(
      routeId: data.routeId.present ? data.routeId.value : this.routeId,
      direction: data.direction.present ? data.direction.value : this.direction,
      slot: data.slot.present ? data.slot.value : this.slot,
      colorVariant: data.colorVariant.present ? data.colorVariant.value : this.colorVariant,
      visible: data.visible.present ? data.visible.value : this.visible,
      addedAtMs: data.addedAtMs.present ? data.addedAtMs.value : this.addedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CompareEntry(')
          ..write('routeId: $routeId, ')
          ..write('direction: $direction, ')
          ..write('slot: $slot, ')
          ..write('colorVariant: $colorVariant, ')
          ..write('visible: $visible, ')
          ..write('addedAtMs: $addedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(routeId, direction, slot, colorVariant, visible, addedAtMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CompareEntry &&
          other.routeId == this.routeId &&
          other.direction == this.direction &&
          other.slot == this.slot &&
          other.colorVariant == this.colorVariant &&
          other.visible == this.visible &&
          other.addedAtMs == this.addedAtMs);
}

class CompareEntriesCompanion extends UpdateCompanion<CompareEntry> {
  final Value<String> routeId;
  final Value<String> direction;
  final Value<int> slot;
  final Value<int> colorVariant;
  final Value<bool> visible;
  final Value<int> addedAtMs;
  final Value<int> rowid;
  const CompareEntriesCompanion({
    this.routeId = const Value.absent(),
    this.direction = const Value.absent(),
    this.slot = const Value.absent(),
    this.colorVariant = const Value.absent(),
    this.visible = const Value.absent(),
    this.addedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CompareEntriesCompanion.insert({
    required String routeId,
    required String direction,
    required int slot,
    this.colorVariant = const Value.absent(),
    this.visible = const Value.absent(),
    required int addedAtMs,
    this.rowid = const Value.absent(),
  }) : routeId = Value(routeId),
       direction = Value(direction),
       slot = Value(slot),
       addedAtMs = Value(addedAtMs);
  static Insertable<CompareEntry> custom({
    Expression<String>? routeId,
    Expression<String>? direction,
    Expression<int>? slot,
    Expression<int>? colorVariant,
    Expression<bool>? visible,
    Expression<int>? addedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (routeId != null) 'route_id': routeId,
      if (direction != null) 'direction': direction,
      if (slot != null) 'slot': slot,
      if (colorVariant != null) 'color_variant': colorVariant,
      if (visible != null) 'visible': visible,
      if (addedAtMs != null) 'added_at_ms': addedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CompareEntriesCompanion copyWith({
    Value<String>? routeId,
    Value<String>? direction,
    Value<int>? slot,
    Value<int>? colorVariant,
    Value<bool>? visible,
    Value<int>? addedAtMs,
    Value<int>? rowid,
  }) {
    return CompareEntriesCompanion(
      routeId: routeId ?? this.routeId,
      direction: direction ?? this.direction,
      slot: slot ?? this.slot,
      colorVariant: colorVariant ?? this.colorVariant,
      visible: visible ?? this.visible,
      addedAtMs: addedAtMs ?? this.addedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (routeId.present) {
      map['route_id'] = Variable<String>(routeId.value);
    }
    if (direction.present) {
      map['direction'] = Variable<String>(direction.value);
    }
    if (slot.present) {
      map['slot'] = Variable<int>(slot.value);
    }
    if (colorVariant.present) {
      map['color_variant'] = Variable<int>(colorVariant.value);
    }
    if (visible.present) {
      map['visible'] = Variable<bool>(visible.value);
    }
    if (addedAtMs.present) {
      map['added_at_ms'] = Variable<int>(addedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CompareEntriesCompanion(')
          ..write('routeId: $routeId, ')
          ..write('direction: $direction, ')
          ..write('slot: $slot, ')
          ..write('colorVariant: $colorVariant, ')
          ..write('visible: $visible, ')
          ..write('addedAtMs: $addedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AppPrefsTable extends AppPrefs with TableInfo<$AppPrefsTable, AppPref> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppPrefsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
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
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_prefs';
  @override
  VerificationContext validateIntegrity(Insertable<AppPref> instance, {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(_keyMeta, key.isAcceptableOrUnknown(data['key']!, _keyMeta));
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(_valueMeta, value.isAcceptableOrUnknown(data['value']!, _valueMeta));
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  AppPref map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppPref(
      key: attachedDatabase.typeMapping.read(DriftSqlType.string, data['${effectivePrefix}key'])!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $AppPrefsTable createAlias(String alias) {
    return $AppPrefsTable(attachedDatabase, alias);
  }
}

class AppPref extends DataClass implements Insertable<AppPref> {
  /// 偏好键，全项目唯一。建议用 `<域>.<项>` 形式（如 `theme.mode`）。
  final String key;

  /// 偏好值的文本形式。**缺失就是没有这一行**，不要写空字符串当默认值：
  /// 「没设置过」与「设置成空」是两件事（AGENTS.md R2）。
  final String value;
  const AppPref({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  AppPrefsCompanion toCompanion(bool nullToAbsent) {
    return AppPrefsCompanion(key: Value(key), value: Value(value));
  }

  factory AppPref.fromJson(Map<String, dynamic> json, {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppPref(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  AppPref copyWith({String? key, String? value}) =>
      AppPref(key: key ?? this.key, value: value ?? this.value);
  AppPref copyWithCompanion(AppPrefsCompanion data) {
    return AppPref(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppPref(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppPref && other.key == this.key && other.value == this.value);
}

class AppPrefsCompanion extends UpdateCompanion<AppPref> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const AppPrefsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AppPrefsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<AppPref> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AppPrefsCompanion copyWith({Value<String>? key, Value<String>? value, Value<int>? rowid}) {
    return AppPrefsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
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
    return (StringBuffer('AppPrefsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $RoutesTable routes = $RoutesTable(this);
  late final $RouteDirectionsTable routeDirections = $RouteDirectionsTable(this);
  late final $StopsTable stops = $StopsTable(this);
  late final $RouteStopsTable routeStops = $RouteStopsTable(this);
  late final $RoutePolylinesTable routePolylines = $RoutePolylinesTable(this);
  late final $MetroLinksTable metroLinks = $MetroLinksTable(this);
  late final $RouteFaresTable routeFares = $RouteFaresTable(this);
  late final $FavoritesTable favorites = $FavoritesTable(this);
  late final $VehicleCacheTable vehicleCache = $VehicleCacheTable(this);
  late final $EtaHistoryTable etaHistory = $EtaHistoryTable(this);
  late final $PackMetaTable packMeta = $PackMetaTable(this);
  late final $PunctualityBucketsTable punctualityBuckets = $PunctualityBucketsTable(this);
  late final $AttendanceDaysTable attendanceDays = $AttendanceDaysTable(this);
  late final $AttendanceSummariesTable attendanceSummaries = $AttendanceSummariesTable(this);
  late final $CompareEntriesTable compareEntries = $CompareEntriesTable(this);
  late final $AppPrefsTable appPrefs = $AppPrefsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    routes,
    routeDirections,
    stops,
    routeStops,
    routePolylines,
    metroLinks,
    routeFares,
    favorites,
    vehicleCache,
    etaHistory,
    packMeta,
    punctualityBuckets,
    attendanceDays,
    attendanceSummaries,
    compareEntries,
    appPrefs,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName('routes', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('route_directions', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('routes', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('route_stops', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('stops', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('route_stops', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('routes', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('route_polylines', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('routes', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('metro_links', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName('routes', limitUpdateKind: UpdateKind.delete),
      result: [TableUpdate('route_fares', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$RoutesTableCreateCompanionBuilder = RoutesCompanion Function({
  required String id,
  required String name,
  required String displayName,
  Value<String?> firstLast,
  Value<bool> idIsFallback,
  Value<int> rowid,
});
typedef $$RoutesTableUpdateCompanionBuilder = RoutesCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> displayName,
  Value<String?> firstLast,
  Value<bool> idIsFallback,
  Value<int> rowid,
});

final class $$RoutesTableReferences extends BaseReferences<_$AppDatabase, $RoutesTable, Route> {
  $$RoutesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$RouteDirectionsTable, List<RouteDirection>> _routeDirectionsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.routeDirections,
    aliasName: 'routes__id__route_directions__route_id',
  );

  $$RouteDirectionsTableProcessedTableManager get routeDirectionsRefs {
    final manager = $$RouteDirectionsTableTableManager(
      $_db,
      $_db.routeDirections,
    ).filter((f) => f.routeId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_routeDirectionsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$RouteStopsTable, List<RouteStop>> _routeStopsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(db.routeStops, aliasName: 'routes__id__route_stops__route_id');

  $$RouteStopsTableProcessedTableManager get routeStopsRefs {
    final manager = $$RouteStopsTableTableManager(
      $_db,
      $_db.routeStops,
    ).filter((f) => f.routeId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_routeStopsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$RoutePolylinesTable, List<RoutePolyline>> _routePolylinesRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.routePolylines,
    aliasName: 'routes__id__route_polylines__route_id',
  );

  $$RoutePolylinesTableProcessedTableManager get routePolylinesRefs {
    final manager = $$RoutePolylinesTableTableManager(
      $_db,
      $_db.routePolylines,
    ).filter((f) => f.routeId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_routePolylinesRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$MetroLinksTable, List<MetroLink>> _metroLinksRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(db.metroLinks, aliasName: 'routes__id__metro_links__route_id');

  $$MetroLinksTableProcessedTableManager get metroLinksRefs {
    final manager = $$MetroLinksTableTableManager(
      $_db,
      $_db.metroLinks,
    ).filter((f) => f.routeId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_metroLinksRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$RouteFaresTable, List<RouteFare>> _routeFaresRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(db.routeFares, aliasName: 'routes__id__route_fares__route_id');

  $$RouteFaresTableProcessedTableManager get routeFaresRefs {
    final manager = $$RouteFaresTableTableManager(
      $_db,
      $_db.routeFares,
    ).filter((f) => f.routeId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_routeFaresRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$RoutesTableFilterComposer extends Composer<_$AppDatabase, $RoutesTable> {
  $$RoutesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get displayName =>
      $composableBuilder(column: $table.displayName, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get firstLast =>
      $composableBuilder(column: $table.firstLast, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get idIsFallback =>
      $composableBuilder(column: $table.idIsFallback, builder: (column) => ColumnFilters(column));

  Expression<bool> routeDirectionsRefs(
    Expression<bool> Function($$RouteDirectionsTableFilterComposer f) f,
  ) {
    final $$RouteDirectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.routeDirections,
      getReferencedColumn: (t) => t.routeId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RouteDirectionsTableFilterComposer(
            $db: $db,
            $table: $db.routeDirections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> routeStopsRefs(Expression<bool> Function($$RouteStopsTableFilterComposer f) f) {
    final $$RouteStopsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.routeStops,
      getReferencedColumn: (t) => t.routeId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RouteStopsTableFilterComposer(
            $db: $db,
            $table: $db.routeStops,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> routePolylinesRefs(
    Expression<bool> Function($$RoutePolylinesTableFilterComposer f) f,
  ) {
    final $$RoutePolylinesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.routePolylines,
      getReferencedColumn: (t) => t.routeId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutePolylinesTableFilterComposer(
            $db: $db,
            $table: $db.routePolylines,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> metroLinksRefs(Expression<bool> Function($$MetroLinksTableFilterComposer f) f) {
    final $$MetroLinksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.metroLinks,
      getReferencedColumn: (t) => t.routeId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$MetroLinksTableFilterComposer(
            $db: $db,
            $table: $db.metroLinks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> routeFaresRefs(Expression<bool> Function($$RouteFaresTableFilterComposer f) f) {
    final $$RouteFaresTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.routeFares,
      getReferencedColumn: (t) => t.routeId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RouteFaresTableFilterComposer(
            $db: $db,
            $table: $db.routeFares,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$RoutesTableOrderingComposer extends Composer<_$AppDatabase, $RoutesTable> {
  $$RoutesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get displayName =>
      $composableBuilder(column: $table.displayName, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get firstLast =>
      $composableBuilder(column: $table.firstLast, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get idIsFallback =>
      $composableBuilder(column: $table.idIsFallback, builder: (column) => ColumnOrderings(column));
}

class $$RoutesTableAnnotationComposer extends Composer<_$AppDatabase, $RoutesTable> {
  $$RoutesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get displayName =>
      $composableBuilder(column: $table.displayName, builder: (column) => column);

  GeneratedColumn<String> get firstLast =>
      $composableBuilder(column: $table.firstLast, builder: (column) => column);

  GeneratedColumn<bool> get idIsFallback =>
      $composableBuilder(column: $table.idIsFallback, builder: (column) => column);

  Expression<T> routeDirectionsRefs<T extends Object>(
    Expression<T> Function($$RouteDirectionsTableAnnotationComposer a) f,
  ) {
    final $$RouteDirectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.routeDirections,
      getReferencedColumn: (t) => t.routeId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RouteDirectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.routeDirections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> routeStopsRefs<T extends Object>(
    Expression<T> Function($$RouteStopsTableAnnotationComposer a) f,
  ) {
    final $$RouteStopsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.routeStops,
      getReferencedColumn: (t) => t.routeId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RouteStopsTableAnnotationComposer(
            $db: $db,
            $table: $db.routeStops,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> routePolylinesRefs<T extends Object>(
    Expression<T> Function($$RoutePolylinesTableAnnotationComposer a) f,
  ) {
    final $$RoutePolylinesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.routePolylines,
      getReferencedColumn: (t) => t.routeId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutePolylinesTableAnnotationComposer(
            $db: $db,
            $table: $db.routePolylines,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> metroLinksRefs<T extends Object>(
    Expression<T> Function($$MetroLinksTableAnnotationComposer a) f,
  ) {
    final $$MetroLinksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.metroLinks,
      getReferencedColumn: (t) => t.routeId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$MetroLinksTableAnnotationComposer(
            $db: $db,
            $table: $db.metroLinks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> routeFaresRefs<T extends Object>(
    Expression<T> Function($$RouteFaresTableAnnotationComposer a) f,
  ) {
    final $$RouteFaresTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.routeFares,
      getReferencedColumn: (t) => t.routeId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RouteFaresTableAnnotationComposer(
            $db: $db,
            $table: $db.routeFares,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$RoutesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RoutesTable,
          Route,
          $$RoutesTableFilterComposer,
          $$RoutesTableOrderingComposer,
          $$RoutesTableAnnotationComposer,
          $$RoutesTableCreateCompanionBuilder,
          $$RoutesTableUpdateCompanionBuilder,
          (Route, $$RoutesTableReferences),
          Route,
          PrefetchHooks Function({
            bool routeDirectionsRefs,
            bool routeStopsRefs,
            bool routePolylinesRefs,
            bool metroLinksRefs,
            bool routeFaresRefs,
          })
        > {
  $$RoutesTableTableManager(_$AppDatabase db, $RoutesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$RoutesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$RoutesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RoutesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> displayName = const Value.absent(),
                Value<String?> firstLast = const Value.absent(),
                Value<bool> idIsFallback = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RoutesCompanion(
                id: id,
                name: name,
                displayName: displayName,
                firstLast: firstLast,
                idIsFallback: idIsFallback,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String displayName,
                Value<String?> firstLast = const Value.absent(),
                Value<bool> idIsFallback = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RoutesCompanion.insert(
                id: id,
                name: name,
                displayName: displayName,
                firstLast: firstLast,
                idIsFallback: idIsFallback,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RoutesTable, Route>(table),
                  $$RoutesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                routeDirectionsRefs = false,
                routeStopsRefs = false,
                routePolylinesRefs = false,
                metroLinksRefs = false,
                routeFaresRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (routeDirectionsRefs) db.routeDirections,
                    if (routeStopsRefs) db.routeStops,
                    if (routePolylinesRefs) db.routePolylines,
                    if (metroLinksRefs) db.metroLinks,
                    if (routeFaresRefs) db.routeFares,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (routeDirectionsRefs)
                        await $_getPrefetchedDataByColumns<
                          Route,
                          $RoutesTable,
                          RouteDirection,
                          $RouteDirectionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$RoutesTableReferences._routeDirectionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$RoutesTableReferences(db, table, p0).routeDirectionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'route_id',
                          typedResults: items,
                        ),
                      if (routeStopsRefs)
                        await $_getPrefetchedDataByColumns<
                          Route,
                          $RoutesTable,
                          RouteStop,
                          $RouteStopsTable
                        >(
                          currentTable: table,
                          referencedTable: $$RoutesTableReferences._routeStopsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$RoutesTableReferences(db, table, p0).routeStopsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'route_id',
                          typedResults: items,
                        ),
                      if (routePolylinesRefs)
                        await $_getPrefetchedDataByColumns<
                          Route,
                          $RoutesTable,
                          RoutePolyline,
                          $RoutePolylinesTable
                        >(
                          currentTable: table,
                          referencedTable: $$RoutesTableReferences._routePolylinesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$RoutesTableReferences(db, table, p0).routePolylinesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'route_id',
                          typedResults: items,
                        ),
                      if (metroLinksRefs)
                        await $_getPrefetchedDataByColumns<
                          Route,
                          $RoutesTable,
                          MetroLink,
                          $MetroLinksTable
                        >(
                          currentTable: table,
                          referencedTable: $$RoutesTableReferences._metroLinksRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$RoutesTableReferences(db, table, p0).metroLinksRefs,
                          currentColumn: 'id',
                          referencedColumn: 'route_id',
                          typedResults: items,
                        ),
                      if (routeFaresRefs)
                        await $_getPrefetchedDataByColumns<
                          Route,
                          $RoutesTable,
                          RouteFare,
                          $RouteFaresTable
                        >(
                          currentTable: table,
                          referencedTable: $$RoutesTableReferences._routeFaresRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$RoutesTableReferences(db, table, p0).routeFaresRefs,
                          currentColumn: 'id',
                          referencedColumn: 'route_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$RoutesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RoutesTable,
      Route,
      $$RoutesTableFilterComposer,
      $$RoutesTableOrderingComposer,
      $$RoutesTableAnnotationComposer,
      $$RoutesTableCreateCompanionBuilder,
      $$RoutesTableUpdateCompanionBuilder,
      (Route, $$RoutesTableReferences),
      Route,
      PrefetchHooks Function({
        bool routeDirectionsRefs,
        bool routeStopsRefs,
        bool routePolylinesRefs,
        bool metroLinksRefs,
        bool routeFaresRefs,
      })
    >;
typedef $$RouteDirectionsTableCreateCompanionBuilder = RouteDirectionsCompanion Function({
  required String routeId,
  required String direction,
  required int stopCount,
  Value<String?> firstTime,
  Value<String?> lastTime,
  Value<int> segmentCount,
  Value<int> rowid,
});
typedef $$RouteDirectionsTableUpdateCompanionBuilder = RouteDirectionsCompanion Function({
  Value<String> routeId,
  Value<String> direction,
  Value<int> stopCount,
  Value<String?> firstTime,
  Value<String?> lastTime,
  Value<int> segmentCount,
  Value<int> rowid,
});

final class $$RouteDirectionsTableReferences
    extends BaseReferences<_$AppDatabase, $RouteDirectionsTable, RouteDirection> {
  $$RouteDirectionsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $RoutesTable _routeIdTable(_$AppDatabase db) =>
      db.routes.createAlias('route_directions__route_id__routes__id');

  $$RoutesTableProcessedTableManager get routeId {
    final $_column = $_itemColumn<String>('route_id')!;

    final manager = $$RoutesTableTableManager(
      $_db,
      $_db.routes,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_routeIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$RouteDirectionsTableFilterComposer extends Composer<_$AppDatabase, $RouteDirectionsTable> {
  $$RouteDirectionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get stopCount =>
      $composableBuilder(column: $table.stopCount, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get firstTime =>
      $composableBuilder(column: $table.firstTime, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get lastTime =>
      $composableBuilder(column: $table.lastTime, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get segmentCount =>
      $composableBuilder(column: $table.segmentCount, builder: (column) => ColumnFilters(column));

  $$RoutesTableFilterComposer get routeId {
    final $$RoutesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableFilterComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RouteDirectionsTableOrderingComposer
    extends Composer<_$AppDatabase, $RouteDirectionsTable> {
  $$RouteDirectionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get stopCount =>
      $composableBuilder(column: $table.stopCount, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get firstTime =>
      $composableBuilder(column: $table.firstTime, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get lastTime =>
      $composableBuilder(column: $table.lastTime, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get segmentCount =>
      $composableBuilder(column: $table.segmentCount, builder: (column) => ColumnOrderings(column));

  $$RoutesTableOrderingComposer get routeId {
    final $$RoutesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableOrderingComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RouteDirectionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $RouteDirectionsTable> {
  $$RouteDirectionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<int> get stopCount =>
      $composableBuilder(column: $table.stopCount, builder: (column) => column);

  GeneratedColumn<String> get firstTime =>
      $composableBuilder(column: $table.firstTime, builder: (column) => column);

  GeneratedColumn<String> get lastTime =>
      $composableBuilder(column: $table.lastTime, builder: (column) => column);

  GeneratedColumn<int> get segmentCount =>
      $composableBuilder(column: $table.segmentCount, builder: (column) => column);

  $$RoutesTableAnnotationComposer get routeId {
    final $$RoutesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableAnnotationComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RouteDirectionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RouteDirectionsTable,
          RouteDirection,
          $$RouteDirectionsTableFilterComposer,
          $$RouteDirectionsTableOrderingComposer,
          $$RouteDirectionsTableAnnotationComposer,
          $$RouteDirectionsTableCreateCompanionBuilder,
          $$RouteDirectionsTableUpdateCompanionBuilder,
          (RouteDirection, $$RouteDirectionsTableReferences),
          RouteDirection,
          PrefetchHooks Function({bool routeId})
        > {
  $$RouteDirectionsTableTableManager(_$AppDatabase db, $RouteDirectionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RouteDirectionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RouteDirectionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RouteDirectionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> routeId = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<int> stopCount = const Value.absent(),
                Value<String?> firstTime = const Value.absent(),
                Value<String?> lastTime = const Value.absent(),
                Value<int> segmentCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RouteDirectionsCompanion(
                routeId: routeId,
                direction: direction,
                stopCount: stopCount,
                firstTime: firstTime,
                lastTime: lastTime,
                segmentCount: segmentCount,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String routeId,
                required String direction,
                required int stopCount,
                Value<String?> firstTime = const Value.absent(),
                Value<String?> lastTime = const Value.absent(),
                Value<int> segmentCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RouteDirectionsCompanion.insert(
                routeId: routeId,
                direction: direction,
                stopCount: stopCount,
                firstTime: firstTime,
                lastTime: lastTime,
                segmentCount: segmentCount,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RouteDirectionsTable, RouteDirection>(table),
                  $$RouteDirectionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({routeId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (routeId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.routeId,
                        referencedTable: $$RouteDirectionsTableReferences._routeIdTable(db),
                        referencedColumn: $$RouteDirectionsTableReferences._routeIdTable(db).id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$RouteDirectionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RouteDirectionsTable,
      RouteDirection,
      $$RouteDirectionsTableFilterComposer,
      $$RouteDirectionsTableOrderingComposer,
      $$RouteDirectionsTableAnnotationComposer,
      $$RouteDirectionsTableCreateCompanionBuilder,
      $$RouteDirectionsTableUpdateCompanionBuilder,
      (RouteDirection, $$RouteDirectionsTableReferences),
      RouteDirection,
      PrefetchHooks Function({bool routeId})
    >;
typedef $$StopsTableCreateCompanionBuilder = StopsCompanion Function({
  required String id,
  required String name,
  required double lat,
  required double lng,
  Value<int> rowid,
});
typedef $$StopsTableUpdateCompanionBuilder = StopsCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<double> lat,
  Value<double> lng,
  Value<int> rowid,
});

final class $$StopsTableReferences extends BaseReferences<_$AppDatabase, $StopsTable, Stop> {
  $$StopsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$RouteStopsTable, List<RouteStop>> _routeStopsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(db.routeStops, aliasName: 'stops__id__route_stops__stop_id');

  $$RouteStopsTableProcessedTableManager get routeStopsRefs {
    final manager = $$RouteStopsTableTableManager(
      $_db,
      $_db.routeStops,
    ).filter((f) => f.stopId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_routeStopsRefsTable($_db));
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$StopsTableFilterComposer extends Composer<_$AppDatabase, $StopsTable> {
  $$StopsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get lat =>
      $composableBuilder(column: $table.lat, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get lng =>
      $composableBuilder(column: $table.lng, builder: (column) => ColumnFilters(column));

  Expression<bool> routeStopsRefs(Expression<bool> Function($$RouteStopsTableFilterComposer f) f) {
    final $$RouteStopsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.routeStops,
      getReferencedColumn: (t) => t.stopId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RouteStopsTableFilterComposer(
            $db: $db,
            $table: $db.routeStops,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StopsTableOrderingComposer extends Composer<_$AppDatabase, $StopsTable> {
  $$StopsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get lat =>
      $composableBuilder(column: $table.lat, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get lng =>
      $composableBuilder(column: $table.lng, builder: (column) => ColumnOrderings(column));
}

class $$StopsTableAnnotationComposer extends Composer<_$AppDatabase, $StopsTable> {
  $$StopsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<double> get lat =>
      $composableBuilder(column: $table.lat, builder: (column) => column);

  GeneratedColumn<double> get lng =>
      $composableBuilder(column: $table.lng, builder: (column) => column);

  Expression<T> routeStopsRefs<T extends Object>(
    Expression<T> Function($$RouteStopsTableAnnotationComposer a) f,
  ) {
    final $$RouteStopsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.routeStops,
      getReferencedColumn: (t) => t.stopId,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RouteStopsTableAnnotationComposer(
            $db: $db,
            $table: $db.routeStops,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StopsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $StopsTable,
          Stop,
          $$StopsTableFilterComposer,
          $$StopsTableOrderingComposer,
          $$StopsTableAnnotationComposer,
          $$StopsTableCreateCompanionBuilder,
          $$StopsTableUpdateCompanionBuilder,
          (Stop, $$StopsTableReferences),
          Stop,
          PrefetchHooks Function({bool routeStopsRefs})
        > {
  $$StopsTableTableManager(_$AppDatabase db, $StopsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$StopsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$StopsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () => $$StopsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<double> lat = const Value.absent(),
            Value<double> lng = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => StopsCompanion(id: id, name: name, lat: lat, lng: lng, rowid: rowid),
          createCompanionCallback: ({
            required String id,
            required String name,
            required double lat,
            required double lng,
            Value<int> rowid = const Value.absent(),
          }) => StopsCompanion.insert(id: id, name: name, lat: lat, lng: lng, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) =>
                    (e.readTable<$StopsTable, Stop>(table), $$StopsTableReferences(db, table, e)),
              )
              .toList(),
          prefetchHooksCallback: ({routeStopsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (routeStopsRefs) db.routeStops],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (routeStopsRefs)
                    await $_getPrefetchedDataByColumns<
                      Stop,
                      $StopsTable,
                      RouteStop,
                      $RouteStopsTable
                    >(
                      currentTable: table,
                      referencedTable: $$StopsTableReferences._routeStopsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$StopsTableReferences(db, table, p0).routeStopsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'stop_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$StopsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $StopsTable,
      Stop,
      $$StopsTableFilterComposer,
      $$StopsTableOrderingComposer,
      $$StopsTableAnnotationComposer,
      $$StopsTableCreateCompanionBuilder,
      $$StopsTableUpdateCompanionBuilder,
      (Stop, $$StopsTableReferences),
      Stop,
      PrefetchHooks Function({bool routeStopsRefs})
    >;
typedef $$RouteStopsTableCreateCompanionBuilder = RouteStopsCompanion Function({
  required String routeId,
  required String direction,
  required String stopId,
  required int sequence,
  Value<int> rowid,
});
typedef $$RouteStopsTableUpdateCompanionBuilder = RouteStopsCompanion Function({
  Value<String> routeId,
  Value<String> direction,
  Value<String> stopId,
  Value<int> sequence,
  Value<int> rowid,
});

final class $$RouteStopsTableReferences
    extends BaseReferences<_$AppDatabase, $RouteStopsTable, RouteStop> {
  $$RouteStopsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $RoutesTable _routeIdTable(_$AppDatabase db) =>
      db.routes.createAlias('route_stops__route_id__routes__id');

  $$RoutesTableProcessedTableManager get routeId {
    final $_column = $_itemColumn<String>('route_id')!;

    final manager = $$RoutesTableTableManager(
      $_db,
      $_db.routes,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_routeIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }

  static $StopsTable _stopIdTable(_$AppDatabase db) =>
      db.stops.createAlias('route_stops__stop_id__stops__id');

  $$StopsTableProcessedTableManager get stopId {
    final $_column = $_itemColumn<String>('stop_id')!;

    final manager = $$StopsTableTableManager(
      $_db,
      $_db.stops,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_stopIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$RouteStopsTableFilterComposer extends Composer<_$AppDatabase, $RouteStopsTable> {
  $$RouteStopsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sequence =>
      $composableBuilder(column: $table.sequence, builder: (column) => ColumnFilters(column));

  $$RoutesTableFilterComposer get routeId {
    final $$RoutesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableFilterComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StopsTableFilterComposer get stopId {
    final $$StopsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.stopId,
      referencedTable: $db.stops,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$StopsTableFilterComposer(
            $db: $db,
            $table: $db.stops,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RouteStopsTableOrderingComposer extends Composer<_$AppDatabase, $RouteStopsTable> {
  $$RouteStopsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sequence =>
      $composableBuilder(column: $table.sequence, builder: (column) => ColumnOrderings(column));

  $$RoutesTableOrderingComposer get routeId {
    final $$RoutesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableOrderingComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StopsTableOrderingComposer get stopId {
    final $$StopsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.stopId,
      referencedTable: $db.stops,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$StopsTableOrderingComposer(
            $db: $db,
            $table: $db.stops,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RouteStopsTableAnnotationComposer extends Composer<_$AppDatabase, $RouteStopsTable> {
  $$RouteStopsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<int> get sequence =>
      $composableBuilder(column: $table.sequence, builder: (column) => column);

  $$RoutesTableAnnotationComposer get routeId {
    final $$RoutesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableAnnotationComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StopsTableAnnotationComposer get stopId {
    final $$StopsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.stopId,
      referencedTable: $db.stops,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$StopsTableAnnotationComposer(
            $db: $db,
            $table: $db.stops,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RouteStopsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RouteStopsTable,
          RouteStop,
          $$RouteStopsTableFilterComposer,
          $$RouteStopsTableOrderingComposer,
          $$RouteStopsTableAnnotationComposer,
          $$RouteStopsTableCreateCompanionBuilder,
          $$RouteStopsTableUpdateCompanionBuilder,
          (RouteStop, $$RouteStopsTableReferences),
          RouteStop,
          PrefetchHooks Function({bool routeId, bool stopId})
        > {
  $$RouteStopsTableTableManager(_$AppDatabase db, $RouteStopsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$RouteStopsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$RouteStopsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RouteStopsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> routeId = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<String> stopId = const Value.absent(),
                Value<int> sequence = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RouteStopsCompanion(
                routeId: routeId,
                direction: direction,
                stopId: stopId,
                sequence: sequence,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String routeId,
                required String direction,
                required String stopId,
                required int sequence,
                Value<int> rowid = const Value.absent(),
              }) => RouteStopsCompanion.insert(
                routeId: routeId,
                direction: direction,
                stopId: stopId,
                sequence: sequence,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RouteStopsTable, RouteStop>(table),
                  $$RouteStopsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({routeId = false, stopId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (routeId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.routeId,
                        referencedTable: $$RouteStopsTableReferences._routeIdTable(db),
                        referencedColumn: $$RouteStopsTableReferences._routeIdTable(db).id,
                      ) as T;
                    }
                    if (stopId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.stopId,
                        referencedTable: $$RouteStopsTableReferences._stopIdTable(db),
                        referencedColumn: $$RouteStopsTableReferences._stopIdTable(db).id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$RouteStopsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RouteStopsTable,
      RouteStop,
      $$RouteStopsTableFilterComposer,
      $$RouteStopsTableOrderingComposer,
      $$RouteStopsTableAnnotationComposer,
      $$RouteStopsTableCreateCompanionBuilder,
      $$RouteStopsTableUpdateCompanionBuilder,
      (RouteStop, $$RouteStopsTableReferences),
      RouteStop,
      PrefetchHooks Function({bool routeId, bool stopId})
    >;
typedef $$RoutePolylinesTableCreateCompanionBuilder = RoutePolylinesCompanion Function({
  required String routeId,
  required String direction,
  required String encoded,
  required int pointCount,
  Value<int> rowid,
});
typedef $$RoutePolylinesTableUpdateCompanionBuilder = RoutePolylinesCompanion Function({
  Value<String> routeId,
  Value<String> direction,
  Value<String> encoded,
  Value<int> pointCount,
  Value<int> rowid,
});

final class $$RoutePolylinesTableReferences
    extends BaseReferences<_$AppDatabase, $RoutePolylinesTable, RoutePolyline> {
  $$RoutePolylinesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $RoutesTable _routeIdTable(_$AppDatabase db) =>
      db.routes.createAlias('route_polylines__route_id__routes__id');

  $$RoutesTableProcessedTableManager get routeId {
    final $_column = $_itemColumn<String>('route_id')!;

    final manager = $$RoutesTableTableManager(
      $_db,
      $_db.routes,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_routeIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$RoutePolylinesTableFilterComposer extends Composer<_$AppDatabase, $RoutePolylinesTable> {
  $$RoutePolylinesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get encoded =>
      $composableBuilder(column: $table.encoded, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get pointCount =>
      $composableBuilder(column: $table.pointCount, builder: (column) => ColumnFilters(column));

  $$RoutesTableFilterComposer get routeId {
    final $$RoutesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableFilterComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RoutePolylinesTableOrderingComposer extends Composer<_$AppDatabase, $RoutePolylinesTable> {
  $$RoutePolylinesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get encoded =>
      $composableBuilder(column: $table.encoded, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get pointCount =>
      $composableBuilder(column: $table.pointCount, builder: (column) => ColumnOrderings(column));

  $$RoutesTableOrderingComposer get routeId {
    final $$RoutesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableOrderingComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RoutePolylinesTableAnnotationComposer
    extends Composer<_$AppDatabase, $RoutePolylinesTable> {
  $$RoutePolylinesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<String> get encoded =>
      $composableBuilder(column: $table.encoded, builder: (column) => column);

  GeneratedColumn<int> get pointCount =>
      $composableBuilder(column: $table.pointCount, builder: (column) => column);

  $$RoutesTableAnnotationComposer get routeId {
    final $$RoutesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableAnnotationComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RoutePolylinesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RoutePolylinesTable,
          RoutePolyline,
          $$RoutePolylinesTableFilterComposer,
          $$RoutePolylinesTableOrderingComposer,
          $$RoutePolylinesTableAnnotationComposer,
          $$RoutePolylinesTableCreateCompanionBuilder,
          $$RoutePolylinesTableUpdateCompanionBuilder,
          (RoutePolyline, $$RoutePolylinesTableReferences),
          RoutePolyline,
          PrefetchHooks Function({bool routeId})
        > {
  $$RoutePolylinesTableTableManager(_$AppDatabase db, $RoutePolylinesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RoutePolylinesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RoutePolylinesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RoutePolylinesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> routeId = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<String> encoded = const Value.absent(),
                Value<int> pointCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RoutePolylinesCompanion(
                routeId: routeId,
                direction: direction,
                encoded: encoded,
                pointCount: pointCount,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String routeId,
                required String direction,
                required String encoded,
                required int pointCount,
                Value<int> rowid = const Value.absent(),
              }) => RoutePolylinesCompanion.insert(
                routeId: routeId,
                direction: direction,
                encoded: encoded,
                pointCount: pointCount,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RoutePolylinesTable, RoutePolyline>(table),
                  $$RoutePolylinesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({routeId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (routeId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.routeId,
                        referencedTable: $$RoutePolylinesTableReferences._routeIdTable(db),
                        referencedColumn: $$RoutePolylinesTableReferences._routeIdTable(db).id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$RoutePolylinesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RoutePolylinesTable,
      RoutePolyline,
      $$RoutePolylinesTableFilterComposer,
      $$RoutePolylinesTableOrderingComposer,
      $$RoutePolylinesTableAnnotationComposer,
      $$RoutePolylinesTableCreateCompanionBuilder,
      $$RoutePolylinesTableUpdateCompanionBuilder,
      (RoutePolyline, $$RoutePolylinesTableReferences),
      RoutePolyline,
      PrefetchHooks Function({bool routeId})
    >;
typedef $$MetroLinksTableCreateCompanionBuilder = MetroLinksCompanion Function({
  required String routeId,
  required String direction,
  required int stationSequence,
  required String metroLine,
  Value<String> metroColor,
  Value<int> rowid,
});
typedef $$MetroLinksTableUpdateCompanionBuilder = MetroLinksCompanion Function({
  Value<String> routeId,
  Value<String> direction,
  Value<int> stationSequence,
  Value<String> metroLine,
  Value<String> metroColor,
  Value<int> rowid,
});

final class $$MetroLinksTableReferences
    extends BaseReferences<_$AppDatabase, $MetroLinksTable, MetroLink> {
  $$MetroLinksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $RoutesTable _routeIdTable(_$AppDatabase db) =>
      db.routes.createAlias('metro_links__route_id__routes__id');

  $$RoutesTableProcessedTableManager get routeId {
    final $_column = $_itemColumn<String>('route_id')!;

    final manager = $$RoutesTableTableManager(
      $_db,
      $_db.routes,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_routeIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$MetroLinksTableFilterComposer extends Composer<_$AppDatabase, $MetroLinksTable> {
  $$MetroLinksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get stationSequence => $composableBuilder(
    column: $table.stationSequence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get metroLine =>
      $composableBuilder(column: $table.metroLine, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get metroColor =>
      $composableBuilder(column: $table.metroColor, builder: (column) => ColumnFilters(column));

  $$RoutesTableFilterComposer get routeId {
    final $$RoutesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableFilterComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MetroLinksTableOrderingComposer extends Composer<_$AppDatabase, $MetroLinksTable> {
  $$MetroLinksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get stationSequence => $composableBuilder(
    column: $table.stationSequence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get metroLine =>
      $composableBuilder(column: $table.metroLine, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get metroColor =>
      $composableBuilder(column: $table.metroColor, builder: (column) => ColumnOrderings(column));

  $$RoutesTableOrderingComposer get routeId {
    final $$RoutesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableOrderingComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MetroLinksTableAnnotationComposer extends Composer<_$AppDatabase, $MetroLinksTable> {
  $$MetroLinksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<int> get stationSequence =>
      $composableBuilder(column: $table.stationSequence, builder: (column) => column);

  GeneratedColumn<String> get metroLine =>
      $composableBuilder(column: $table.metroLine, builder: (column) => column);

  GeneratedColumn<String> get metroColor =>
      $composableBuilder(column: $table.metroColor, builder: (column) => column);

  $$RoutesTableAnnotationComposer get routeId {
    final $$RoutesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableAnnotationComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MetroLinksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MetroLinksTable,
          MetroLink,
          $$MetroLinksTableFilterComposer,
          $$MetroLinksTableOrderingComposer,
          $$MetroLinksTableAnnotationComposer,
          $$MetroLinksTableCreateCompanionBuilder,
          $$MetroLinksTableUpdateCompanionBuilder,
          (MetroLink, $$MetroLinksTableReferences),
          MetroLink,
          PrefetchHooks Function({bool routeId})
        > {
  $$MetroLinksTableTableManager(_$AppDatabase db, $MetroLinksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$MetroLinksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$MetroLinksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MetroLinksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> routeId = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<int> stationSequence = const Value.absent(),
                Value<String> metroLine = const Value.absent(),
                Value<String> metroColor = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MetroLinksCompanion(
                routeId: routeId,
                direction: direction,
                stationSequence: stationSequence,
                metroLine: metroLine,
                metroColor: metroColor,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String routeId,
                required String direction,
                required int stationSequence,
                required String metroLine,
                Value<String> metroColor = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => MetroLinksCompanion.insert(
                routeId: routeId,
                direction: direction,
                stationSequence: stationSequence,
                metroLine: metroLine,
                metroColor: metroColor,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MetroLinksTable, MetroLink>(table),
                  $$MetroLinksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({routeId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (routeId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.routeId,
                        referencedTable: $$MetroLinksTableReferences._routeIdTable(db),
                        referencedColumn: $$MetroLinksTableReferences._routeIdTable(db).id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$MetroLinksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MetroLinksTable,
      MetroLink,
      $$MetroLinksTableFilterComposer,
      $$MetroLinksTableOrderingComposer,
      $$MetroLinksTableAnnotationComposer,
      $$MetroLinksTableCreateCompanionBuilder,
      $$MetroLinksTableUpdateCompanionBuilder,
      (MetroLink, $$MetroLinksTableReferences),
      MetroLink,
      PrefetchHooks Function({bool routeId})
    >;
typedef $$RouteFaresTableCreateCompanionBuilder = RouteFaresCompanion Function({
  required String routeId,
  required String direction,
  Value<double?> fareYuan,
  Value<String> fareRaw,
  Value<int> rowid,
});
typedef $$RouteFaresTableUpdateCompanionBuilder = RouteFaresCompanion Function({
  Value<String> routeId,
  Value<String> direction,
  Value<double?> fareYuan,
  Value<String> fareRaw,
  Value<int> rowid,
});

final class $$RouteFaresTableReferences
    extends BaseReferences<_$AppDatabase, $RouteFaresTable, RouteFare> {
  $$RouteFaresTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $RoutesTable _routeIdTable(_$AppDatabase db) =>
      db.routes.createAlias('route_fares__route_id__routes__id');

  $$RoutesTableProcessedTableManager get routeId {
    final $_column = $_itemColumn<String>('route_id')!;

    final manager = $$RoutesTableTableManager(
      $_db,
      $_db.routes,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_routeIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$RouteFaresTableFilterComposer extends Composer<_$AppDatabase, $RouteFaresTable> {
  $$RouteFaresTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get fareYuan =>
      $composableBuilder(column: $table.fareYuan, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get fareRaw =>
      $composableBuilder(column: $table.fareRaw, builder: (column) => ColumnFilters(column));

  $$RoutesTableFilterComposer get routeId {
    final $$RoutesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableFilterComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RouteFaresTableOrderingComposer extends Composer<_$AppDatabase, $RouteFaresTable> {
  $$RouteFaresTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get fareYuan =>
      $composableBuilder(column: $table.fareYuan, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get fareRaw =>
      $composableBuilder(column: $table.fareRaw, builder: (column) => ColumnOrderings(column));

  $$RoutesTableOrderingComposer get routeId {
    final $$RoutesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableOrderingComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RouteFaresTableAnnotationComposer extends Composer<_$AppDatabase, $RouteFaresTable> {
  $$RouteFaresTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<double> get fareYuan =>
      $composableBuilder(column: $table.fareYuan, builder: (column) => column);

  GeneratedColumn<String> get fareRaw =>
      $composableBuilder(column: $table.fareRaw, builder: (column) => column);

  $$RoutesTableAnnotationComposer get routeId {
    final $$RoutesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.routeId,
      referencedTable: $db.routes,
      getReferencedColumn: (t) => t.id,
      builder: (joinBuilder, {$addJoinBuilderToRootComposer, $removeJoinBuilderFromRootComposer}) =>
          $$RoutesTableAnnotationComposer(
            $db: $db,
            $table: $db.routes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer: $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$RouteFaresTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RouteFaresTable,
          RouteFare,
          $$RouteFaresTableFilterComposer,
          $$RouteFaresTableOrderingComposer,
          $$RouteFaresTableAnnotationComposer,
          $$RouteFaresTableCreateCompanionBuilder,
          $$RouteFaresTableUpdateCompanionBuilder,
          (RouteFare, $$RouteFaresTableReferences),
          RouteFare,
          PrefetchHooks Function({bool routeId})
        > {
  $$RouteFaresTableTableManager(_$AppDatabase db, $RouteFaresTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$RouteFaresTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$RouteFaresTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RouteFaresTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> routeId = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<double?> fareYuan = const Value.absent(),
                Value<String> fareRaw = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RouteFaresCompanion(
                routeId: routeId,
                direction: direction,
                fareYuan: fareYuan,
                fareRaw: fareRaw,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String routeId,
                required String direction,
                Value<double?> fareYuan = const Value.absent(),
                Value<String> fareRaw = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => RouteFaresCompanion.insert(
                routeId: routeId,
                direction: direction,
                fareYuan: fareYuan,
                fareRaw: fareRaw,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RouteFaresTable, RouteFare>(table),
                  $$RouteFaresTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({routeId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (routeId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.routeId,
                        referencedTable: $$RouteFaresTableReferences._routeIdTable(db),
                        referencedColumn: $$RouteFaresTableReferences._routeIdTable(db).id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$RouteFaresTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RouteFaresTable,
      RouteFare,
      $$RouteFaresTableFilterComposer,
      $$RouteFaresTableOrderingComposer,
      $$RouteFaresTableAnnotationComposer,
      $$RouteFaresTableCreateCompanionBuilder,
      $$RouteFaresTableUpdateCompanionBuilder,
      (RouteFare, $$RouteFaresTableReferences),
      RouteFare,
      PrefetchHooks Function({bool routeId})
    >;
typedef $$FavoritesTableCreateCompanionBuilder = FavoritesCompanion Function({
  Value<int> id,
  required String kind,
  required String targetId,
  required String displayName,
  Value<String?> routeDirection,
  Value<int?> stationSequence,
  required int createdAtMs,
  Value<int> sortOrder,
});
typedef $$FavoritesTableUpdateCompanionBuilder = FavoritesCompanion Function({
  Value<int> id,
  Value<String> kind,
  Value<String> targetId,
  Value<String> displayName,
  Value<String?> routeDirection,
  Value<int?> stationSequence,
  Value<int> createdAtMs,
  Value<int> sortOrder,
});

class $$FavoritesTableFilterComposer extends Composer<_$AppDatabase, $FavoritesTable> {
  $$FavoritesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get targetId =>
      $composableBuilder(column: $table.targetId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get displayName =>
      $composableBuilder(column: $table.displayName, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get routeDirection =>
      $composableBuilder(column: $table.routeDirection, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get stationSequence => $composableBuilder(
    column: $table.stationSequence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMs =>
      $composableBuilder(column: $table.createdAtMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => ColumnFilters(column));
}

class $$FavoritesTableOrderingComposer extends Composer<_$AppDatabase, $FavoritesTable> {
  $$FavoritesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get targetId =>
      $composableBuilder(column: $table.targetId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get displayName =>
      $composableBuilder(column: $table.displayName, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get routeDirection => $composableBuilder(
    column: $table.routeDirection,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stationSequence => $composableBuilder(
    column: $table.stationSequence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMs =>
      $composableBuilder(column: $table.createdAtMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => ColumnOrderings(column));
}

class $$FavoritesTableAnnotationComposer extends Composer<_$AppDatabase, $FavoritesTable> {
  $$FavoritesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get targetId =>
      $composableBuilder(column: $table.targetId, builder: (column) => column);

  GeneratedColumn<String> get displayName =>
      $composableBuilder(column: $table.displayName, builder: (column) => column);

  GeneratedColumn<String> get routeDirection =>
      $composableBuilder(column: $table.routeDirection, builder: (column) => column);

  GeneratedColumn<int> get stationSequence =>
      $composableBuilder(column: $table.stationSequence, builder: (column) => column);

  GeneratedColumn<int> get createdAtMs =>
      $composableBuilder(column: $table.createdAtMs, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);
}

class $$FavoritesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $FavoritesTable,
          Favorite,
          $$FavoritesTableFilterComposer,
          $$FavoritesTableOrderingComposer,
          $$FavoritesTableAnnotationComposer,
          $$FavoritesTableCreateCompanionBuilder,
          $$FavoritesTableUpdateCompanionBuilder,
          (Favorite, BaseReferences<_$AppDatabase, $FavoritesTable, Favorite>),
          Favorite,
          PrefetchHooks Function()
        > {
  $$FavoritesTableTableManager(_$AppDatabase db, $FavoritesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$FavoritesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$FavoritesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FavoritesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> targetId = const Value.absent(),
                Value<String> displayName = const Value.absent(),
                Value<String?> routeDirection = const Value.absent(),
                Value<int?> stationSequence = const Value.absent(),
                Value<int> createdAtMs = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
              }) => FavoritesCompanion(
                id: id,
                kind: kind,
                targetId: targetId,
                displayName: displayName,
                routeDirection: routeDirection,
                stationSequence: stationSequence,
                createdAtMs: createdAtMs,
                sortOrder: sortOrder,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String kind,
                required String targetId,
                required String displayName,
                Value<String?> routeDirection = const Value.absent(),
                Value<int?> stationSequence = const Value.absent(),
                required int createdAtMs,
                Value<int> sortOrder = const Value.absent(),
              }) => FavoritesCompanion.insert(
                id: id,
                kind: kind,
                targetId: targetId,
                displayName: displayName,
                routeDirection: routeDirection,
                stationSequence: stationSequence,
                createdAtMs: createdAtMs,
                sortOrder: sortOrder,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$FavoritesTable, Favorite>(table),
                  BaseReferences<_$AppDatabase, $FavoritesTable, Favorite>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$FavoritesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $FavoritesTable,
      Favorite,
      $$FavoritesTableFilterComposer,
      $$FavoritesTableOrderingComposer,
      $$FavoritesTableAnnotationComposer,
      $$FavoritesTableCreateCompanionBuilder,
      $$FavoritesTableUpdateCompanionBuilder,
      (Favorite, BaseReferences<_$AppDatabase, $FavoritesTable, Favorite>),
      Favorite,
      PrefetchHooks Function()
    >;
typedef $$VehicleCacheTableCreateCompanionBuilder = VehicleCacheCompanion Function({
  Value<int> id,
  required String lineName,
  required String direction,
  required String busNumber,
  required String status,
  required String statusTypeRaw,
  required double lat,
  required double lng,
  Value<String?> focusStationName,
  Value<double?> distanceToNextStopM,
  Value<double?> headingDegrees,
  Value<int?> stationIndex,
  Value<String?> busType,
  required int observedAtMs,
  required int fetchedAtMs,
});
typedef $$VehicleCacheTableUpdateCompanionBuilder = VehicleCacheCompanion Function({
  Value<int> id,
  Value<String> lineName,
  Value<String> direction,
  Value<String> busNumber,
  Value<String> status,
  Value<String> statusTypeRaw,
  Value<double> lat,
  Value<double> lng,
  Value<String?> focusStationName,
  Value<double?> distanceToNextStopM,
  Value<double?> headingDegrees,
  Value<int?> stationIndex,
  Value<String?> busType,
  Value<int> observedAtMs,
  Value<int> fetchedAtMs,
});

class $$VehicleCacheTableFilterComposer extends Composer<_$AppDatabase, $VehicleCacheTable> {
  $$VehicleCacheTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get lineName =>
      $composableBuilder(column: $table.lineName, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get busNumber =>
      $composableBuilder(column: $table.busNumber, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get statusTypeRaw =>
      $composableBuilder(column: $table.statusTypeRaw, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get lat =>
      $composableBuilder(column: $table.lat, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get lng =>
      $composableBuilder(column: $table.lng, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get focusStationName => $composableBuilder(
    column: $table.focusStationName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get distanceToNextStopM => $composableBuilder(
    column: $table.distanceToNextStopM,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get headingDegrees =>
      $composableBuilder(column: $table.headingDegrees, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get stationIndex =>
      $composableBuilder(column: $table.stationIndex, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get busType =>
      $composableBuilder(column: $table.busType, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get observedAtMs =>
      $composableBuilder(column: $table.observedAtMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get fetchedAtMs =>
      $composableBuilder(column: $table.fetchedAtMs, builder: (column) => ColumnFilters(column));
}

class $$VehicleCacheTableOrderingComposer extends Composer<_$AppDatabase, $VehicleCacheTable> {
  $$VehicleCacheTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get lineName =>
      $composableBuilder(column: $table.lineName, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get busNumber =>
      $composableBuilder(column: $table.busNumber, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get statusTypeRaw => $composableBuilder(
    column: $table.statusTypeRaw,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lat =>
      $composableBuilder(column: $table.lat, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get lng =>
      $composableBuilder(column: $table.lng, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get focusStationName => $composableBuilder(
    column: $table.focusStationName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get distanceToNextStopM => $composableBuilder(
    column: $table.distanceToNextStopM,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get headingDegrees => $composableBuilder(
    column: $table.headingDegrees,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stationIndex =>
      $composableBuilder(column: $table.stationIndex, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get busType =>
      $composableBuilder(column: $table.busType, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get observedAtMs =>
      $composableBuilder(column: $table.observedAtMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get fetchedAtMs =>
      $composableBuilder(column: $table.fetchedAtMs, builder: (column) => ColumnOrderings(column));
}

class $$VehicleCacheTableAnnotationComposer extends Composer<_$AppDatabase, $VehicleCacheTable> {
  $$VehicleCacheTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get lineName =>
      $composableBuilder(column: $table.lineName, builder: (column) => column);

  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<String> get busNumber =>
      $composableBuilder(column: $table.busNumber, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get statusTypeRaw =>
      $composableBuilder(column: $table.statusTypeRaw, builder: (column) => column);

  GeneratedColumn<double> get lat =>
      $composableBuilder(column: $table.lat, builder: (column) => column);

  GeneratedColumn<double> get lng =>
      $composableBuilder(column: $table.lng, builder: (column) => column);

  GeneratedColumn<String> get focusStationName =>
      $composableBuilder(column: $table.focusStationName, builder: (column) => column);

  GeneratedColumn<double> get distanceToNextStopM =>
      $composableBuilder(column: $table.distanceToNextStopM, builder: (column) => column);

  GeneratedColumn<double> get headingDegrees =>
      $composableBuilder(column: $table.headingDegrees, builder: (column) => column);

  GeneratedColumn<int> get stationIndex =>
      $composableBuilder(column: $table.stationIndex, builder: (column) => column);

  GeneratedColumn<String> get busType =>
      $composableBuilder(column: $table.busType, builder: (column) => column);

  GeneratedColumn<int> get observedAtMs =>
      $composableBuilder(column: $table.observedAtMs, builder: (column) => column);

  GeneratedColumn<int> get fetchedAtMs =>
      $composableBuilder(column: $table.fetchedAtMs, builder: (column) => column);
}

class $$VehicleCacheTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $VehicleCacheTable,
          VehicleCacheData,
          $$VehicleCacheTableFilterComposer,
          $$VehicleCacheTableOrderingComposer,
          $$VehicleCacheTableAnnotationComposer,
          $$VehicleCacheTableCreateCompanionBuilder,
          $$VehicleCacheTableUpdateCompanionBuilder,
          (VehicleCacheData, BaseReferences<_$AppDatabase, $VehicleCacheTable, VehicleCacheData>),
          VehicleCacheData,
          PrefetchHooks Function()
        > {
  $$VehicleCacheTableTableManager(_$AppDatabase db, $VehicleCacheTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$VehicleCacheTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$VehicleCacheTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$VehicleCacheTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> lineName = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<String> busNumber = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> statusTypeRaw = const Value.absent(),
                Value<double> lat = const Value.absent(),
                Value<double> lng = const Value.absent(),
                Value<String?> focusStationName = const Value.absent(),
                Value<double?> distanceToNextStopM = const Value.absent(),
                Value<double?> headingDegrees = const Value.absent(),
                Value<int?> stationIndex = const Value.absent(),
                Value<String?> busType = const Value.absent(),
                Value<int> observedAtMs = const Value.absent(),
                Value<int> fetchedAtMs = const Value.absent(),
              }) => VehicleCacheCompanion(
                id: id,
                lineName: lineName,
                direction: direction,
                busNumber: busNumber,
                status: status,
                statusTypeRaw: statusTypeRaw,
                lat: lat,
                lng: lng,
                focusStationName: focusStationName,
                distanceToNextStopM: distanceToNextStopM,
                headingDegrees: headingDegrees,
                stationIndex: stationIndex,
                busType: busType,
                observedAtMs: observedAtMs,
                fetchedAtMs: fetchedAtMs,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String lineName,
                required String direction,
                required String busNumber,
                required String status,
                required String statusTypeRaw,
                required double lat,
                required double lng,
                Value<String?> focusStationName = const Value.absent(),
                Value<double?> distanceToNextStopM = const Value.absent(),
                Value<double?> headingDegrees = const Value.absent(),
                Value<int?> stationIndex = const Value.absent(),
                Value<String?> busType = const Value.absent(),
                required int observedAtMs,
                required int fetchedAtMs,
              }) => VehicleCacheCompanion.insert(
                id: id,
                lineName: lineName,
                direction: direction,
                busNumber: busNumber,
                status: status,
                statusTypeRaw: statusTypeRaw,
                lat: lat,
                lng: lng,
                focusStationName: focusStationName,
                distanceToNextStopM: distanceToNextStopM,
                headingDegrees: headingDegrees,
                stationIndex: stationIndex,
                busType: busType,
                observedAtMs: observedAtMs,
                fetchedAtMs: fetchedAtMs,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$VehicleCacheTable, VehicleCacheData>(table),
                  BaseReferences<_$AppDatabase, $VehicleCacheTable, VehicleCacheData>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$VehicleCacheTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $VehicleCacheTable,
      VehicleCacheData,
      $$VehicleCacheTableFilterComposer,
      $$VehicleCacheTableOrderingComposer,
      $$VehicleCacheTableAnnotationComposer,
      $$VehicleCacheTableCreateCompanionBuilder,
      $$VehicleCacheTableUpdateCompanionBuilder,
      (VehicleCacheData, BaseReferences<_$AppDatabase, $VehicleCacheTable, VehicleCacheData>),
      VehicleCacheData,
      PrefetchHooks Function()
    >;
typedef $$EtaHistoryTableCreateCompanionBuilder = EtaHistoryCompanion Function({
  Value<int> id,
  required String lineName,
  required String direction,
  required String stopName,
  required int predictedArrivalAtMs,
  Value<int?> predictedEtaSeconds,
  required String model,
  Value<int?> observedArrivalAtMs,
  Value<int?> deviationSeconds,
  required int recordedAtMs,
});
typedef $$EtaHistoryTableUpdateCompanionBuilder = EtaHistoryCompanion Function({
  Value<int> id,
  Value<String> lineName,
  Value<String> direction,
  Value<String> stopName,
  Value<int> predictedArrivalAtMs,
  Value<int?> predictedEtaSeconds,
  Value<String> model,
  Value<int?> observedArrivalAtMs,
  Value<int?> deviationSeconds,
  Value<int> recordedAtMs,
});

class $$EtaHistoryTableFilterComposer extends Composer<_$AppDatabase, $EtaHistoryTable> {
  $$EtaHistoryTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get lineName =>
      $composableBuilder(column: $table.lineName, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get stopName =>
      $composableBuilder(column: $table.stopName, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get predictedArrivalAtMs => $composableBuilder(
    column: $table.predictedArrivalAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get predictedEtaSeconds => $composableBuilder(
    column: $table.predictedEtaSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get model =>
      $composableBuilder(column: $table.model, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get observedArrivalAtMs => $composableBuilder(
    column: $table.observedArrivalAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deviationSeconds => $composableBuilder(
    column: $table.deviationSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get recordedAtMs =>
      $composableBuilder(column: $table.recordedAtMs, builder: (column) => ColumnFilters(column));
}

class $$EtaHistoryTableOrderingComposer extends Composer<_$AppDatabase, $EtaHistoryTable> {
  $$EtaHistoryTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get lineName =>
      $composableBuilder(column: $table.lineName, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get stopName =>
      $composableBuilder(column: $table.stopName, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get predictedArrivalAtMs => $composableBuilder(
    column: $table.predictedArrivalAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get predictedEtaSeconds => $composableBuilder(
    column: $table.predictedEtaSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get model =>
      $composableBuilder(column: $table.model, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get observedArrivalAtMs => $composableBuilder(
    column: $table.observedArrivalAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deviationSeconds => $composableBuilder(
    column: $table.deviationSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get recordedAtMs =>
      $composableBuilder(column: $table.recordedAtMs, builder: (column) => ColumnOrderings(column));
}

class $$EtaHistoryTableAnnotationComposer extends Composer<_$AppDatabase, $EtaHistoryTable> {
  $$EtaHistoryTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id => $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get lineName =>
      $composableBuilder(column: $table.lineName, builder: (column) => column);

  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<String> get stopName =>
      $composableBuilder(column: $table.stopName, builder: (column) => column);

  GeneratedColumn<int> get predictedArrivalAtMs =>
      $composableBuilder(column: $table.predictedArrivalAtMs, builder: (column) => column);

  GeneratedColumn<int> get predictedEtaSeconds =>
      $composableBuilder(column: $table.predictedEtaSeconds, builder: (column) => column);

  GeneratedColumn<String> get model =>
      $composableBuilder(column: $table.model, builder: (column) => column);

  GeneratedColumn<int> get observedArrivalAtMs =>
      $composableBuilder(column: $table.observedArrivalAtMs, builder: (column) => column);

  GeneratedColumn<int> get deviationSeconds =>
      $composableBuilder(column: $table.deviationSeconds, builder: (column) => column);

  GeneratedColumn<int> get recordedAtMs =>
      $composableBuilder(column: $table.recordedAtMs, builder: (column) => column);
}

class $$EtaHistoryTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $EtaHistoryTable,
          EtaHistoryData,
          $$EtaHistoryTableFilterComposer,
          $$EtaHistoryTableOrderingComposer,
          $$EtaHistoryTableAnnotationComposer,
          $$EtaHistoryTableCreateCompanionBuilder,
          $$EtaHistoryTableUpdateCompanionBuilder,
          (EtaHistoryData, BaseReferences<_$AppDatabase, $EtaHistoryTable, EtaHistoryData>),
          EtaHistoryData,
          PrefetchHooks Function()
        > {
  $$EtaHistoryTableTableManager(_$AppDatabase db, $EtaHistoryTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$EtaHistoryTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$EtaHistoryTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$EtaHistoryTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> lineName = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<String> stopName = const Value.absent(),
                Value<int> predictedArrivalAtMs = const Value.absent(),
                Value<int?> predictedEtaSeconds = const Value.absent(),
                Value<String> model = const Value.absent(),
                Value<int?> observedArrivalAtMs = const Value.absent(),
                Value<int?> deviationSeconds = const Value.absent(),
                Value<int> recordedAtMs = const Value.absent(),
              }) => EtaHistoryCompanion(
                id: id,
                lineName: lineName,
                direction: direction,
                stopName: stopName,
                predictedArrivalAtMs: predictedArrivalAtMs,
                predictedEtaSeconds: predictedEtaSeconds,
                model: model,
                observedArrivalAtMs: observedArrivalAtMs,
                deviationSeconds: deviationSeconds,
                recordedAtMs: recordedAtMs,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String lineName,
                required String direction,
                required String stopName,
                required int predictedArrivalAtMs,
                Value<int?> predictedEtaSeconds = const Value.absent(),
                required String model,
                Value<int?> observedArrivalAtMs = const Value.absent(),
                Value<int?> deviationSeconds = const Value.absent(),
                required int recordedAtMs,
              }) => EtaHistoryCompanion.insert(
                id: id,
                lineName: lineName,
                direction: direction,
                stopName: stopName,
                predictedArrivalAtMs: predictedArrivalAtMs,
                predictedEtaSeconds: predictedEtaSeconds,
                model: model,
                observedArrivalAtMs: observedArrivalAtMs,
                deviationSeconds: deviationSeconds,
                recordedAtMs: recordedAtMs,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$EtaHistoryTable, EtaHistoryData>(table),
                  BaseReferences<_$AppDatabase, $EtaHistoryTable, EtaHistoryData>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$EtaHistoryTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $EtaHistoryTable,
      EtaHistoryData,
      $$EtaHistoryTableFilterComposer,
      $$EtaHistoryTableOrderingComposer,
      $$EtaHistoryTableAnnotationComposer,
      $$EtaHistoryTableCreateCompanionBuilder,
      $$EtaHistoryTableUpdateCompanionBuilder,
      (EtaHistoryData, BaseReferences<_$AppDatabase, $EtaHistoryTable, EtaHistoryData>),
      EtaHistoryData,
      PrefetchHooks Function()
    >;
typedef $$PackMetaTableCreateCompanionBuilder = PackMetaCompanion Function({
  required String version,
  required int generatedAtMs,
  Value<int?> coverageFromMs,
  Value<int?> coverageToMs,
  required String signature,
  required int fileCount,
  required int importedAtMs,
  Value<bool> isActive,
  Value<int> rowid,
});
typedef $$PackMetaTableUpdateCompanionBuilder = PackMetaCompanion Function({
  Value<String> version,
  Value<int> generatedAtMs,
  Value<int?> coverageFromMs,
  Value<int?> coverageToMs,
  Value<String> signature,
  Value<int> fileCount,
  Value<int> importedAtMs,
  Value<bool> isActive,
  Value<int> rowid,
});

class $$PackMetaTableFilterComposer extends Composer<_$AppDatabase, $PackMetaTable> {
  $$PackMetaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get version =>
      $composableBuilder(column: $table.version, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get generatedAtMs =>
      $composableBuilder(column: $table.generatedAtMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get coverageFromMs =>
      $composableBuilder(column: $table.coverageFromMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get coverageToMs =>
      $composableBuilder(column: $table.coverageToMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get signature =>
      $composableBuilder(column: $table.signature, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get fileCount =>
      $composableBuilder(column: $table.fileCount, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get importedAtMs =>
      $composableBuilder(column: $table.importedAtMs, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isActive =>
      $composableBuilder(column: $table.isActive, builder: (column) => ColumnFilters(column));
}

class $$PackMetaTableOrderingComposer extends Composer<_$AppDatabase, $PackMetaTable> {
  $$PackMetaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get version =>
      $composableBuilder(column: $table.version, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get generatedAtMs => $composableBuilder(
    column: $table.generatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get coverageFromMs => $composableBuilder(
    column: $table.coverageFromMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get coverageToMs =>
      $composableBuilder(column: $table.coverageToMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get signature =>
      $composableBuilder(column: $table.signature, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get fileCount =>
      $composableBuilder(column: $table.fileCount, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get importedAtMs =>
      $composableBuilder(column: $table.importedAtMs, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isActive =>
      $composableBuilder(column: $table.isActive, builder: (column) => ColumnOrderings(column));
}

class $$PackMetaTableAnnotationComposer extends Composer<_$AppDatabase, $PackMetaTable> {
  $$PackMetaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<int> get generatedAtMs =>
      $composableBuilder(column: $table.generatedAtMs, builder: (column) => column);

  GeneratedColumn<int> get coverageFromMs =>
      $composableBuilder(column: $table.coverageFromMs, builder: (column) => column);

  GeneratedColumn<int> get coverageToMs =>
      $composableBuilder(column: $table.coverageToMs, builder: (column) => column);

  GeneratedColumn<String> get signature =>
      $composableBuilder(column: $table.signature, builder: (column) => column);

  GeneratedColumn<int> get fileCount =>
      $composableBuilder(column: $table.fileCount, builder: (column) => column);

  GeneratedColumn<int> get importedAtMs =>
      $composableBuilder(column: $table.importedAtMs, builder: (column) => column);

  GeneratedColumn<bool> get isActive =>
      $composableBuilder(column: $table.isActive, builder: (column) => column);
}

class $$PackMetaTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PackMetaTable,
          PackMetaData,
          $$PackMetaTableFilterComposer,
          $$PackMetaTableOrderingComposer,
          $$PackMetaTableAnnotationComposer,
          $$PackMetaTableCreateCompanionBuilder,
          $$PackMetaTableUpdateCompanionBuilder,
          (PackMetaData, BaseReferences<_$AppDatabase, $PackMetaTable, PackMetaData>),
          PackMetaData,
          PrefetchHooks Function()
        > {
  $$PackMetaTableTableManager(_$AppDatabase db, $PackMetaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$PackMetaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$PackMetaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PackMetaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> version = const Value.absent(),
                Value<int> generatedAtMs = const Value.absent(),
                Value<int?> coverageFromMs = const Value.absent(),
                Value<int?> coverageToMs = const Value.absent(),
                Value<String> signature = const Value.absent(),
                Value<int> fileCount = const Value.absent(),
                Value<int> importedAtMs = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PackMetaCompanion(
                version: version,
                generatedAtMs: generatedAtMs,
                coverageFromMs: coverageFromMs,
                coverageToMs: coverageToMs,
                signature: signature,
                fileCount: fileCount,
                importedAtMs: importedAtMs,
                isActive: isActive,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String version,
                required int generatedAtMs,
                Value<int?> coverageFromMs = const Value.absent(),
                Value<int?> coverageToMs = const Value.absent(),
                required String signature,
                required int fileCount,
                required int importedAtMs,
                Value<bool> isActive = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PackMetaCompanion.insert(
                version: version,
                generatedAtMs: generatedAtMs,
                coverageFromMs: coverageFromMs,
                coverageToMs: coverageToMs,
                signature: signature,
                fileCount: fileCount,
                importedAtMs: importedAtMs,
                isActive: isActive,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PackMetaTable, PackMetaData>(table),
                  BaseReferences<_$AppDatabase, $PackMetaTable, PackMetaData>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PackMetaTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PackMetaTable,
      PackMetaData,
      $$PackMetaTableFilterComposer,
      $$PackMetaTableOrderingComposer,
      $$PackMetaTableAnnotationComposer,
      $$PackMetaTableCreateCompanionBuilder,
      $$PackMetaTableUpdateCompanionBuilder,
      (PackMetaData, BaseReferences<_$AppDatabase, $PackMetaTable, PackMetaData>),
      PackMetaData,
      PrefetchHooks Function()
    >;
typedef $$PunctualityBucketsTableCreateCompanionBuilder = PunctualityBucketsCompanion Function({
  required String line,
  required String direction,
  required String period,
  required int samples,
  Value<int> undecidedSamples,
  Value<int> unmatchedSamples,
  Value<int> ambiguousSamples,
  Value<double?> onTimeRatio,
  Value<int?> medianDeviationSeconds,
  Value<int?> p90DeviationSeconds,
  Value<int> rowid,
});
typedef $$PunctualityBucketsTableUpdateCompanionBuilder = PunctualityBucketsCompanion Function({
  Value<String> line,
  Value<String> direction,
  Value<String> period,
  Value<int> samples,
  Value<int> undecidedSamples,
  Value<int> unmatchedSamples,
  Value<int> ambiguousSamples,
  Value<double?> onTimeRatio,
  Value<int?> medianDeviationSeconds,
  Value<int?> p90DeviationSeconds,
  Value<int> rowid,
});

class $$PunctualityBucketsTableFilterComposer
    extends Composer<_$AppDatabase, $PunctualityBucketsTable> {
  $$PunctualityBucketsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get line =>
      $composableBuilder(column: $table.line, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get period =>
      $composableBuilder(column: $table.period, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get samples =>
      $composableBuilder(column: $table.samples, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get undecidedSamples => $composableBuilder(
    column: $table.undecidedSamples,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get unmatchedSamples => $composableBuilder(
    column: $table.unmatchedSamples,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ambiguousSamples => $composableBuilder(
    column: $table.ambiguousSamples,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get onTimeRatio =>
      $composableBuilder(column: $table.onTimeRatio, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get medianDeviationSeconds => $composableBuilder(
    column: $table.medianDeviationSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get p90DeviationSeconds => $composableBuilder(
    column: $table.p90DeviationSeconds,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PunctualityBucketsTableOrderingComposer
    extends Composer<_$AppDatabase, $PunctualityBucketsTable> {
  $$PunctualityBucketsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get line =>
      $composableBuilder(column: $table.line, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get period =>
      $composableBuilder(column: $table.period, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get samples =>
      $composableBuilder(column: $table.samples, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get undecidedSamples => $composableBuilder(
    column: $table.undecidedSamples,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get unmatchedSamples => $composableBuilder(
    column: $table.unmatchedSamples,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ambiguousSamples => $composableBuilder(
    column: $table.ambiguousSamples,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get onTimeRatio =>
      $composableBuilder(column: $table.onTimeRatio, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get medianDeviationSeconds => $composableBuilder(
    column: $table.medianDeviationSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get p90DeviationSeconds => $composableBuilder(
    column: $table.p90DeviationSeconds,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PunctualityBucketsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PunctualityBucketsTable> {
  $$PunctualityBucketsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get line =>
      $composableBuilder(column: $table.line, builder: (column) => column);

  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<String> get period =>
      $composableBuilder(column: $table.period, builder: (column) => column);

  GeneratedColumn<int> get samples =>
      $composableBuilder(column: $table.samples, builder: (column) => column);

  GeneratedColumn<int> get undecidedSamples =>
      $composableBuilder(column: $table.undecidedSamples, builder: (column) => column);

  GeneratedColumn<int> get unmatchedSamples =>
      $composableBuilder(column: $table.unmatchedSamples, builder: (column) => column);

  GeneratedColumn<int> get ambiguousSamples =>
      $composableBuilder(column: $table.ambiguousSamples, builder: (column) => column);

  GeneratedColumn<double> get onTimeRatio =>
      $composableBuilder(column: $table.onTimeRatio, builder: (column) => column);

  GeneratedColumn<int> get medianDeviationSeconds =>
      $composableBuilder(column: $table.medianDeviationSeconds, builder: (column) => column);

  GeneratedColumn<int> get p90DeviationSeconds =>
      $composableBuilder(column: $table.p90DeviationSeconds, builder: (column) => column);
}

class $$PunctualityBucketsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PunctualityBucketsTable,
          PunctualityBucket,
          $$PunctualityBucketsTableFilterComposer,
          $$PunctualityBucketsTableOrderingComposer,
          $$PunctualityBucketsTableAnnotationComposer,
          $$PunctualityBucketsTableCreateCompanionBuilder,
          $$PunctualityBucketsTableUpdateCompanionBuilder,
          (
            PunctualityBucket,
            BaseReferences<_$AppDatabase, $PunctualityBucketsTable, PunctualityBucket>,
          ),
          PunctualityBucket,
          PrefetchHooks Function()
        > {
  $$PunctualityBucketsTableTableManager(_$AppDatabase db, $PunctualityBucketsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PunctualityBucketsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PunctualityBucketsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PunctualityBucketsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> line = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<String> period = const Value.absent(),
                Value<int> samples = const Value.absent(),
                Value<int> undecidedSamples = const Value.absent(),
                Value<int> unmatchedSamples = const Value.absent(),
                Value<int> ambiguousSamples = const Value.absent(),
                Value<double?> onTimeRatio = const Value.absent(),
                Value<int?> medianDeviationSeconds = const Value.absent(),
                Value<int?> p90DeviationSeconds = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PunctualityBucketsCompanion(
                line: line,
                direction: direction,
                period: period,
                samples: samples,
                undecidedSamples: undecidedSamples,
                unmatchedSamples: unmatchedSamples,
                ambiguousSamples: ambiguousSamples,
                onTimeRatio: onTimeRatio,
                medianDeviationSeconds: medianDeviationSeconds,
                p90DeviationSeconds: p90DeviationSeconds,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String line,
                required String direction,
                required String period,
                required int samples,
                Value<int> undecidedSamples = const Value.absent(),
                Value<int> unmatchedSamples = const Value.absent(),
                Value<int> ambiguousSamples = const Value.absent(),
                Value<double?> onTimeRatio = const Value.absent(),
                Value<int?> medianDeviationSeconds = const Value.absent(),
                Value<int?> p90DeviationSeconds = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PunctualityBucketsCompanion.insert(
                line: line,
                direction: direction,
                period: period,
                samples: samples,
                undecidedSamples: undecidedSamples,
                unmatchedSamples: unmatchedSamples,
                ambiguousSamples: ambiguousSamples,
                onTimeRatio: onTimeRatio,
                medianDeviationSeconds: medianDeviationSeconds,
                p90DeviationSeconds: p90DeviationSeconds,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PunctualityBucketsTable, PunctualityBucket>(table),
                  BaseReferences<_$AppDatabase, $PunctualityBucketsTable, PunctualityBucket>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PunctualityBucketsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PunctualityBucketsTable,
      PunctualityBucket,
      $$PunctualityBucketsTableFilterComposer,
      $$PunctualityBucketsTableOrderingComposer,
      $$PunctualityBucketsTableAnnotationComposer,
      $$PunctualityBucketsTableCreateCompanionBuilder,
      $$PunctualityBucketsTableUpdateCompanionBuilder,
      (
        PunctualityBucket,
        BaseReferences<_$AppDatabase, $PunctualityBucketsTable, PunctualityBucket>,
      ),
      PunctualityBucket,
      PrefetchHooks Function()
    >;
typedef $$AttendanceDaysTableCreateCompanionBuilder = AttendanceDaysCompanion Function({
  required String line,
  required String direction,
  required String date,
  required int vehicles,
  required int observations,
  Value<int> rowid,
});
typedef $$AttendanceDaysTableUpdateCompanionBuilder = AttendanceDaysCompanion Function({
  Value<String> line,
  Value<String> direction,
  Value<String> date,
  Value<int> vehicles,
  Value<int> observations,
  Value<int> rowid,
});

class $$AttendanceDaysTableFilterComposer extends Composer<_$AppDatabase, $AttendanceDaysTable> {
  $$AttendanceDaysTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get line =>
      $composableBuilder(column: $table.line, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get vehicles =>
      $composableBuilder(column: $table.vehicles, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get observations =>
      $composableBuilder(column: $table.observations, builder: (column) => ColumnFilters(column));
}

class $$AttendanceDaysTableOrderingComposer extends Composer<_$AppDatabase, $AttendanceDaysTable> {
  $$AttendanceDaysTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get line =>
      $composableBuilder(column: $table.line, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get vehicles =>
      $composableBuilder(column: $table.vehicles, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get observations =>
      $composableBuilder(column: $table.observations, builder: (column) => ColumnOrderings(column));
}

class $$AttendanceDaysTableAnnotationComposer
    extends Composer<_$AppDatabase, $AttendanceDaysTable> {
  $$AttendanceDaysTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get line =>
      $composableBuilder(column: $table.line, builder: (column) => column);

  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<String> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<int> get vehicles =>
      $composableBuilder(column: $table.vehicles, builder: (column) => column);

  GeneratedColumn<int> get observations =>
      $composableBuilder(column: $table.observations, builder: (column) => column);
}

class $$AttendanceDaysTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AttendanceDaysTable,
          AttendanceDay,
          $$AttendanceDaysTableFilterComposer,
          $$AttendanceDaysTableOrderingComposer,
          $$AttendanceDaysTableAnnotationComposer,
          $$AttendanceDaysTableCreateCompanionBuilder,
          $$AttendanceDaysTableUpdateCompanionBuilder,
          (AttendanceDay, BaseReferences<_$AppDatabase, $AttendanceDaysTable, AttendanceDay>),
          AttendanceDay,
          PrefetchHooks Function()
        > {
  $$AttendanceDaysTableTableManager(_$AppDatabase db, $AttendanceDaysTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AttendanceDaysTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AttendanceDaysTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AttendanceDaysTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> line = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<String> date = const Value.absent(),
                Value<int> vehicles = const Value.absent(),
                Value<int> observations = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AttendanceDaysCompanion(
                line: line,
                direction: direction,
                date: date,
                vehicles: vehicles,
                observations: observations,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String line,
                required String direction,
                required String date,
                required int vehicles,
                required int observations,
                Value<int> rowid = const Value.absent(),
              }) => AttendanceDaysCompanion.insert(
                line: line,
                direction: direction,
                date: date,
                vehicles: vehicles,
                observations: observations,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AttendanceDaysTable, AttendanceDay>(table),
                  BaseReferences<_$AppDatabase, $AttendanceDaysTable, AttendanceDay>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AttendanceDaysTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AttendanceDaysTable,
      AttendanceDay,
      $$AttendanceDaysTableFilterComposer,
      $$AttendanceDaysTableOrderingComposer,
      $$AttendanceDaysTableAnnotationComposer,
      $$AttendanceDaysTableCreateCompanionBuilder,
      $$AttendanceDaysTableUpdateCompanionBuilder,
      (AttendanceDay, BaseReferences<_$AppDatabase, $AttendanceDaysTable, AttendanceDay>),
      AttendanceDay,
      PrefetchHooks Function()
    >;
typedef $$AttendanceSummariesTableCreateCompanionBuilder = AttendanceSummariesCompanion Function({
  required String line,
  required String direction,
  Value<int?> medianVehiclesPerDay,
  Value<int> rowid,
});
typedef $$AttendanceSummariesTableUpdateCompanionBuilder = AttendanceSummariesCompanion Function({
  Value<String> line,
  Value<String> direction,
  Value<int?> medianVehiclesPerDay,
  Value<int> rowid,
});

class $$AttendanceSummariesTableFilterComposer
    extends Composer<_$AppDatabase, $AttendanceSummariesTable> {
  $$AttendanceSummariesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get line =>
      $composableBuilder(column: $table.line, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get medianVehiclesPerDay => $composableBuilder(
    column: $table.medianVehiclesPerDay,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AttendanceSummariesTableOrderingComposer
    extends Composer<_$AppDatabase, $AttendanceSummariesTable> {
  $$AttendanceSummariesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get line =>
      $composableBuilder(column: $table.line, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get medianVehiclesPerDay => $composableBuilder(
    column: $table.medianVehiclesPerDay,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AttendanceSummariesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AttendanceSummariesTable> {
  $$AttendanceSummariesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get line =>
      $composableBuilder(column: $table.line, builder: (column) => column);

  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<int> get medianVehiclesPerDay =>
      $composableBuilder(column: $table.medianVehiclesPerDay, builder: (column) => column);
}

class $$AttendanceSummariesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AttendanceSummariesTable,
          AttendanceSummary,
          $$AttendanceSummariesTableFilterComposer,
          $$AttendanceSummariesTableOrderingComposer,
          $$AttendanceSummariesTableAnnotationComposer,
          $$AttendanceSummariesTableCreateCompanionBuilder,
          $$AttendanceSummariesTableUpdateCompanionBuilder,
          (
            AttendanceSummary,
            BaseReferences<_$AppDatabase, $AttendanceSummariesTable, AttendanceSummary>,
          ),
          AttendanceSummary,
          PrefetchHooks Function()
        > {
  $$AttendanceSummariesTableTableManager(_$AppDatabase db, $AttendanceSummariesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AttendanceSummariesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AttendanceSummariesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AttendanceSummariesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> line = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<int?> medianVehiclesPerDay = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AttendanceSummariesCompanion(
                line: line,
                direction: direction,
                medianVehiclesPerDay: medianVehiclesPerDay,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String line,
                required String direction,
                Value<int?> medianVehiclesPerDay = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AttendanceSummariesCompanion.insert(
                line: line,
                direction: direction,
                medianVehiclesPerDay: medianVehiclesPerDay,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AttendanceSummariesTable, AttendanceSummary>(table),
                  BaseReferences<_$AppDatabase, $AttendanceSummariesTable, AttendanceSummary>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AttendanceSummariesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AttendanceSummariesTable,
      AttendanceSummary,
      $$AttendanceSummariesTableFilterComposer,
      $$AttendanceSummariesTableOrderingComposer,
      $$AttendanceSummariesTableAnnotationComposer,
      $$AttendanceSummariesTableCreateCompanionBuilder,
      $$AttendanceSummariesTableUpdateCompanionBuilder,
      (
        AttendanceSummary,
        BaseReferences<_$AppDatabase, $AttendanceSummariesTable, AttendanceSummary>,
      ),
      AttendanceSummary,
      PrefetchHooks Function()
    >;
typedef $$CompareEntriesTableCreateCompanionBuilder = CompareEntriesCompanion Function({
  required String routeId,
  required String direction,
  required int slot,
  Value<int> colorVariant,
  Value<bool> visible,
  required int addedAtMs,
  Value<int> rowid,
});
typedef $$CompareEntriesTableUpdateCompanionBuilder = CompareEntriesCompanion Function({
  Value<String> routeId,
  Value<String> direction,
  Value<int> slot,
  Value<int> colorVariant,
  Value<bool> visible,
  Value<int> addedAtMs,
  Value<int> rowid,
});

class $$CompareEntriesTableFilterComposer extends Composer<_$AppDatabase, $CompareEntriesTable> {
  $$CompareEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get routeId =>
      $composableBuilder(column: $table.routeId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get slot =>
      $composableBuilder(column: $table.slot, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get colorVariant =>
      $composableBuilder(column: $table.colorVariant, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get visible =>
      $composableBuilder(column: $table.visible, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get addedAtMs =>
      $composableBuilder(column: $table.addedAtMs, builder: (column) => ColumnFilters(column));
}

class $$CompareEntriesTableOrderingComposer extends Composer<_$AppDatabase, $CompareEntriesTable> {
  $$CompareEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get routeId =>
      $composableBuilder(column: $table.routeId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get slot =>
      $composableBuilder(column: $table.slot, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get colorVariant =>
      $composableBuilder(column: $table.colorVariant, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get visible =>
      $composableBuilder(column: $table.visible, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get addedAtMs =>
      $composableBuilder(column: $table.addedAtMs, builder: (column) => ColumnOrderings(column));
}

class $$CompareEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CompareEntriesTable> {
  $$CompareEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get routeId =>
      $composableBuilder(column: $table.routeId, builder: (column) => column);

  GeneratedColumn<String> get direction =>
      $composableBuilder(column: $table.direction, builder: (column) => column);

  GeneratedColumn<int> get slot =>
      $composableBuilder(column: $table.slot, builder: (column) => column);

  GeneratedColumn<int> get colorVariant =>
      $composableBuilder(column: $table.colorVariant, builder: (column) => column);

  GeneratedColumn<bool> get visible =>
      $composableBuilder(column: $table.visible, builder: (column) => column);

  GeneratedColumn<int> get addedAtMs =>
      $composableBuilder(column: $table.addedAtMs, builder: (column) => column);
}

class $$CompareEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CompareEntriesTable,
          CompareEntry,
          $$CompareEntriesTableFilterComposer,
          $$CompareEntriesTableOrderingComposer,
          $$CompareEntriesTableAnnotationComposer,
          $$CompareEntriesTableCreateCompanionBuilder,
          $$CompareEntriesTableUpdateCompanionBuilder,
          (CompareEntry, BaseReferences<_$AppDatabase, $CompareEntriesTable, CompareEntry>),
          CompareEntry,
          PrefetchHooks Function()
        > {
  $$CompareEntriesTableTableManager(_$AppDatabase db, $CompareEntriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CompareEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CompareEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CompareEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> routeId = const Value.absent(),
                Value<String> direction = const Value.absent(),
                Value<int> slot = const Value.absent(),
                Value<int> colorVariant = const Value.absent(),
                Value<bool> visible = const Value.absent(),
                Value<int> addedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CompareEntriesCompanion(
                routeId: routeId,
                direction: direction,
                slot: slot,
                colorVariant: colorVariant,
                visible: visible,
                addedAtMs: addedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String routeId,
                required String direction,
                required int slot,
                Value<int> colorVariant = const Value.absent(),
                Value<bool> visible = const Value.absent(),
                required int addedAtMs,
                Value<int> rowid = const Value.absent(),
              }) => CompareEntriesCompanion.insert(
                routeId: routeId,
                direction: direction,
                slot: slot,
                colorVariant: colorVariant,
                visible: visible,
                addedAtMs: addedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CompareEntriesTable, CompareEntry>(table),
                  BaseReferences<_$AppDatabase, $CompareEntriesTable, CompareEntry>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CompareEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CompareEntriesTable,
      CompareEntry,
      $$CompareEntriesTableFilterComposer,
      $$CompareEntriesTableOrderingComposer,
      $$CompareEntriesTableAnnotationComposer,
      $$CompareEntriesTableCreateCompanionBuilder,
      $$CompareEntriesTableUpdateCompanionBuilder,
      (CompareEntry, BaseReferences<_$AppDatabase, $CompareEntriesTable, CompareEntry>),
      CompareEntry,
      PrefetchHooks Function()
    >;
typedef $$AppPrefsTableCreateCompanionBuilder = AppPrefsCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$AppPrefsTableUpdateCompanionBuilder = AppPrefsCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$AppPrefsTableFilterComposer extends Composer<_$AppDatabase, $AppPrefsTable> {
  $$AppPrefsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => ColumnFilters(column));
}

class $$AppPrefsTableOrderingComposer extends Composer<_$AppDatabase, $AppPrefsTable> {
  $$AppPrefsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => ColumnOrderings(column));
}

class $$AppPrefsTableAnnotationComposer extends Composer<_$AppDatabase, $AppPrefsTable> {
  $$AppPrefsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$AppPrefsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppPrefsTable,
          AppPref,
          $$AppPrefsTableFilterComposer,
          $$AppPrefsTableOrderingComposer,
          $$AppPrefsTableAnnotationComposer,
          $$AppPrefsTableCreateCompanionBuilder,
          $$AppPrefsTableUpdateCompanionBuilder,
          (AppPref, BaseReferences<_$AppDatabase, $AppPrefsTable, AppPref>),
          AppPref,
          PrefetchHooks Function()
        > {
  $$AppPrefsTableTableManager(_$AppDatabase db, $AppPrefsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () => $$AppPrefsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () => $$AppPrefsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppPrefsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => AppPrefsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => AppPrefsCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AppPrefsTable, AppPref>(table),
                  BaseReferences<_$AppDatabase, $AppPrefsTable, AppPref>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AppPrefsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppPrefsTable,
      AppPref,
      $$AppPrefsTableFilterComposer,
      $$AppPrefsTableOrderingComposer,
      $$AppPrefsTableAnnotationComposer,
      $$AppPrefsTableCreateCompanionBuilder,
      $$AppPrefsTableUpdateCompanionBuilder,
      (AppPref, BaseReferences<_$AppDatabase, $AppPrefsTable, AppPref>),
      AppPref,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$RoutesTableTableManager get routes => $$RoutesTableTableManager(_db, _db.routes);
  $$RouteDirectionsTableTableManager get routeDirections =>
      $$RouteDirectionsTableTableManager(_db, _db.routeDirections);
  $$StopsTableTableManager get stops => $$StopsTableTableManager(_db, _db.stops);
  $$RouteStopsTableTableManager get routeStops =>
      $$RouteStopsTableTableManager(_db, _db.routeStops);
  $$RoutePolylinesTableTableManager get routePolylines =>
      $$RoutePolylinesTableTableManager(_db, _db.routePolylines);
  $$MetroLinksTableTableManager get metroLinks =>
      $$MetroLinksTableTableManager(_db, _db.metroLinks);
  $$RouteFaresTableTableManager get routeFares =>
      $$RouteFaresTableTableManager(_db, _db.routeFares);
  $$FavoritesTableTableManager get favorites => $$FavoritesTableTableManager(_db, _db.favorites);
  $$VehicleCacheTableTableManager get vehicleCache =>
      $$VehicleCacheTableTableManager(_db, _db.vehicleCache);
  $$EtaHistoryTableTableManager get etaHistory =>
      $$EtaHistoryTableTableManager(_db, _db.etaHistory);
  $$PackMetaTableTableManager get packMeta => $$PackMetaTableTableManager(_db, _db.packMeta);
  $$PunctualityBucketsTableTableManager get punctualityBuckets =>
      $$PunctualityBucketsTableTableManager(_db, _db.punctualityBuckets);
  $$AttendanceDaysTableTableManager get attendanceDays =>
      $$AttendanceDaysTableTableManager(_db, _db.attendanceDays);
  $$AttendanceSummariesTableTableManager get attendanceSummaries =>
      $$AttendanceSummariesTableTableManager(_db, _db.attendanceSummaries);
  $$CompareEntriesTableTableManager get compareEntries =>
      $$CompareEntriesTableTableManager(_db, _db.compareEntries);
  $$AppPrefsTableTableManager get appPrefs => $$AppPrefsTableTableManager(_db, _db.appPrefs);
}
