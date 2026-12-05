import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../data/races_data.dart';
import '../models/race.dart';

class RaceRepository {
  /// GitHub 저장소에 push한 뒤 아래 URL을 본인의 raw GitHub URL로 변경하세요.
  /// 예: https://raw.githubusercontent.com/<USERNAME>/<REPO>/main/data/races.json
  static const String remoteRacesUrl = 'https://raw.githubusercontent.com/serkee5559/running_app/main/data/races.json';
  static const String _cacheKey = 'cached_races_json_v1';

  Future<List<Race>> loadCachedOrInitial() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey);
    if (cached != null && cached.isNotEmpty) {
      try {
        final decoded = jsonDecode(cached) as Map<String, dynamic>;
        final list = (decoded['races'] as List<dynamic>? ?? [])
            .map((e) => Race.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) return list;
      } catch (_) {}
    }
    return kInitialRaces;
  }

  Future<(List<Race>, bool)> syncRemoteRaces() async {
    if (remoteRacesUrl.isEmpty) {
      final fallback = await loadCachedOrInitial();
      return (fallback, false);
    }

    try {
      final response = await http
          .get(Uri.parse(remoteRacesUrl))
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) {
        final decoded =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        final list = (decoded['races'] as List<dynamic>? ?? [])
            .map((e) => Race.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_cacheKey, utf8.decode(response.bodyBytes));
          return (list, true);
        }
      }
    } catch (_) {}

    final fallback = await loadCachedOrInitial();
    return (fallback, false);
  }
}
