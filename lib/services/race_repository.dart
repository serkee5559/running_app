import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../data/races_data.dart';
import '../models/race.dart';
import 'firebase_rating_service.dart';

class RaceRepository {
  static const String _cacheKey = 'cached_firestore_races_v3';
  static const String _overseasCacheKey = 'cached_overseas_races_v1';
  static const String overseasScheduleUrl =
      'https://marathongo.co.kr/raceSchedule/overseas';

  String get _firestoreRacesUrl =>
      'https://firestore.googleapis.com/v1/projects/${FirebaseRatingService.firebaseProjectId}/databases/(default)/documents/races?pageSize=1000';

  List<Race> _mergeWithInitial(List<Race> remoteList) {
    final mergedById = <String, Race>{
      for (final r in kInitialRaces) r.id: r,
    };
    final existingTitleKeys = <String>{
      for (final r in kInitialRaces) '${r.month}_${r.title.replaceAll(' ', '')}',
    };

    for (final r in remoteList) {
      final titleKey = '${r.month}_${r.title.replaceAll(' ', '')}';
      if (mergedById.containsKey(r.id)) {
        final base = mergedById[r.id]!;
        mergedById[r.id] = Race(
          id: base.id,
          title: r.title.isNotEmpty ? r.title : base.title,
          month: r.month > 0 ? r.month : base.month,
          dateText: r.dateText.isNotEmpty ? r.dateText : base.dateText,
          distances: r.distances.isNotEmpty ? r.distances : base.distances,
          region: r.region.isNotEmpty ? r.region : base.region,
          description: r.description.isNotEmpty ? r.description : base.description,
          url: r.url.isNotEmpty ? r.url : base.url,
          isOverseas: base.isOverseas,
        );
      } else if (!existingTitleKeys.contains(titleKey)) {
        mergedById[r.id] = r;
        existingTitleKeys.add(titleKey);
      }
    }

    final merged = mergedById.values.toList()
      ..sort((a, b) {
        final m = a.month.compareTo(b.month);
        if (m != 0) return m;
        return a.dateText.compareTo(b.dateText);
      });
    return merged;
  }

  Future<List<Race>> loadCachedOrInitial() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey);
    if (cached != null && cached.isNotEmpty) {
      try {
        final decoded = jsonDecode(cached) as List<dynamic>;
        final list = decoded
            .map((e) => Race.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) return _mergeWithInitial(list);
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
      final bustedUrl =
          '$_firestoreRacesUrl&t=${DateTime.now().millisecondsSinceEpoch}';
      final response = await http
          .get(Uri.parse(bustedUrl))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final decoded =
            jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
        final docs = decoded['documents'] as List<dynamic>? ?? [];
        final List<Race> remoteList = [];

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

          remoteList.add(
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

        if (remoteList.isNotEmpty) {
          final merged = _mergeWithInitial(remoteList);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            _cacheKey,
            jsonEncode(merged.map((e) => e.toJson()).toList()),
          );
          return (merged, true);
        }
      }
    } catch (_) {}

    final fallback = await loadCachedOrInitial();
    return (fallback, false);
  }

  Future<List<Race>> loadCachedOrInitialOverseas() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_overseasCacheKey);
    if (cached != null && cached.isNotEmpty) {
      try {
        final decoded = jsonDecode(cached) as List<dynamic>;
        final list = decoded
            .map((e) => Race.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) return list;
      } catch (_) {}
    }
    return kInitialOverseasRaces;
  }

  Future<(List<Race>, bool)> syncOverseasRaces() async {
    try {
      final response = await http.get(
        Uri.parse(overseasScheduleUrl),
        headers: const {
          'User-Agent':
              'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148',
          'Accept': 'text/html,application/xhtml+xml',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final html = utf8.decode(response.bodyBytes);
        final parsed = _parseMarathongoOverseasHtml(html);
        if (parsed.isNotEmpty) {
          final mergedMap = <String, Race>{
            for (final r in kInitialOverseasRaces) r.id: r,
            for (final r in parsed) r.id: r,
          };
          final merged = mergedMap.values.toList()
            ..sort((a, b) {
              final m = a.month.compareTo(b.month);
              if (m != 0) return m;
              return a.dateText.compareTo(b.dateText);
            });
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            _overseasCacheKey,
            jsonEncode(merged.map((e) => e.toJson()).toList()),
          );
          return (merged, true);
        }
      }
    } catch (_) {}

    final fallback = await loadCachedOrInitialOverseas();
    return (fallback, false);
  }

  List<Race> _parseMarathongoOverseasHtml(String html) {
    final cardRegex = RegExp(
      r'<a[^>]*href="(/raceDetail/overseas/([^"]+))"[^>]*>(.*?)</a>',
      dotAll: true,
    );

    final List<Race> results = [];
    final seenIds = <String>{};
    const knownDistances = {
      '풀',
      '하프',
      '울트라',
      '로드',
      '트레일',
      '10K',
      '10km',
      '5K',
      '5km',
      '30K',
    };

    for (final match in cardRegex.allMatches(html)) {
      final href = match.group(1) ?? '';
      final slug = match.group(2) ?? '';
      final body = match.group(3) ?? '';
      if (slug.isEmpty) continue;

      final id = 'overseas_$slug';
      if (!seenIds.add(id)) continue;

      final cleaned = body
          .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), ' ')
          .replaceAll(RegExp(r'<[^>]+>'), '\n')
          .replaceAll('&amp;', '&')
          .replaceAll('&quot;', '"')
          .replaceAll('&#39;', "'")
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>');

      final tokens = cleaned
          .split('\n')
          .map((t) => t.trim())
          .where((t) => t.isNotEmpty && t != '찜 추가')
          .toList();
      if (tokens.isEmpty) continue;

      int month = 1;
      String datePart = '';
      String weekdayPart = '';
      final List<String> distTokens = [];
      String country = '해외';
      String englishTitle = '';
      final List<String> titleCandidates = [];

      for (final tok in tokens) {
        final dateMatch = RegExp(r'^(\d{1,2})월\s*(\d{1,2})일$').firstMatch(tok);
        if (dateMatch != null) {
          month = int.tryParse(dateMatch.group(1) ?? '1') ?? 1;
          datePart = tok;
          continue;
        }
        if (RegExp(r'^\([월화수목금토일]\)$').hasMatch(tok)) {
          weekdayPart = tok;
          continue;
        }
        if (knownDistances.contains(tok)) {
          if (!distTokens.contains(tok)) distTokens.add(tok);
          continue;
        }
        if (tok.contains('|')) {
          final parts = tok.split('|').map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
          if (parts.isNotEmpty) {
            country = parts.first;
            if (parts.length >= 2) {
              englishTitle = parts[1];
            }
          }
          continue;
        }
        titleCandidates.add(tok);
      }

      if (titleCandidates.isEmpty) continue;
      final title = titleCandidates.first;
      final dateText = weekdayPart.isNotEmpty ? '$datePart $weekdayPart' : datePart;

      results.add(
        Race(
          id: id,
          title: title,
          month: month,
          dateText: dateText.isNotEmpty ? dateText : '$month월',
          distances: distTokens.isNotEmpty ? distTokens.join(', ') : '마라톤',
          region: country,
          description: englishTitle,
          url: 'https://marathongo.co.kr$href',
          isOverseas: true,
        ),
      );
    }
    return results;
  }
}

const String _marathongoOverseasBase = 'https://marathongo.co.kr/raceDetail/overseas/';

const List<Race> kInitialOverseasRaces = [
  Race(
    id: 'overseas_2026-shanghai-marathon',
    title: '상하이 마라톤',
    month: 12,
    dateText: '12월 6일 (일)',
    distances: '풀',
    region: '중국',
    description: 'Shanghai Marathon',
    url: '${_marathongoOverseasBase}2026-shanghai-marathon',
    isOverseas: true,
  ),
  Race(
    id: 'overseas_2025-fukuoka-international-marathon',
    title: '후쿠오카 국제 마라톤',
    month: 12,
    dateText: '12월 6일 (일)',
    distances: '풀',
    region: '일본',
    description: 'Fukuoka International Marathon',
    url: '${_marathongoOverseasBase}2025-fukuoka-international-marathon',
    isOverseas: true,
  ),
  Race(
    id: 'overseas_2026-valencia-trinidad-alfonso-marathon',
    title: '발렌시아 트리니다드 알폰소 마라톤',
    month: 12,
    dateText: '12월 6일 (일)',
    distances: '풀',
    region: '스페인',
    description: 'Valencia Trinidad Alfonso Marathon',
    url: '${_marathongoOverseasBase}2026-valencia-trinidad-alfonso-marathon',
    isOverseas: true,
  ),
  Race(
    id: 'overseas_2026-byd-singapore-international-marathon',
    title: '아디다스가 선보이는 BYD 싱가포르 국제 마라톤',
    month: 12,
    dateText: '12월 6일 (일)',
    distances: '풀, 하프, 로드',
    region: '싱가포르',
    description: 'BYD Singapore International Marathon presented by adidas',
    url: '${_marathongoOverseasBase}2026-byd-singapore-international-marathon',
    isOverseas: true,
  ),
  Race(
    id: 'overseas_2026-mt-fuji-international-marathon',
    title: '후지산 국제 마라톤',
    month: 12,
    dateText: '12월 13일 (일)',
    distances: '풀',
    region: '일본',
    description: 'Mt. Fuji International Marathon',
    url: '${_marathongoOverseasBase}2026-mt-fuji-international-marathon',
    isOverseas: true,
  ),
  Race(
    id: 'overseas_2026-nara-marathon',
    title: '나라 마라톤',
    month: 12,
    dateText: '12월 13일 (일)',
    distances: '풀',
    region: '일본',
    description: 'Nara Marathon',
    url: '${_marathongoOverseasBase}2026-nara-marathon',
    isOverseas: true,
  ),
];
