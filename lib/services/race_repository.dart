import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../data/races_data.dart';
import '../models/race.dart';
import 'firebase_rating_service.dart';

class RaceRepository {
  static const String _cacheKey = 'cached_firestore_races_v2';

  String get _firestoreRacesUrl =>
      'https://firestore.googleapis.com/v1/projects/\${FirebaseRatingService.firebaseProjectId}/databases/(default)/documents/races?pageSize=1000';

  Future<List<Race>> loadCachedOrInitial() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey);
    if (cached != null && cached.isNotEmpty) {
      try {
        final decoded = jsonDecode(cached) as List<dynamic>;
        final list = decoded
            .map((e) => Race.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) return list;
      } catch (_) {}
    }
    return kInitialRaces;
  }

  Future<(List<Race>, bool)> syncRemoteRaces() async {
    if (FirebaseRatingService.firebaseProjectId.trim().isEmpty) {
      final fallback = await loadCachedOrInitial();
      return (fallback, false);
    }

    try {
      final separator = _firestoreRacesUrl.contains('?') ? '&' : '?';
      final bustedUrl =
          '\$_firestoreRacesUrl\${separator}t=\${DateTime.now().millisecondsSinceEpoch}';
      final response = await http
          .get(Uri.parse(bustedUrl))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final decoded =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        final docs = decoded['documents'] as List<dynamic>? ?? [];
        final List<Race> list = [];

        for (final doc in docs) {
          final map = doc as Map<String, dynamic>;
          final name = map['name'] as String? ?? '';
          final docId = name.split('/').last;
          final fields = map['fields'] as Map<String, dynamic>?;
          if (fields == null) continue;

          String strVal(String key) =>
              (fields[key] as Map<String, dynamic>?)?['stringValue']
                  as String? ??
              '';
          int intVal(String key, int fallback) {
            final raw = (fields[key] as Map<String, dynamic>?)?['integerValue'];
            if (raw == null) return fallback;
            return int.tryParse(raw.toString()) ?? fallback;
          }

          final title = strVal('title');
          if (title.isEmpty) continue;

          list.add(
            Race(
              id: strVal('id').isNotEmpty ? strVal('id') : docId,
              title: title,
              month: intVal('month', 1),
              dateText: strVal('dateText'),
              distances: strVal('distances'),
              region: strVal('region').isNotEmpty ? strVal('region') : '기타',
              description: strVal('description'),
              url: strVal('url'),
            ),
          );
        }

        if (list.isNotEmpty) {
          list.sort((a, b) {
            final m = a.month.compareTo(b.month);
            if (m != 0) return m;
            return a.dateText.compareTo(b.dateText);
          });
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            _cacheKey,
            jsonEncode(list.map((e) => e.toJson()).toList()),
          );
          return (list, true);
        }
      }
    } catch (_) {}

    final fallback = await loadCachedOrInitial();
    return (fallback, false);
  }
}
