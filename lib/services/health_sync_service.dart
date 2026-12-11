import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:health/health.dart';
import '../screens/my_run_screen.dart';

class RunSplit {
  final int index;
  final double distanceKm;
  final int durationSeconds;
  final int paceSecPerKm;
  final int? arrivalSeconds;

  const RunSplit({
    required this.index,
    required this.distanceKm,
    required this.durationSeconds,
    required this.paceSecPerKm,
    this.arrivalSeconds,
  });

  String get paceFormatted {
    if (paceSecPerKm <= 0) return "--'--\"";
    final m = paceSecPerKm ~/ 60;
    final s = paceSecPerKm % 60;
    return "${m.toString().padLeft(2, '0')}'${s.toString().padLeft(2, '0')}\"";
  }

  String get label {
    if ((distanceKm - 1.0).abs() < 0.05) {
      return '$index km';
    }
    return '+${distanceKm.toStringAsFixed(2)}k';
  }
}

class HealthSyncResult {
  final bool supported;
  final bool authorized;
  final List<RunRecord> records;
  final String message;

  const HealthSyncResult({
    required this.supported,
    required this.authorized,
    required this.records,
    required this.message,
  });
}

class HealthSyncService {
  static const MethodChannel _iosHealthChannel =
      MethodChannel('com.serkee.runningApp/healthkit');

  bool get isSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  /// Saves a completed GPS run as a workout in Apple Health or Health Connect.
  /// Returns an error message when the platform denies or rejects the save.
  Future<String?> saveRunningWorkout({
    required DateTime start,
    required DateTime end,
    required double distanceKm,
    required String title,
  }) async {
    if (!isSupportedPlatform) {
      return '건강 앱 저장은 iOS 또는 Android 기기에서 사용할 수 있습니다.';
    }

    try {
      final health = Health();
      await health.configure(useHealthConnectIfAvailable: true);

      final types = defaultTargetPlatform == TargetPlatform.android
          ? [HealthDataType.WORKOUT, HealthDataType.DISTANCE_WALKING_RUNNING]
          : [HealthDataType.WORKOUT];
      final permissions = List<HealthDataAccess>.filled(
        types.length,
        HealthDataAccess.WRITE,
      );
      final authorized = await health
          .requestAuthorization(types, permissions: permissions)
          .timeout(const Duration(seconds: 30));
      if (!authorized) return '건강 앱 저장 권한이 허용되지 않았습니다.';

      final saved = await health
          .writeWorkoutData(
            activityType: HealthWorkoutActivityType.RUNNING,
            start: start,
            end: end,
            totalDistance: (distanceKm * 1000).round(),
            totalDistanceUnit: HealthDataUnit.METER,
            title: title,
          )
          .timeout(const Duration(seconds: 30));
      return saved ? null : '건강 앱이 러닝 기록 저장을 완료하지 못했습니다.';
    } catch (error) {
      return '건강 앱 저장에 실패했습니다: $error';
    }
  }

  Future<HealthSyncResult> fetchRecentRunningWorkouts({int days = 90}) async {
    if (!isSupportedPlatform) {
      return const HealthSyncResult(
        supported: false,
        authorized: false,
        records: [],
        message: '건강 데이터 동기화는 iOS 또는 Android 기기에서 동작합니다.',
      );
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return _fetchFromIOSNativeHealthKit(days: days);
    }

    try {
      final health = Health();
      await health.configure(useHealthConnectIfAvailable: true);

      final types = [
        HealthDataType.WORKOUT,
        HealthDataType.DISTANCE_WALKING_RUNNING,
      ];
      final permissions = [
        HealthDataAccess.READ,
        HealthDataAccess.READ,
      ];

      final authorized = await health
          .requestAuthorization(types, permissions: permissions)
          .timeout(
            const Duration(seconds: 30),
            onTimeout: () => throw Exception('건강 권한 요청 시간이 초과되었습니다.'),
          );

      if (!authorized) {
        return const HealthSyncResult(
          supported: true,
          authorized: false,
          records: [],
          message: '건강 데이터 접근 권한이 허용되지 않았습니다.',
        );
      }

      final now = DateTime.now();
      final startTime = now.subtract(Duration(days: days));

      // 1단계: WORKOUT만 먼저 조회 (90일치 DISTANCE_WALKING_RUNNING 일괄 조회로 인한 멈춤 방지)
      final rawWorkouts = await health
          .getHealthDataFromTypes(
            types: const [HealthDataType.WORKOUT],
            startTime: startTime,
            endTime: now,
          )
          .timeout(
            const Duration(seconds: 20),
            onTimeout: () => throw Exception('운동 기록 조회 시간이 초과되었습니다.'),
          );

      final seenWorkoutKeys = <String>{};
      final workoutPoints = <HealthDataPoint>[];
      for (final p in rawWorkouts) {
        if (p.type != HealthDataType.WORKOUT) continue;
        final key =
            '${p.dateFrom.millisecondsSinceEpoch}_${p.dateTo.millisecondsSinceEpoch}_${p.sourceId}';
        if (seenWorkoutKeys.add(key)) {
          workoutPoints.add(p);
        }
      }

      final List<RunRecord> runs = [];

      for (final p in workoutPoints) {
        final value = p.value;
        if (value is! WorkoutHealthValue) continue;

        final typeName = value.workoutActivityType.name.toUpperCase();
        if (!typeName.contains('RUN') && typeName != 'TRACK_AND_FIELD') {
          continue;
        }

        final durationSec = p.dateTo.difference(p.dateFrom).inSeconds;
        if (durationSec < 60) continue;

        double distMeters = (value.totalDistance ?? 0).toDouble();

        // 2단계: 운동 자체에 총 거리가 없는 경우에만 해당 운동 시간 구간의 거리를 조회
        if (distMeters <= 0) {
          try {
            final windowStart =
                p.dateFrom.subtract(const Duration(seconds: 5));
            final windowEnd = p.dateTo.add(const Duration(seconds: 5));
            final distPoints = await health
                .getHealthDataFromTypes(
                  types: const [HealthDataType.DISTANCE_WALKING_RUNNING],
                  startTime: windowStart,
                  endTime: windowEnd,
                )
                .timeout(const Duration(seconds: 10));
            final seenDistKeys = <String>{};
            double summed = 0;
            for (final dp in distPoints) {
              final dKey =
                  '${dp.dateFrom.millisecondsSinceEpoch}_${dp.dateTo.millisecondsSinceEpoch}_${dp.sourceId}';
              if (!seenDistKeys.add(dKey)) continue;
              final dv = dp.value;
              if (dv is NumericHealthValue) {
                summed += dv.numericValue.toDouble();
              }
            }
            distMeters = summed;
          } catch (_) {
            // 개별 구간 거리 조회 실패 시에도 운동 시간 기록은 유지
          }
        }

        final distKm = distMeters > 0 ? distMeters / 1000.0 : 0.0;

        final sourceLabel = resolveSourceLabel(
          sourceName: p.sourceName,
          isIOS: defaultTargetPlatform == TargetPlatform.iOS,
        );

        final id =
            'health_${p.dateFrom.millisecondsSinceEpoch}_${(distKm * 100).round()}';
        runs.add(
          RunRecord(
            id: id,
            dateLabel: '${p.dateFrom.month}월 ${p.dateFrom.day}일',
            title: typeName.contains('TREADMILL') ? '트레드밀 러닝' : '야외 러닝',
            distanceKm: double.parse(distKm.toStringAsFixed(2)),
            durationSeconds: durationSec,
            source: sourceLabel,
          ),
        );
      }

      final deduplicatedRuns = deduplicateRunsByPriority(runs);
      final emptyMsg = defaultTargetPlatform == TargetPlatform.iOS
          ? '최근 $days일 내 불러올 러닝 기록이 없습니다. (조회된 전체 운동: ${workoutPoints.length}건)\n아이폰 [설정 > 건강 > 데이터 접근 및 기기 > 달리GO]에서 운동·거리 읽기가 켜져 있는지 확인해 주세요.'
          : '최근 $days일 내 러닝 기록이 없습니다.';
      return HealthSyncResult(
        supported: true,
        authorized: true,
        records: deduplicatedRuns,
        message: deduplicatedRuns.isEmpty
            ? emptyMsg
            : '${deduplicatedRuns.length}개의 러닝 기록을 불러왔습니다.',
      );
    } catch (e) {
      return HealthSyncResult(
        supported: true,
        authorized: false,
        records: const [],
        message: '건강 데이터 조회 중 오류가 발생했습니다: $e',
      );
    }
  }

  Future<HealthSyncResult> _fetchFromIOSNativeHealthKit({
    required int days,
  }) async {
    try {
      final raw = await _iosHealthChannel
          .invokeMethod<Map<dynamic, dynamic>>(
            'fetchRunningWorkouts',
            {'days': days},
          )
          .timeout(
            const Duration(seconds: 25),
            onTimeout: () => throw Exception('Apple 건강 응답 시간이 초과되었습니다.'),
          );

      final totalWorkouts = (raw?['totalWorkouts'] as num?)?.toInt() ?? 0;
      final rawRuns = (raw?['runs'] as List<dynamic>?) ?? const [];

      final List<RunRecord> runs = [];
      for (final item in rawRuns) {
        if (item is! Map) continue;
        final startMs = (item['startMs'] as num?)?.toInt() ?? 0;
        final durationSec = (item['durationSec'] as num?)?.toInt() ?? 0;
        final distMeters = (item['distanceMeters'] as num?)?.toDouble() ?? 0.0;
        final isIndoor = (item['isIndoor'] as bool?) ?? false;
        final sourceName = (item['sourceName'] as String?) ?? '';
        final bundleId = (item['bundleId'] as String?) ?? '';

        if (startMs <= 0 || durationSec < 60) continue;

        final startDate = DateTime.fromMillisecondsSinceEpoch(startMs);
        final distKm = distMeters > 0 ? distMeters / 1000.0 : 0.0;
        final sourceLabel = resolveSourceLabel(
          sourceName: sourceName,
          bundleId: bundleId,
          isIOS: true,
        );
        final id =
            'health_${startDate.millisecondsSinceEpoch}_${(distKm * 100).round()}';

        runs.add(
          RunRecord(
            id: id,
            dateLabel: '${startDate.month}월 ${startDate.day}일',
            title: isIndoor ? '트레드밀 러닝' : '야외 러닝',
            distanceKm: double.parse(distKm.toStringAsFixed(2)),
            durationSeconds: durationSec,
            source: sourceLabel,
          ),
        );
      }

      final deduplicatedRuns = deduplicateRunsByPriority(runs);
      return HealthSyncResult(
        supported: true,
        authorized: true,
        records: deduplicatedRuns,
        message: deduplicatedRuns.isEmpty
            ? '최근 $days일 내 불러올 러닝 기록이 없습니다. (조회된 전체 운동: $totalWorkouts건)\n아이폰 [설정 > 건강 > 데이터 접근 및 기기 > 달리GO]에서 운동·거리 읽기가 켜져 있는지 확인해 주세요.'
            : '${deduplicatedRuns.length}개의 러닝 기록을 불러왔습니다.',
      );
    } on PlatformException catch (e) {
      return HealthSyncResult(
        supported: true,
        authorized: false,
        records: const [],
        message: 'Apple 건강 연동 오류 (${e.code}): ${e.message ?? e.toString()}',
      );
    } catch (e) {
      return HealthSyncResult(
        supported: true,
        authorized: false,
        records: const [],
        message: 'Apple 건강 조회 중 오류가 발생했습니다: $e',
      );
    }
  }

  Future<List<RunSplit>?> fetchWorkoutSplits(RunRecord record) async {
    if (kIsWeb) return null;
    if (!record.id.startsWith('health_')) return null;

    final startMs = _extractHealthStartMs(record.id);
    if (startMs == null || startMs <= 0 || record.durationSeconds < 60) {
      return null;
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      try {
        final raw = await _iosHealthChannel
            .invokeListMethod<dynamic>('fetchWorkoutSplits', {
              'startMs': startMs,
              'durationSec': record.durationSeconds,
            })
            .timeout(const Duration(seconds: 10));

        if (raw == null || raw.isEmpty) return null;

        final List<RunSplit> splits = [];
        double prevArrival = 0.0;
        for (final item in raw) {
          if (item is! Map) continue;
          final km = (item['km'] as num?)?.toInt() ?? 0;
          final distMeters = (item['distanceMeters'] as num?)?.toDouble() ?? 0.0;
          final arrivalSec = (item['arrivalSec'] as num?)?.toDouble();
          final rawDurSec = (item['durationSec'] as num?)?.toDouble() ?? 0.0;
          final durSec = (arrivalSec != null && arrivalSec > prevArrival)
              ? (arrivalSec - prevArrival)
              : rawDurSec;
          if (arrivalSec != null && arrivalSec > prevArrival) {
            prevArrival = arrivalSec;
          } else {
            prevArrival += durSec;
          }
          if (km <= 0 || distMeters <= 0 || durSec <= 0) continue;

          final distKm = distMeters / 1000.0;
          final paceSecPerKm = (durSec / distKm).round();
          splits.add(
            RunSplit(
              index: km,
              distanceKm: distKm,
              durationSeconds: durSec.round(),
              paceSecPerKm: paceSecPerKm,
              arrivalSeconds: prevArrival.round(),
            ),
          );
        }

        if (splits.length < 2) return null;
        return splits;
      } catch (_) {
        return null;
      }
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      return _fetchAndroidHealthConnectSplits(record, startMs);
    }

    return null;
  }

  Future<List<RunSplit>?> _fetchAndroidHealthConnectSplits(
    RunRecord record,
    int startMs,
  ) async {
    try {
      final health = Health();
      await health.configure(useHealthConnectIfAvailable: true);
      final startTime =
          DateTime.fromMillisecondsSinceEpoch(startMs).subtract(const Duration(seconds: 5));
      final endTime = DateTime.fromMillisecondsSinceEpoch(startMs)
          .add(Duration(seconds: record.durationSeconds + 5));

      final distPoints = await health
          .getHealthDataFromTypes(
            types: const [HealthDataType.DISTANCE_WALKING_RUNNING],
            startTime: startTime,
            endTime: endTime,
          )
          .timeout(const Duration(seconds: 10));

      if (distPoints.length <= 1) return null;

      final Map<String, List<HealthDataPoint>> grouped = {};
      for (final dp in distPoints) {
        grouped.putIfAbsent(dp.sourceName, () => []).add(dp);
      }

      List<HealthDataPoint> chosen = [];
      final targetSource = record.source.toLowerCase();
      for (final entry in grouped.entries) {
        final keyLower = entry.key.toLowerCase();
        if (entry.value.length >= 2 &&
            ((targetSource == 'garmin' && keyLower.contains('garmin')) ||
                (targetSource == 'strava' && keyLower.contains('strava')))) {
          chosen = entry.value;
          break;
        }
      }
      if (chosen.isEmpty) {
        final sortedEntries = grouped.entries.toList()
          ..sort((a, b) => b.value.length.compareTo(a.value.length));
        if (sortedEntries.isNotEmpty && sortedEntries.first.value.length >= 2) {
          chosen = sortedEntries.first.value;
        }
      }
      if (chosen.length <= 1) return null;

      chosen.sort((a, b) => a.dateFrom.compareTo(b.dateFrom));
      final seenKeys = <String>{};
      final ordered = <HealthDataPoint>[];
      for (final dp in chosen) {
        final key =
            '${dp.dateFrom.millisecondsSinceEpoch}_${dp.dateTo.millisecondsSinceEpoch}';
        if (seenKeys.add(key)) ordered.add(dp);
      }
      if (ordered.length <= 1) return null;

      final List<RunSplit> splits = [];
      double bucketDist = 0.0;
      double bucketDur = 0.0;
      double cumulativeArrivalSec = 0.0;
      int splitIndex = 1;

      for (final dp in ordered) {
        final dv = dp.value;
        if (dv is! NumericHealthValue) continue;
        double remDist = dv.numericValue.toDouble();
        double remDur = dp.dateTo.difference(dp.dateFrom).inMilliseconds / 1000.0;
        if (remDist <= 0 || remDur <= 0) continue;

        while (bucketDist + remDist >= 1000.0) {
          final needed = 1000.0 - bucketDist;
          final ratio = (needed / remDist).clamp(0.0, 1.0);
          final usedDur = remDur * ratio;
          final splitDur = bucketDur + usedDur;
          cumulativeArrivalSec += splitDur;
          splits.add(
            RunSplit(
              index: splitIndex,
              distanceKm: 1.0,
              durationSeconds: splitDur.round(),
              paceSecPerKm: splitDur.round(),
              arrivalSeconds: cumulativeArrivalSec.round(),
            ),
          );
          splitIndex++;
          bucketDist = 0.0;
          bucketDur = 0.0;
          remDist -= needed;
          remDur -= usedDur;
        }
        bucketDist += remDist;
        bucketDur += remDur;
      }

      if (bucketDist >= 50.0 && bucketDur > 0) {
        cumulativeArrivalSec += bucketDur;
        final distKm = bucketDist / 1000.0;
        splits.add(
          RunSplit(
            index: splitIndex,
            distanceKm: distKm,
            durationSeconds: bucketDur.round(),
            paceSecPerKm: (bucketDur / distKm).round(),
            arrivalSeconds: cumulativeArrivalSec.round(),
          ),
        );
      }

      return splits.length >= 2 ? splits : null;
    } catch (_) {
      return null;
    }
  }

  static String resolveSourceLabel({
    required String sourceName,
    String bundleId = '',
    bool isIOS = true,
  }) {
    final bundleLower = bundleId.toLowerCase();
    final sourceLower = sourceName.trim().toLowerCase();

    if (bundleLower.contains('garmin') ||
        sourceLower.contains('garmin') ||
        sourceLower == 'connect') {
      return 'Garmin';
    }
    if (bundleLower.contains('strava') || sourceLower.contains('strava')) {
      return 'Strava';
    }
    if (bundleLower.contains('nike') || sourceLower.contains('nike')) {
      return 'Nike Run Club';
    }
    return isIOS ? 'Apple Health' : 'Health Connect';
  }

  static int _sourcePriority(String source) {
    switch (source) {
      case 'Garmin':
        return 1;
      case 'Apple Health':
      case 'Health Connect':
        return 2;
      case 'Nike Run Club':
        return 3;
      case 'Strava':
        return 4;
      default:
        return 5;
    }
  }

  static int? _extractHealthStartMs(String id) {
    if (!id.startsWith('health_')) return null;
    final parts = id.split('_');
    if (parts.length < 2) return null;
    return int.tryParse(parts[1]);
  }

  static bool _isSameWorkout(RunRecord a, RunRecord b) {
    final aStart = _extractHealthStartMs(a.id);
    final bStart = _extractHealthStartMs(b.id);
    if (aStart == null || bStart == null) return false;

    final aEnd = aStart + a.durationSeconds * 1000;
    final bEnd = bStart + b.durationSeconds * 1000;

    final startDiffMs = (aStart - bStart).abs();
    final overlaps = aStart <= bEnd && bStart <= aEnd;
    if (startDiffMs > 10 * 60 * 1000 && !overlaps) return false;

    final maxDist = math.max(a.distanceKm, b.distanceKm);
    final distDiff = (a.distanceKm - b.distanceKm).abs();
    final allowedDistDiff = math.max(0.5, maxDist * 0.15);
    return distDiff <= allowedDistDiff;
  }

  /// 동일 러닝 활동 중복 제거: Garmin > Apple Health/Health Connect > Nike > Strava 순으로 우선 유지
  static List<RunRecord> deduplicateRunsByPriority(List<RunRecord> runs) {
    final manualRuns = <RunRecord>[];
    final healthRuns = <RunRecord>[];
    final seenIds = <String>{};

    for (final r in runs) {
      if (!seenIds.add(r.id)) continue;
      if (r.id.startsWith('health_')) {
        healthRuns.add(r);
      } else {
        manualRuns.add(r);
      }
    }

    healthRuns.sort((a, b) {
      final pCmp = _sourcePriority(a.source).compareTo(_sourcePriority(b.source));
      if (pCmp != 0) return pCmp;
      final aStart = _extractHealthStartMs(a.id) ?? 0;
      final bStart = _extractHealthStartMs(b.id) ?? 0;
      return bStart.compareTo(aStart);
    });

    final keptHealthRuns = <RunRecord>[];
    for (final candidate in healthRuns) {
      final duplicateOfKept = keptHealthRuns.any(
        (kept) => _isSameWorkout(kept, candidate),
      );
      if (!duplicateOfKept) {
        keptHealthRuns.add(candidate);
      }
    }

    final result = [...manualRuns, ...keptHealthRuns]
      ..sort((a, b) => b.id.compareTo(a.id));
    return result;
  }
}
