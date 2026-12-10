import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

class GarminAuthService {
  /// 1. Garmin Connect Developer Portal에서 발급받은 Client ID를 입력하세요.
  static const String clientId = '';

  /// 2. Firebase Functions 배포 후 발급된 garminExchangeToken / garminDisconnect URL을 입력하세요.
  static const String backendExchangeUrl = '';
  static const String backendDisconnectUrl = '';

  static const String redirectUri = 'daligo://garmin-callback';
  static const String _authHost = 'connect.garmin.com';
  static const String _authPath = '/oauth2Confirm';

  static const String _verifierKey = 'garmin_pkce_verifier_v1';
  static const String _stateKey = 'garmin_oauth_state_v1';
  static const String _garminUserIdKey = 'garmin_connected_user_id_v1';

  static bool get isConfigured =>
      clientId.trim().isNotEmpty && backendExchangeUrl.trim().isNotEmpty;

  String _randomBase64Url(int length) {
    final rand = Random.secure();
    final bytes = List<int>.generate(length, (_) => rand.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  String _codeChallenge(String verifier) {
    return base64UrlEncode(utf8.encode(verifier)).replaceAll('=', '');
  }

  Future<bool> launchGarminLogin() async {
    if (!isConfigured) return false;

    final verifier = _randomBase64Url(48);
    final state = _randomBase64Url(16);
    final challenge = _codeChallenge(verifier);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_verifierKey, verifier);
    await prefs.setString(_stateKey, state);

    final uri = Uri(
      scheme: 'https',
      host: _authHost,
      path: _authPath,
      queryParameters: {
        'client_id': clientId.trim(),
        'response_type': 'code',
        'redirect_uri': redirectUri,
        'code_challenge': challenge,
        'code_challenge_method': 'S256',
        'state': state,
      },
    );

    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Future<({bool success, String message})> handleCallbackUri(
    Uri uri, {
    required String? appUserId,
  }) async {
    if (uri.scheme != 'daligo' || uri.host != 'garmin-callback') {
      return (success: false, message: '잘못된 콜백 주소입니다.');
    }

    final error = uri.queryParameters['error'];
    if (error != null && error.isNotEmpty) {
      return (success: false, message: 'Garmin 연동이 취소되었습니다. ($error)');
    }

    final code = uri.queryParameters['code'];
    final returnedState = uri.queryParameters['state'];
    if (code == null || code.isEmpty) {
      return (success: false, message: 'Garmin 인증 코드를 받지 못했습니다.');
    }

    final prefs = await SharedPreferences.getInstance();
    final savedState = prefs.getString(_stateKey);
    final verifier = prefs.getString(_verifierKey);
    if (savedState != null && returnedState != savedState) {
      return (success: false, message: '인증 상태 검증에 실패했습니다.');
    }
    if (verifier == null || verifier.isEmpty) {
      return (success: false, message: '인증 세션이 만료되었습니다. 다시 시도해 주세요.');
    }

    try {
      final resp = await http
          .post(
            Uri.parse(backendExchangeUrl.trim()),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'code': code,
              'codeVerifier': verifier,
              'redirectUri': redirectUri,
              'appUserId': appUserId ?? '',
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final garminUserId = data['garminUserId'] as String? ?? '';
        if (garminUserId.isNotEmpty) {
          await prefs.setString(_garminUserIdKey, garminUserId);
        }
        await prefs.remove(_verifierKey);
        await prefs.remove(_stateKey);
        return (success: true, message: 'Garmin Connect 계정이 연동되었습니다.');
      }
      return (
        success: false,
        message: 'Garmin 토큰 교환 실패 (${resp.statusCode})',
      );
    } catch (e) {
      return (success: false, message: 'Garmin 연동 중 오류가 발생했습니다: $e');
    }
  }

  Future<void> disconnect({required String? appUserId}) async {
    final prefs = await SharedPreferences.getInstance();
    final garminUserId = prefs.getString(_garminUserIdKey);
    if (backendDisconnectUrl.trim().isNotEmpty && garminUserId != null) {
      try {
        await http
            .post(
              Uri.parse(backendDisconnectUrl.trim()),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'garminUserId': garminUserId,
                'appUserId': appUserId ?? '',
              }),
            )
            .timeout(const Duration(seconds: 8));
      } catch (_) {}
    }
    await prefs.remove(_garminUserIdKey);
  }
}
