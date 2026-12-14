import 'dart:async';
import 'dart:io' show Platform;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'food_item.dart';

/// 음식 검색 화면의 "검색 결과가 이상해요" 문의 한 건.
///
/// 누가 보냈는지는 담지 않는다(uid·기기 모델 없음). 답장할 내용이 아니라 어떤
/// 검색어의 결과가 틀리는지 모아 보려는 것이고, 계정과 잇지 않으면 탈퇴 때 따로
/// 지울 것도 없다.
class SearchFeedback {
  const SearchFeedback({
    required this.category,
    required this.note,
    required this.query,
    required this.shownResults,
  });

  /// 문의 유형(시트에서 고른 한 줄).
  final String category;

  /// 사용자가 적은 메모. 비어 있을 수 있다.
  final String note;

  /// 문의할 때 검색창에 있던 검색어. 비어 있을 수 있다.
  final String query;

  /// 그 검색어로 화면에 떠 있던 결과(위에서부터). 무엇을 보고 이상하다고 했는지
  /// 되묻지 않으려고 같이 보낸다.
  final List<FoodItem> shownResults;

  /// `firestore.rules` 의 `searchFeedback` 제한과 같은 값이다. 한쪽만 바꾸면
  /// 서버가 문의를 거절한다.
  static const int maxNoteLength = 500;
  static const int maxQueryLength = 100;
  static const int maxResults = 5;
  static const int maxResultLength = 120;
  static const int maxCategoryLength = 40;

  /// Firestore 에 쓰는 모양. `createdAt` 은 [SearchFeedbackService] 가 더한다.
  Map<String, Object?> toJson({
    required String appVersion,
    required String platform,
  }) =>
      {
        'category': _cut(category.trim(), maxCategoryLength),
        'note': _cut(note.trim(), maxNoteLength),
        'query': _cut(query.trim(), maxQueryLength),
        'results': [
          for (final item in shownResults.take(maxResults))
            _cut(_resultLine(item), maxResultLength),
        ],
        'appVersion': appVersion,
        'platform': platform,
      };

  static String _resultLine(FoodItem item) =>
      item.brand.isEmpty ? item.name : '${item.brand} ${item.name}';

  static String _cut(String s, int max) =>
      s.length <= max ? s : s.substring(0, max);
}

/// 검색 문의를 서버(Firestore `searchFeedback`)에 남긴다. 운영자는 Firebase
/// 콘솔에서 읽는다. 앱은 만들기만 할 수 있고 읽거나 고칠 수 없다(보안 규칙).
class SearchFeedbackService {
  SearchFeedbackService._();

  static const String collection = 'searchFeedback';

  /// 서버 답을 기다리는 최대 시간. 넘기면 보낸 것으로 본다: Firestore 는 연결이
  /// 없을 때 쓰기를 기기에 쌓아 두고 연결되면 보낸다.
  static const Duration ackTimeout = Duration(seconds: 4);

  /// 실제로 쓰는 함수. 테스트에서 바꿔 끼운다.
  @visibleForTesting
  static Future<void> Function(Map<String, Object?> data) writer = _write;

  /// 문의를 보낸다. 서버가 거절했거나 쓰지 못했으면 false.
  static Future<bool> submit(SearchFeedback feedback) async {
    final data = feedback.toJson(
      appVersion: await _appVersion(),
      platform: _platform(),
    );
    try {
      await writer(data).timeout(ackTimeout);
      return true;
    } on TimeoutException {
      // 연결이 느리거나 없다. 쓰기는 기기에 남아 연결되면 올라간다.
      return true;
    } catch (e) {
      debugPrint('검색 문의 전송 실패: $e');
      return false;
    }
  }

  static Future<void> _write(Map<String, Object?> data) =>
      FirebaseFirestore.instance.collection(collection).doc().set({
        ...data,
        'createdAt': FieldValue.serverTimestamp(),
      });

  /// "1.2.3 (45)" 꼴의 앱 버전. 조회하지 못하면 '알 수 없음'.
  static Future<String> _appVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      return '${info.version} (${info.buildNumber})';
    } catch (e) {
      debugPrint('앱 버전 조회 실패: $e');
      return '알 수 없음';
    }
  }

  static String _platform() {
    try {
      return Platform.operatingSystem;
    } catch (_) {
      return 'unknown';
    }
  }
}
