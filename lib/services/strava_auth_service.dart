import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../screens/my_run_screen.dart';

class StravaAuthService {
  /// Strava API 설정 페이지(My API Application)에서 발급받은 Client ID와 Client Secret을 입력하세요.
  static const String clientId = '';
  static const String clientSecret = '';
  static const String redirectUri = 'daligo://strava-callback';

  static const String _stravaHost = 'www.strava.com';
  static const String _accessTokenKey = 'strava_access_token_v1';
  static const String _refreshTokenKey = 'strava_refresh_token_v1';
  static const String _expiresAtKey = 'strava_expires_at_v1';

  static bool get isConfigured =>
      clientId.trim().isNotEmpty && clientSecret.trim().isNotEmpty;

  Future<bool> isConnected() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_accessTokenKey);
    return token != null && token.isNotEmpty;
  }

  Future<bool> launchStravaLogin() async {
    if (!isConfigured) return false;
    final uri = Uri(
      scheme: 'https',
      host: _stravaHost,
      path: '/oauth/authorize',
      queryParameters: {
        'client_id': clientId.trim(),
        'redirect_uri': redirectUri,
        'response_type': 'code',
        'approval_prompt': 'auto',
        'scope': 'activity:read_all',
      },
    );
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<({bool success, String message})> handleCallbackUri(Uri uri) async {
    if (uri.scheme != 'daligo' || uri.host != 'strava-callback') {
      return (success: false, message: '잘못된 Strava 콜백 주소입니다.');
    }

    final error = uri.queryParameters['error'];
    if (error != null && error.isNotEmpty) {
      return (success: false, message: 'Strava 연동이 취소되었습니다.');
    }

    final code = uri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      return (success: false, message: 'Strava 인증 코드를 받지 못했습니다.');
    }

    try {
      final tokenUri = Uri(
        scheme: 'https',
        host: _stravaHost,
        path: '/oauth/token',
      );
      final resp = await http
          .post(
            tokenUri,
            body: {
              'client_id': clientId.trim(),
              'client_secret': clientSecret.trim(),
              'code': code,
              'grant_type': 'authorization_code',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        await _saveTokens(data);
        return (success: true, message: 'Strava 계정이 연동되었습니다.');
      }
      return (success: false, message: 'Strava 토큰 발급 실패 (${resp.statusCode})');
    } catch (e) {
      return (success: false, message: 'Strava 연동 중 오류: $e');
    }
  }

  Future<void> _saveTokens(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        _accessTokenKey, data['access_token'] as String? ?? '');
    await prefs.setString(
        _refreshTokenKey, data['refresh_token'] as String? ?? '');
    await prefs.setInt(
        _expiresAtKey, (data['expires_at'] as num?)?.toInt() ?? 0);
  }

  Future<String?> _getValidAccessToken() async {
    final prefs = await SharedPreferences.getInstance();
    final accessToken = prefs.getString(_accessTokenKey);
    final refreshToken = prefs.getString(_refreshTokenKey);
    final expiresAt = prefs.getInt(_expiresAtKey) ?? 0;

    if (accessToken == null || accessToken.isEmpty) return null;

    final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (expiresAt > nowSec + 60) {
      return accessToken;
    }

    if (refreshToken == null || refreshToken.isEmpty || !isConfigured) {
      return accessToken;
    }

    try {
      final tokenUri = Uri(
        scheme: 'https',
        host: _stravaHost,
        path: '/oauth/token',
      );
      final resp = await http
          .post(
            tokenUri,
            body: {
              'client_id': clientId.trim(),
              'client_secret': clientSecret.trim(),
              'grant_type': 'refresh_token',
              'refresh_token': refreshToken,
            },
          )
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        await _saveTokens(data);
        return data['access_token'] as String?;
      }
    } catch (_) {}

    return accessToken;
  }

  Future<List<RunRecord>> fetchRecentRunningActivities({int limit = 30}) async {
    final token = await _getValidAccessToken();
    if (token == null) return [];

    try {
      final activitiesUri = Uri(
        scheme: 'https',
        host: _stravaHost,
        path: '/api/v3/athlete/activities',
        queryParameters: {'per_page': '$limit'},
      );
      final resp = await http
          .get(
            activitiesUri,
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode != 200) return [];

      final list = jsonDecode(utf8.decode(resp.bodyBytes)) as List<dynamic>;
      final List<RunRecord> runs = [];

      for (final item in list) {
        final act = item as Map<String, dynamic>;
        final type =
            (act['sport_type'] ?? act['type'] ?? '').toString().toLowerCase();
        if (!type.contains('run')) continue;

        final distMeters = (act['distance'] as num?)?.toDouble() ?? 0.0;
        final distKm = distMeters / 1000.0;
        final movingSec = (act['moving_time'] as num?)?.toInt() ?? 0;
        if (distKm <= 0 || movingSec <= 0) continue;

        final startStr = act['start_date_local'] as String? ?? '';
        final dt = DateTime.tryParse(startStr) ?? DateTime.now();

        runs.add(
          RunRecord(
            id: 'strava_${act['id']}',
            dateLabel: '${dt.month}월 ${dt.day}일',
            title: (act['name'] as String?)?.trim().isNotEmpty == true
                ? act['name'] as String
                : 'Strava 러닝',
            distanceKm: double.parse(distKm.toStringAsFixed(2)),
            durationSeconds: movingSec,
            source: 'Strava',
          ),
        );
      }
      return runs;
    } catch (_) {
      return [];
    }
  }

  Future<void> disconnect() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_accessTokenKey);
    await prefs.remove(_refreshTokenKey);
    await prefs.remove(_expiresAtKey);
  }
}
