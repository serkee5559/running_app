import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../screens/my_run_screen.dart';
import 'firebase_rating_service.dart';
import 'kakao_auth_service.dart';

class FirebaseRunService {
  String get _projectId => FirebaseRatingService.firebaseProjectId.trim();

  bool get isConfigured => _projectId.isNotEmpty;

  String get _baseUrl =>
      'https://firestore.googleapis.com/v1/projects/$_projectId/databases/(default)/documents';

  Future<List<RunRecord>> fetchUserRuns(String userId) async {
    if (!isConfigured || userId.isEmpty) return [];

    final uri = Uri.parse('$_baseUrl/users/$userId/runs?pageSize=200');
    try {
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return [];

      final decoded =
          jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final docs = decoded['documents'] as List<dynamic>? ?? [];
      final List<RunRecord> list = [];

      for (final doc in docs) {
        final map = doc as Map<String, dynamic>;
        final fields = map['fields'] as Map<String, dynamic>?;
        if (fields == null) continue;

        String strVal(String k) =>
            (fields[k] as Map<String, dynamic>?)?['stringValue'] as String? ??
            '';
        int intVal(String k) =>
            int.tryParse(
              ((fields[k] as Map<String, dynamic>?)?['integerValue'] ?? '0')
                  .toString(),
            ) ??
            0;
        double dblVal(String k) =>
            ((fields[k] as Map<String, dynamic>?)?['doubleValue'] as num?)
                ?.toDouble() ??
            0.0;

        final id = strVal('id');
        if (id.isEmpty) continue;

        list.add(
          RunRecord(
            id: id,
            dateLabel: strVal('dateLabel'),
            title: strVal('title'),
            distanceKm: dblVal('distanceKm'),
            durationSeconds: intVal('durationSeconds'),
            source: strVal('source').isNotEmpty ? strVal('source') : '직접 입력',
          ),
        );
      }

      list.sort((a, b) => b.id.compareTo(a.id));
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<bool> saveRun(String userId, RunRecord record) async {
    if (!isConfigured || userId.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/users/$userId/runs/${record.id}');
    try {
      final resp = await http
          .patch(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'fields': {
                'id': {'stringValue': record.id},
                'dateLabel': {'stringValue': record.dateLabel},
                'title': {'stringValue': record.title},
                'distanceKm': {'doubleValue': record.distanceKm},
                'durationSeconds': {
                  'integerValue': record.durationSeconds.toString(),
                },
                'source': {'stringValue': record.source},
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

  Future<bool> deleteRun(String userId, String runId) async {
    if (!isConfigured || userId.isEmpty || runId.isEmpty) return false;

    final uri = Uri.parse('$_baseUrl/users/$userId/runs/$runId');
    try {
      final resp = await http.delete(uri).timeout(const Duration(seconds: 8));
      return (resp.statusCode >= 200 && resp.statusCode < 300) ||
          resp.statusCode == 404;
    } catch (_) {
      return false;
    }
  }

  Future<void> saveSyncSettings({
    required String userId,
    required bool garmin,
    required bool apple,
    required bool android,
  }) async {
    if (!isConfigured || userId.isEmpty) return;
    final uri = Uri.parse(
      '$_baseUrl/users/$userId'
      '?updateMask.fieldPaths=garminConnected'
      '&updateMask.fieldPaths=appleHealthConnected'
      '&updateMask.fieldPaths=healthConnectConnected'
      '&updateMask.fieldPaths=updatedAt',
    );
    try {
      await http
          .patch(
            uri,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'fields': {
                'garminConnected': {'booleanValue': garmin},
                'appleHealthConnected': {'booleanValue': apple},
                'healthConnectConnected': {'booleanValue': android},
                'updatedAt': {
                  'timestampValue': DateTime.now().toUtc().toIso8601String(),
                },
              },
            }),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  Future<({bool garmin, bool apple, bool android})?> fetchSyncSettings(
      String userId) async {
    if (!isConfigured || userId.isEmpty) return null;
    final uri = Uri.parse('$_baseUrl/users/$userId');
    try {
      final resp = await http.get(uri).timeout(const Duration(seconds: 8));
      if (resp.statusCode != 200) return null;
      final decoded =
          jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
      final fields = decoded['fields'] as Map<String, dynamic>?;
      if (fields == null) return null;

      bool boolVal(String k) =>
          (fields[k] as Map<String, dynamic>?)?['booleanValue'] as bool? ??
          false;

      return (
        garmin: boolVal('garminConnected'),
        apple: boolVal('appleHealthConnected'),
        android: boolVal('healthConnectConnected'),
      );
    } catch (_) {
      return null;
    }
  }
}

class FirebaseUserService {
  static final FirebaseRunService _runService = FirebaseRunService();

  static String get _platformName {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.macOS:
        return 'macos';
      default:
        return 'other';
    }
  }

  static Future<void> upsertUserProfile({
    required String userId,
    required String nickname,
    String? profileImageUrl,
  }) async {
    if (!_runService.isConfigured || userId.isEmpty) return;
    try {
      final docUrl = '${_runService._baseUrl}/users/$userId';
      final checkRes =
          await http.get(Uri.parse(docUrl)).timeout(const Duration(seconds: 8));
      final isNewUser = checkRes.statusCode == 404;
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final fields = <String, dynamic>{
        'userId': {'stringValue': userId},
        'provider': {'stringValue': 'kakao'},
        'nickname': {'stringValue': nickname},
        'profileImageUrl': {'stringValue': profileImageUrl ?? ''},
        'platform': {'stringValue': _platformName},
        'lastLoginAt': {'timestampValue': nowIso},
        'lastActiveAt': {'timestampValue': nowIso},
      };
      if (isNewUser) {
        fields['createdAt'] = {'timestampValue': nowIso};
      }
      final maskParams = fields.keys
          .map((k) => 'updateMask.fieldPaths=${Uri.encodeQueryComponent(k)}')
          .join('&');
      await http
          .patch(
            Uri.parse('$docUrl?$maskParams'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'fields': fields}),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  static Future<void> logAppUsage({
    required String type,
    required String target,
    String? counterField,
    Map<String, dynamic>? metadata,
  }) async {
    if (!_runService.isConfigured) return;
    try {
      final profile = await KakaoAuthService().getSavedProfile();
      if (profile == null || profile.userId.isEmpty) return;
      final userId = profile.userId;
      final nowIso = DateTime.now().toUtc().toIso8601String();
      final logFields = <String, dynamic>{
        'type': {'stringValue': type},
        'target': {'stringValue': target},
        'platform': {'stringValue': _platformName},
        'createdAt': {'timestampValue': nowIso},
      };
      if (metadata != null && metadata.isNotEmpty) {
        logFields['metadata'] = _toFirestoreValue(metadata);
      }
      await http
          .post(
            Uri.parse('${_runService._baseUrl}/users/$userId/activity_logs'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'fields': logFields}),
          )
          .timeout(const Duration(seconds: 8));

      final docPath =
          'projects/${_runService._projectId}/databases/(default)/documents/users/$userId';
      final writes = <Map<String, dynamic>>[
        {
          'update': {
            'name': docPath,
            'fields': {
              'lastActiveAt': {'timestampValue': nowIso},
            },
          },
          'updateMask': {
            'fieldPaths': ['lastActiveAt'],
          },
        },
      ];
      if (counterField != null && counterField.isNotEmpty) {
        writes.add({
          'transform': {
            'document': docPath,
            'fieldTransforms': [
              {
                'fieldPath': 'usageSummary.$counterField',
                'increment': {'integerValue': '1'},
              },
            ],
          },
        });
      }
      await http
          .post(
            Uri.parse('${_runService._baseUrl}:commit'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'writes': writes}),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  static Map<String, dynamic> _toFirestoreValue(dynamic value) {
    if (value == null) return {'nullValue': null};
    if (value is bool) return {'booleanValue': value};
    if (value is int) return {'integerValue': value.toString()};
    if (value is double) return {'doubleValue': value};
    if (value is Map) {
      final mapFields = <String, dynamic>{};
      value.forEach((k, v) {
        mapFields[k.toString()] = _toFirestoreValue(v);
      });
      return {
        'mapValue': {'fields': mapFields},
      };
    }
    if (value is List) {
      return {
        'arrayValue': {
          'values': value.map(_toFirestoreValue).toList(),
        },
      };
    }
    return {'stringValue': value.toString()};
  }
}
