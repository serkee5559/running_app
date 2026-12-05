import 'dart:math' as math;

class PaceCalculationResult {
  final double speedKmh;
  final int lap400Sec;
  final int secPerKm;
  final int sec5km;
  final int sec10km;
  final int secHalf;
  final int secFull;

  const PaceCalculationResult({
    required this.speedKmh,
    required this.lap400Sec,
    required this.secPerKm,
    required this.sec5km,
    required this.sec10km,
    required this.secHalf,
    required this.secFull,
  });
}

class TrackResult {
  final int? laps;
  final int? totalMeters;
  final int? totalSeconds;
  final double speedKmh;
  final double? lap400Seconds;
  final int? secPerKm;

  const TrackResult({
    this.laps,
    this.totalMeters,
    this.totalSeconds,
    required this.speedKmh,
    this.lap400Seconds,
    this.secPerKm,
  });
}

class Vo2MaxResult {
  final double vo2max;
  final int sec1500m;
  final int sec5km;
  final int sec10km;
  final int secHalf;
  final int secFull;

  const Vo2MaxResult({
    required this.vo2max,
    required this.sec1500m,
    required this.sec5km,
    required this.sec10km,
    required this.secHalf,
    required this.secFull,
  });
}

class TreadmillResult {
  final double speedKmh;
  final double sec400m;
  final int sec1km;
  final int sec3km;
  final int sec5km;
  final int sec10km;
  final int secHalf;
  final int secFull;

  const TreadmillResult({
    required this.speedKmh,
    required this.sec400m,
    required this.sec1km,
    required this.sec3km,
    required this.sec5km,
    required this.sec10km,
    required this.secHalf,
    required this.secFull,
  });
}

class RunningMath {
  static const double halfKm = 21.0975;
  static const double fullKm = 42.195;

  static PaceCalculationResult calculatePace({
    required double distanceKm,
    required int totalSeconds,
  }) {
    if (distanceKm <= 0 || totalSeconds <= 0) {
      return const PaceCalculationResult(
        speedKmh: 0,
        lap400Sec: 0,
        secPerKm: 0,
        sec5km: 0,
        sec10km: 0,
        secHalf: 0,
        secFull: 0,
      );
    }

    final double hours = totalSeconds / 3600.0;
    final double speedKmh = distanceKm / hours;
    final double secPerKmExact = totalSeconds / distanceKm;
    final int secPerKm = secPerKmExact.round();
    final int lap400Sec = (secPerKmExact * 0.4).round();

    return PaceCalculationResult(
      speedKmh: speedKmh,
      lap400Sec: lap400Sec,
      secPerKm: secPerKm,
      sec5km: (secPerKmExact * 5.0).round(),
      sec10km: (secPerKmExact * 10.0).round(),
      secHalf: (secPerKmExact * halfKm).round(),
      secFull: (secPerKmExact * fullKm).round(),
    );
  }

  /// Track Tab 1: 1rap (400m seconds) -> speed km/h & 1km pace
  static TrackResult calculateTrackFrom1Lap(int lap400Seconds) {
    if (lap400Seconds <= 0) {
      return const TrackResult(speedKmh: 0, secPerKm: 0);
    }
    final double speedKmh = (0.4 / (lap400Seconds / 3600.0));
    final int secPerKm = (lap400Seconds * 2.5).round();
    return TrackResult(
      speedKmh: speedKmh,
      secPerKm: secPerKm,
    );
  }

  /// Track Tab 2: 거리/시간 -> Laps, speed km/h, 400m sec, 1km pace
  static TrackResult calculateTrackFromDistanceTime({
    required double distanceKm,
    required int totalSeconds,
  }) {
    if (distanceKm <= 0 || totalSeconds <= 0) {
      return const TrackResult(
        laps: 0,
        speedKmh: 0,
        lap400Seconds: 0,
        secPerKm: 0,
      );
    }
    final int laps = ((distanceKm * 1000) / 400).round();
    final double speedKmh = distanceKm / (totalSeconds / 3600.0);
    final double secPerKmExact = totalSeconds / distanceKm;
    final double lap400Sec = secPerKmExact * 0.4;

    return TrackResult(
      laps: laps,
      speedKmh: speedKmh,
      lap400Seconds: lap400Sec,
      secPerKm: secPerKmExact.round(),
    );
  }

  /// Track Tab 3: 페이스 + Laps -> 총거리, 총시간, 시속, 400m 초
  static TrackResult calculateTrackFromPaceLaps({
    required int paceSecPerKm,
    required int laps,
  }) {
    if (paceSecPerKm <= 0 || laps <= 0) {
      return const TrackResult(
        totalMeters: 0,
        totalSeconds: 0,
        speedKmh: 0,
        lap400Seconds: 0,
      );
    }
    final int totalMeters = laps * 400;
    final double totalKm = totalMeters / 1000.0;
    final int totalSeconds = (paceSecPerKm * totalKm).round();
    final double speedKmh = 3600.0 / paceSecPerKm;
    final double lap400Sec = paceSecPerKm * 0.4;

    return TrackResult(
      totalMeters: totalMeters,
      totalSeconds: totalSeconds,
      speedKmh: speedKmh,
      lap400Seconds: lap400Sec,
    );
  }

  /// Jack Daniels & Gilbert VDOT formula
  static double computeVdot(double distanceMeters, int totalSeconds) {
    if (distanceMeters <= 0 || totalSeconds <= 0) return 0;
    final double t = totalSeconds / 60.0; // minutes
    final double v = distanceMeters / t; // meters per minute
    final double vo2 = -4.60 + 0.182258 * v + 0.000104 * v * v;
    final double pctMax = 0.8 +
        0.1894393 * math.exp(-0.012778 * t) +
        0.2989558 * math.exp(-0.1932605 * t);
    return vo2 / pctMax;
  }

  /// Predict race time (seconds) for target distance (meters) from VDOT
  static int predictSecondsForVdot(double targetVdot, double distanceMeters) {
    if (targetVdot <= 0 || distanceMeters <= 0) return 0;
    double low = 1.0; // 1 min
    double high = 600.0; // 10 hours
    for (int i = 0; i < 60; i++) {
      final double mid = (low + high) / 2.0;
      final double vdotAtMid = computeVdot(distanceMeters, (mid * 60).round());
      if (vdotAtMid > targetVdot) {
        low = mid;
      } else {
        high = mid;
      }
    }
    return (((low + high) / 2.0) * 60.0).round();
  }

  static Vo2MaxResult calculateVo2Max({
    required double distanceMeters,
    required int totalSeconds,
  }) {
    final double vdot = computeVdot(distanceMeters, totalSeconds);
    if (vdot <= 0) {
      return const Vo2MaxResult(
        vo2max: 0,
        sec1500m: 0,
        sec5km: 0,
        sec10km: 0,
        secHalf: 0,
        secFull: 0,
      );
    }
    return Vo2MaxResult(
      vo2max: vdot,
      sec1500m: predictSecondsForVdot(vdot, 1500),
      sec5km: predictSecondsForVdot(vdot, 5000),
      sec10km: predictSecondsForVdot(vdot, 10000),
      secHalf: predictSecondsForVdot(vdot, 21097.5),
      secFull: predictSecondsForVdot(vdot, 42195),
    );
  }

  static TreadmillResult calculateTreadmill(double speedKmh) {
    if (speedKmh <= 0) {
      return const TreadmillResult(
        speedKmh: 0,
        sec400m: 0,
        sec1km: 0,
        sec3km: 0,
        sec5km: 0,
        sec10km: 0,
        secHalf: 0,
        secFull: 0,
      );
    }
    final double secPerKm = 3600.0 / speedKmh;
    return TreadmillResult(
      speedKmh: speedKmh,
      sec400m: secPerKm * 0.4,
      sec1km: secPerKm.round(),
      sec3km: (secPerKm * 3.0).round(),
      sec5km: (secPerKm * 5.0).round(),
      sec10km: (secPerKm * 10.0).round(),
      secHalf: (secPerKm * halfKm).round(),
      secFull: (secPerKm * fullKm).round(),
    );
  }

  /// Format as 04'00"
  static String formatPrime(int totalSeconds) {
    final int h = totalSeconds ~/ 3600;
    final int m = (totalSeconds % 3600) ~/ 60;
    final int s = totalSeconds % 60;
    if (h > 0) {
      return "${h}h${m.toString().padLeft(2, '0')}'${s.toString().padLeft(2, '0')}\"";
    }
    return "${m.toString().padLeft(2, '0')}'${s.toString().padLeft(2, '0')}\"";
  }

  /// Format as 4:48 or 1:21:30
  static String formatColon(int totalSeconds) {
    final int h = totalSeconds ~/ 3600;
    final int m = (totalSeconds % 3600) ~/ 60;
    final int s = totalSeconds % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  /// Format as 04:00 (always mm:ss with leading zero)
  static String formatMmSs(int totalSeconds) {
    final int m = totalSeconds ~/ 60;
    final int s = totalSeconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}
