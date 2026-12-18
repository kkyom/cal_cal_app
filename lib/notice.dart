import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 공지 글의 글자 버튼이 여는 앱 안 화면. 서버 값은 `app:<이름>`이다.
enum NoticeAppTarget {
  paywall('paywall'),
  terms('terms'),
  privacy('privacy');

  const NoticeAppTarget(this.key);

  /// `app:` 뒤에 오는 이름.
  final String key;
}

/// 공지 글 아래 글자 버튼이 가는 곳. 웹 주소([NoticeWebLink])이거나 앱 안
/// 화면([NoticeAppLink])이다.
sealed class NoticeLink {
  const NoticeLink();

  /// 서버 값(`https://…` 또는 `app:paywall`)을 읽는다. 모르는 값이면 null을
  /// 돌려주고, 그 글은 버튼 없이 보인다. 나중에 `app:` 이름이 늘어도 옛 앱이
  /// 열 수 없는 버튼을 띄우지 않는다.
  static NoticeLink? parse(String? raw) {
    final value = raw?.trim() ?? '';
    if (value.isEmpty) return null;
    if (value.startsWith('app:')) {
      final key = value.substring(4);
      for (final target in NoticeAppTarget.values) {
        if (target.key == key) return NoticeAppLink(target);
      }
      return null;
    }
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return null;
    return NoticeWebLink(uri);
  }
}

class NoticeWebLink extends NoticeLink {
  const NoticeWebLink(this.uri);

  final Uri uri;
}

class NoticeAppLink extends NoticeLink {
  const NoticeAppLink(this.target);

  final NoticeAppTarget target;
}

/// 공지 글 하나(Firestore `notices/{id}`).
///
/// 문서는 저장소의 `tool/notices/notices.json`을 `tool/notices/upload.js`로
/// 올려 만든다. 앱은 읽기만 한다(보안 규칙).
@immutable
class Notice {
  const Notice({
    required this.id,
    required this.title,
    required this.body,
    required this.publishedAt,
    this.linkLabel,
    this.link,
  });

  /// 지금 앱이 보여 주는 글 종류. 커뮤니티·친구 소식이 생기면 종류가 늘고,
  /// 그 전의 앱은 모르는 종류를 건너뛴다.
  static const String typeApp = 'app';

  final String id;
  final String title;
  final String body;

  /// 게시 시각. 목록 순서와 안 읽음 판단의 기준이다.
  final DateTime publishedAt;

  /// 글자 버튼 문구와 갈 곳. 둘 다 있어야 버튼이 보인다.
  final String? linkLabel;
  final NoticeLink? link;

  bool get hasLink => link != null && (linkLabel ?? '').isNotEmpty;

  /// Firestore 문서를 읽는다. 앱이 보여 줄 수 없는 글(모르는 종류, 제목·본문·
  /// 게시 시각이 빠진 글)은 null이다.
  static Notice? fromMap(String id, Map<String, Object?> data) {
    if (data['type'] != typeApp) return null;
    final title = data['title'];
    final body = data['body'];
    final at = data['publishedAt'];
    final publishedAt = switch (at) {
      final Timestamp t => t.toDate(),
      final DateTime d => d,
      _ => null,
    };
    if (title is! String || title.trim().isEmpty) return null;
    if (body is! String || body.trim().isEmpty) return null;
    if (publishedAt == null) return null;
    final label = data['linkLabel'];
    final rawLink = data['link'];
    return Notice(
      id: id,
      title: title.trim(),
      body: body.trim(),
      publishedAt: publishedAt,
      linkLabel: label is String ? label.trim() : null,
      link: NoticeLink.parse(rawLink is String ? rawLink : null),
    );
  }
}

/// 공지사항을 읽고, 이 기기에서 어디까지 봤는지 기억한다.
///
/// 읽음 기록은 서버에 두지 않는다. 공지사항 화면을 열면 그때 본 가장 새 글의
/// 게시 시각을 기기(SharedPreferences)에 남기고, 그보다 새 글이 올라오면 홈
/// 벨에 점이 켜진다. 기기 시계가 아니라 서버의 게시 시각끼리 비교한다.
class NoticeService {
  NoticeService._();

  static const String collection = 'notices';

  /// 공지사항 화면이 한 번에 읽는 글 수.
  static const int feedLimit = 20;

  /// 홈이 새 공지를 다시 확인하는 최소 간격. 앱으로 돌아올 때마다 읽지 않게
  /// 한다(확인 한 번 = 문서 읽기 한 번).
  static const Duration unreadCheckInterval = Duration(minutes: 10);

  static const String _lastSeenKey = 'notice.lastSeenAt';

  /// 서버에서 최신순으로 [limit]개까지 읽는 함수. 테스트에서 바꿔 끼운다.
  @visibleForTesting
  static Future<List<Notice>> Function(int limit) loader = _load;

  /// 아직 안 본 공지가 있는지. 홈 벨이 이 값을 듣는다.
  static final ValueNotifier<bool> hasUnread = ValueNotifier(false);

  static DateTime? _lastUnreadCheck;

  /// 읽음 기록이 바뀔 때마다 오른다. 그 전에 시작한 확인의 결과는 버린다.
  static int _seenGeneration = 0;

  /// 공지사항 화면에 보일 글(최신순).
  static Future<List<Notice>> load() => loader(feedLimit);

  /// 이 기기에서 마지막으로 본 글의 게시 시각. 본 적이 없으면 null.
  static Future<DateTime?> lastSeenAt() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_lastSeenKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// 가장 새 글의 게시 시각 [latest]가 마지막으로 본 시각 [lastSeen]보다 뒤면
  /// 안 읽은 공지가 있다. 처음 설치한 기기([lastSeen] 없음)는 글이 하나라도
  /// 있으면 알린다.
  static bool isUnread({DateTime? latest, DateTime? lastSeen}) =>
      latest != null && (lastSeen == null || latest.isAfter(lastSeen));

  /// 공지사항 화면에서 '새 글' 점을 붙일 글의 id. 처음 연 기기에서는 가장 새
  /// 글 하나에만 붙인다(옛 글이 모두 새 글로 보이지 않게).
  static Set<String> newNoticeIds(List<Notice> notices, DateTime? lastSeen) {
    if (notices.isEmpty) return const {};
    if (lastSeen == null) return {notices.first.id};
    return {
      for (final notice in notices)
        if (notice.publishedAt.isAfter(lastSeen)) notice.id,
    };
  }

  /// 새 공지가 있는지 서버에서 확인해 [hasUnread]를 맞춘다. 실패하면 값을
  /// 그대로 둔다(벨 점은 꾸밈이라 오류를 알리지 않는다). [force]가 아니면
  /// [unreadCheckInterval] 안에는 다시 읽지 않는다.
  static Future<void> refreshUnread({bool force = false, DateTime? now}) async {
    final at = now ?? DateTime.now();
    final last = _lastUnreadCheck;
    // 기기 시계를 뒤로 돌린 경우(차이가 음수)는 간격이 지난 것으로 본다.
    final elapsed = last == null ? null : at.difference(last);
    if (!force &&
        elapsed != null &&
        !elapsed.isNegative &&
        elapsed < unreadCheckInterval) {
      return;
    }
    _lastUnreadCheck = at;
    final generation = _seenGeneration;
    try {
      final latest = await loader(1);
      final seen = await lastSeenAt();
      // 읽는 사이에 공지사항 화면이 다 본 것으로 남겼으면 점을 다시 켜지 않는다.
      if (generation != _seenGeneration) return;
      hasUnread.value = isUnread(
        latest: latest.isEmpty ? null : latest.first.publishedAt,
        lastSeen: seen,
      );
    } catch (e) {
      // 다음 확인 때 다시 읽게 한다.
      _lastUnreadCheck = last;
      debugPrint('새 공지 확인 실패: $e');
    }
  }

  /// [notices]를 다 본 것으로 남기고 벨 점을 끈다. 이미 더 새 글까지 봤으면
  /// 기록을 되돌리지 않는다.
  static Future<void> markSeen(List<Notice> notices) async {
    _seenGeneration++;
    hasUnread.value = false;
    if (notices.isEmpty) return;
    var latest = notices.first.publishedAt;
    for (final notice in notices) {
      if (notice.publishedAt.isAfter(latest)) latest = notice.publishedAt;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final prev = prefs.getInt(_lastSeenKey);
      final ms = latest.millisecondsSinceEpoch;
      if (prev == null || ms > prev) await prefs.setInt(_lastSeenKey, ms);
    } catch (e) {
      debugPrint('공지 읽음 기록 실패: $e');
    }
  }

  /// 테스트 사이에 남은 상태를 지운다.
  @visibleForTesting
  static void resetForTest() {
    loader = _load;
    hasUnread.value = false;
    _lastUnreadCheck = null;
    _seenGeneration = 0;
  }

  static Future<List<Notice>> _load(int limit) async {
    // 숨긴 글은 보안 규칙이 막으므로 조건을 같이 걸어야 목록 읽기가 허용된다.
    // 글 종류도 서버에서 거른다. 앱에서만 거르면 나중에 다른 종류의 글이
    // 최신 자리를 차지했을 때 이 버전의 벨과 목록이 앱 공지를 놓친다.
    final snap = await FirebaseFirestore.instance
        .collection(collection)
        .where('visible', isEqualTo: true)
        .where('type', isEqualTo: Notice.typeApp)
        .orderBy('publishedAt', descending: true)
        .limit(limit)
        .get();
    return [
      for (final doc in snap.docs) ?Notice.fromMap(doc.id, doc.data()),
    ];
  }
}
