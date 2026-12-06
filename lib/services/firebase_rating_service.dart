import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class RaceRatingStat {
  final double avgRating;
  final int reviewCount;

  const RaceRatingStat({
    required this.avgRating,
    required this.reviewCount,
  });
}

class FirebaseRatingService {
  static const String firebaseProjectId = 'runningapp-e62c2';
  static const String _deviceIdKey = 'firebase_device_id_v1';

  bool get isConfigured => firebaseProjectId.trim().isNotEmpty;

  String get _baseUrl =>
      'https://firestore.googleapis.com/v1/projects/${firebaseProjectId.trim()}/databases/(default)/documents';

  Future<String> _getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    final existing = prefs.getString(_deviceIdKey);
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final rand = Random.secure();
    final id = List.generate(
      24,
      (_) => rand.nextInt(16).toRadixString(16),
    ).join();
    await prefs.setString(_deviceIdKey, id);
    return id;
  }

  Future<Map<String, RaceRatingStat>> fetchAllRatingStats() async {
    if (!isConfigured) return {};

    final uri = Uri.parse('$_baseUrl/race_ratings?pageSize=1000');
    try {
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return {};

      final decoded =
          jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final docs = decoded['documents'] as List<dynamic>? ?? [];

      final Map<String, List<double>> grouped = {};
      for (final doc in docs) {
        final fields = (doc as Map<String, dynamic>)['fields']
            as Map<String, dynamic>?;
        if (fields == null) continue;

        final raceId =
            (fields['raceId'] as Map<String, dynamic>?)?['stringValue']
                as String?;
        final ratingField = fields['rating'] as Map<String, dynamic>?;
        final num? ratingVal = (ratingField?['doubleValue'] as num?) ??
            (ratingField?['integerValue'] != null
                ? num.tryParse(ratingField!['integerValue'].toString())
                : null);

        if (raceId != null && ratingVal != null) {
          grouped.putIfAbsent(raceId, () => []).add(ratingVal.toDouble());
        }
      }

      final Map<String, RaceRatingStat> result = {};
      grouped.forEach((raceId, scores) {
        if (scores.isNotEmpty) {
          final sum = scores.reduce((a, b) => a + b);
          final avg = double.parse((sum / scores.length).toStringAsFixed(1));
          result[raceId] = RaceRatingStat(
            avgRating: avg,
            reviewCount: scores.length,
          );
        }
      });
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<bool> submitRating(String raceId, double rating) async {
    if (!isConfigured) return false;

    final deviceId = await _getOrCreateDeviceId();
    final docId = '${raceId}_$deviceId';
    final uri = Uri.parse('$_baseUrl/race_ratings/$docId');

    try {
      final resp = await http
          .patch(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'fields': {
                'raceId': {'stringValue': raceId},
                'deviceId': {'stringValue': deviceId},
                'rating': {'doubleValue': rating},
                'updatedAt': {
                  'timestampValue': DateTime.now().toUtc().toIso8601String(),
                },
              },
            }),
          )
          .timeout(const Duration(seconds: 8));
      return resp.statusCode >= 200 && resp.statusCode < 300;
    } catch (_) {
      return false;
    }
  }
}
