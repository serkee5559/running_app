import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'firebase_run_service.dart';

class KakaoUserProfile {
  final String userId; // e.g. 'kakao_123456789'
  final String nickname;
  final String? profileImageUrl;

  const KakaoUserProfile({
    required this.userId,
    required this.nickname,
    this.profileImageUrl,
  });

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'nickname': nickname,
        'profileImageUrl': profileImageUrl,
      };

  factory KakaoUserProfile.fromJson(Map<String, dynamic> json) =>
      KakaoUserProfile(
        userId: json['userId'] as String,
        nickname: json['nickname'] as String? ?? '러너',
        profileImageUrl: json['profileImageUrl'] as String?,
      );
}

class KakaoAuthService {
  /// Kakao Developers > 앱 설정 > 앱 키에서 발급받은 키를 입력하세요.
  static const String nativeAppKey = '6401cd09aebbe94fbaa8044c102268d7';
  static const String javaScriptAppKey = '91111e466fe4e0f5d0646741d7ba7390';
  static const String _profilePrefKey = 'kakao_user_profile_v1';

  static bool get isConfigured =>
      kIsWeb ? javaScriptAppKey.trim().isNotEmpty : nativeAppKey.trim().isNotEmpty;

  static void initSdkIfConfigured() {
    if (!isConfigured) return;
    KakaoSdk.init(
      nativeAppKey: nativeAppKey.trim().isEmpty ? null : nativeAppKey.trim(),
      javaScriptAppKey:
          javaScriptAppKey.trim().isEmpty ? null : javaScriptAppKey.trim(),
    );
  }

  Future<KakaoUserProfile?> getSavedProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_profilePrefKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return KakaoUserProfile.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  /// 앱 실행 시 기존 로그인 세션이 있으면 Firestore에 최근 접속 정보 동기화
  Future<void> syncSavedProfileIfLoggedIn() async {
    final saved = await getSavedProfile();
    if (saved == null) return;
    await FirebaseUserService.upsertUserProfile(
      userId: saved.userId,
      nickname: saved.nickname,
      profileImageUrl: saved.profileImageUrl,
    );
  }

  Future<KakaoUserProfile?> login() async {
    if (!isConfigured) return null;

    if (!kIsWeb && await isKakaoTalkInstalled()) {
      try {
        await UserApi.instance.loginWithKakaoTalk();
      } catch (e) {
        if (e is KakaoAuthException &&
            e.error == AuthErrorCause.accessDenied) {
          rethrow;
        }
        final msg = e.toString();
        if (msg.contains('CANCELED') || msg.contains('canceled')) {
          rethrow;
        }
        await UserApi.instance.loginWithKakaoAccount();
      }
    } else {
      await UserApi.instance.loginWithKakaoAccount();
    }

    final user = await UserApi.instance.me();
    final profile = KakaoUserProfile(
      userId: 'kakao_${user.id}',
      nickname: user.kakaoAccount?.profile?.nickname ?? '카카오 러너',
      profileImageUrl: user.kakaoAccount?.profile?.profileImageUrl,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profilePrefKey, jsonEncode(profile.toJson()));

    await FirebaseUserService.upsertUserProfile(
      userId: profile.userId,
      nickname: profile.nickname,
      profileImageUrl: profile.profileImageUrl,
    );
    return profile;
  }

  Future<void> logout() async {
    if (isConfigured) {
      try {
        await UserApi.instance.logout();
      } catch (_) {}
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_profilePrefKey);
  }
}
