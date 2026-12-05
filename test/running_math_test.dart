import 'package:flutter_test/flutter_test.dart';
import 'package:running_app/utils/running_math.dart';

void main() {
  group('RunningMath', () {
    test('Pace calculator: 10km in 39:59 matches screenshot', () {
      final res = RunningMath.calculatePace(
        distanceKm: 10.0,
        totalSeconds: 39 * 60 + 59,
      );
      expect(res.speedKmh, closeTo(15.0, 0.1));
      expect(res.lap400Sec, 96);
      expect(RunningMath.formatPrime(res.secPerKm), "04'00\"");
      expect(RunningMath.formatPrime(res.sec5km), "20'00\"");
    });

    test('Track calculator: 1rap 96s -> 15.0 km/h and 04:00/km', () {
      final res = RunningMath.calculateTrackFrom1Lap(96);
      expect(res.speedKmh, closeTo(15.0, 0.05));
      expect(RunningMath.formatMmSs(res.secPerKm!), '04:00');
    });

    test('Track calculator: 10km in 1:00:00 -> 25 laps, 10.0 km/h, 144.0s, 06:00',
        () {
      final res = RunningMath.calculateTrackFromDistanceTime(
        distanceKm: 10.0,
        totalSeconds: 3600,
      );
      expect(res.laps, 25);
      expect(res.speedKmh, closeTo(10.0, 0.05));
      expect(res.lap400Seconds, closeTo(144.0, 0.1));
      expect(RunningMath.formatMmSs(res.secPerKm!), '06:00');
    });

    test('Track calculator: 4:00 pace x 1 lap -> 400m, 1:36, 15.0 km/h, 96.0s',
        () {
      final res = RunningMath.calculateTrackFromPaceLaps(
        paceSecPerKm: 240,
        laps: 1,
      );
      expect(res.totalMeters, 400);
      expect(RunningMath.formatColon(res.totalSeconds!), '1:36');
      expect(res.speedKmh, closeTo(15.0, 0.05));
      expect(res.lap400Seconds, closeTo(96.0, 0.1));
    });

    test('VO2Max: 10km in 36:48 -> ~57.2 ml/kg/min', () {
      final res = RunningMath.calculateVo2Max(
        distanceMeters: 10000,
        totalSeconds: 36 * 60 + 48,
      );
      expect(res.vo2max, closeTo(57.2, 0.15));
      expect(res.sec10km, closeTo(36 * 60 + 48, 2));
    });

    test('Treadmill: 15.0 km/h -> 400m 96.0s, 1km 04:00, full 2h48:46', () {
      final res = RunningMath.calculateTreadmill(15.0);
      expect(res.sec400m, closeTo(96.0, 0.1));
      expect(RunningMath.formatPrime(res.sec1km), "04'00\"");
      expect(RunningMath.formatPrime(res.sec5km), "20'00\"");
      expect(RunningMath.formatPrime(res.sec10km), "40'00\"");
      expect(RunningMath.formatPrime(res.secHalf), "1h24'23\"");
      expect(RunningMath.formatPrime(res.secFull), "2h48'47\"");
    });
  });
}
