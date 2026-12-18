import 'dart:async';

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cal_cal_app/notice.dart';
import 'package:cal_cal_app/theme/theme.dart';
import 'package:cal_cal_app/widgets/widgets.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 공지 글 읽기, 안 읽음 판단, 홈 벨 그림.

Notice _notice(String id, DateTime at) =>
    Notice(id: id, title: '제목 $id', body: '본문', publishedAt: at);

/// 24 격자의 두 배로 그려 칸 가운데를 읽는다.
const int _px = 48;

Future<ByteData> _renderBell(WidgetTester tester, {required bool unread}) async {
  final data = await tester.runAsync(() async {
    final recorder = ui.PictureRecorder();
    NoticeBellPainter(
      hasUnread: unread,
      color: AppColors.textPrimary,
      surface: AppColors.bgApp,
    ).paint(Canvas(recorder), Size(_px.toDouble(), _px.toDouble()));
    final image = await recorder.endRecording().toImage(_px, _px);
    final bytes = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    image.dispose();
    return bytes;
  });
  return data!;
}

/// 24 격자 좌표 (x, y)가 든 칸의 ARGB. 투명이면 0.
int _argbAt(ByteData d, double x, double y) {
  final i = ((y * 2).floor() * _px + (x * 2).floor()) * 4;
  final a = d.getUint8(i + 3);
  if (a == 0) return 0;
  return (a << 24) |
      (d.getUint8(i) << 16) |
      (d.getUint8(i + 1) << 8) |
      d.getUint8(i + 2);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NoticeService.resetForTest();
  });
  tearDown(NoticeService.resetForTest);

  group('Notice.fromMap', () {
    final at = DateTime(2026, 12, 19, 9);
    Map<String, Object?> doc([Map<String, Object?> over = const {}]) => {
      'type': 'app',
      'title': ' 식사 아이콘이 새로워졌어요 ',
      'body': '본문이에요.',
      'publishedAt': Timestamp.fromDate(at),
      'visible': true,
      ...over,
    };

    test('글과 게시 시각을 읽고 앞뒤 빈칸을 뗀다', () {
      final notice = Notice.fromMap('n1', doc())!;
      expect(notice.id, 'n1');
      expect(notice.title, '식사 아이콘이 새로워졌어요');
      expect(notice.publishedAt, at);
      expect(notice.hasLink, isFalse);
    });

    test('모르는 종류와 빠진 칸이 있는 글은 건너뛴다', () {
      expect(Notice.fromMap('n', doc({'type': 'friend'})), isNull);
      expect(Notice.fromMap('n', doc({'title': '  '})), isNull);
      expect(Notice.fromMap('n', doc({'body': null})), isNull);
      expect(Notice.fromMap('n', doc({'publishedAt': '2026-12-19'})), isNull);
    });

    test('글자 버튼은 문구와 갈 곳이 둘 다 있어야 보인다', () {
      final both = Notice.fromMap(
        'n',
        doc({'linkLabel': '구독 살펴보기', 'link': 'app:paywall'}),
      )!;
      expect(both.hasLink, isTrue);
      expect((both.link! as NoticeAppLink).target, NoticeAppTarget.paywall);
      expect(Notice.fromMap('n', doc({'link': 'app:paywall'}))!.hasLink, isFalse);
      expect(
        Notice.fromMap('n', doc({'linkLabel': '보기', 'link': 'app:모름'}))!.hasLink,
        isFalse,
      );
    });
  });

  group('NoticeLink.parse', () {
    test('https 주소와 아는 앱 화면만 받는다', () {
      final web = NoticeLink.parse(' https://example.com/a ');
      expect((web! as NoticeWebLink).uri.host, 'example.com');
      expect(NoticeLink.parse('app:terms'), isA<NoticeAppLink>());
      expect(NoticeLink.parse('app:privacy'), isA<NoticeAppLink>());
    });

    test('그 밖의 값은 버튼 없이 둔다', () {
      for (final raw in [null, '', 'http://example.com', 'app:', 'app:store',
          'javascript:alert(1)', 'https://']) {
        expect(NoticeLink.parse(raw), isNull, reason: '$raw');
      }
    });
  });

  group('안 읽음 판단', () {
    final d1 = DateTime(2026, 12, 12);
    final d2 = DateTime(2026, 12, 16);
    final d3 = DateTime(2026, 12, 19);
    final feed = [_notice('c', d3), _notice('b', d2), _notice('a', d1)];

    test('마지막으로 본 글보다 새 글이 있으면 안 읽음', () {
      expect(NoticeService.isUnread(latest: d3, lastSeen: d2), isTrue);
      expect(NoticeService.isUnread(latest: d2, lastSeen: d2), isFalse);
      expect(NoticeService.isUnread(latest: null, lastSeen: null), isFalse);
    });

    test('처음 설치한 기기는 글이 있으면 알린다', () {
      expect(NoticeService.isUnread(latest: d1, lastSeen: null), isTrue);
    });

    test('새 글 점은 마지막으로 본 뒤의 글에만 붙는다', () {
      expect(NoticeService.newNoticeIds(feed, d1), {'c', 'b'});
      expect(NoticeService.newNoticeIds(feed, d3), isEmpty);
    });

    test('처음 연 기기에서는 가장 새 글 하나에만 붙는다', () {
      expect(NoticeService.newNoticeIds(feed, null), {'c'});
      expect(NoticeService.newNoticeIds(const [], null), isEmpty);
    });

    test('읽음으로 남기면 벨 점이 꺼지고 다음 확인에서도 꺼져 있다', () async {
      NoticeService.loader = (limit) async => feed.take(limit).toList();
      await NoticeService.refreshUnread(force: true);
      expect(NoticeService.hasUnread.value, isTrue);

      await NoticeService.markSeen(feed);
      expect(NoticeService.hasUnread.value, isFalse);
      expect(await NoticeService.lastSeenAt(), d3);

      await NoticeService.refreshUnread(force: true);
      expect(NoticeService.hasUnread.value, isFalse);
    });

    test('더 새 글이 올라오면 다시 켜진다', () async {
      await NoticeService.markSeen(feed);
      NoticeService.loader = (_) async => [_notice('d', DateTime(2026, 12, 25))];
      await NoticeService.refreshUnread(force: true);
      expect(NoticeService.hasUnread.value, isTrue);
    });

    test('읽음 기록은 옛 글로 되돌아가지 않는다', () async {
      await NoticeService.markSeen(feed);
      await NoticeService.markSeen([_notice('a', d1)]);
      expect(await NoticeService.lastSeenAt(), d3);
    });

    test('간격 안에는 서버를 다시 읽지 않는다', () async {
      var reads = 0;
      NoticeService.loader = (_) async {
        reads++;
        return feed;
      };
      final t0 = DateTime(2026, 12, 19, 10);
      await NoticeService.refreshUnread(now: t0);
      await NoticeService.refreshUnread(
        now: t0.add(const Duration(minutes: 3)),
      );
      expect(reads, 1);
      await NoticeService.refreshUnread(
        now: t0.add(NoticeService.unreadCheckInterval),
      );
      expect(reads, 2);
    });

    test('기기 시계가 뒤로 가면 간격이 지난 것으로 보고 다시 읽는다', () async {
      var reads = 0;
      NoticeService.loader = (_) async {
        reads++;
        return feed;
      };
      final t0 = DateTime(2026, 12, 19, 10);
      await NoticeService.refreshUnread(now: t0);
      await NoticeService.refreshUnread(
        now: t0.subtract(const Duration(hours: 2)),
      );
      expect(reads, 2);
    });

    test('확인하는 사이에 읽음으로 남기면 점을 다시 켜지 않는다', () async {
      final gate = Completer<List<Notice>>();
      NoticeService.loader = (_) => gate.future;
      final check = NoticeService.refreshUnread(force: true);
      await NoticeService.markSeen(feed);
      gate.complete([_notice('d', DateTime(2026, 12, 25))]);
      await check;
      expect(NoticeService.hasUnread.value, isFalse);
    });

    test('읽기에 실패하면 값을 그대로 두고 다음에 다시 읽는다', () async {
      var reads = 0;
      NoticeService.loader = (_) async {
        reads++;
        throw StateError('offline');
      };
      final t0 = DateTime(2026, 12, 19, 10);
      await NoticeService.refreshUnread(now: t0);
      expect(NoticeService.hasUnread.value, isFalse);
      await NoticeService.refreshUnread(now: t0.add(const Duration(minutes: 1)));
      expect(reads, 2);
    });
  });

  group('NoticeBellIcon', () {
    testWidgets('몸통과 추가 이어져 있고 안쪽은 비어 있다', (tester) async {
      final d = await _renderBell(tester, unread: false);
      final ink = AppColors.textPrimary.toARGB32();
      expect(_argbAt(d, 12, 4), ink, reason: '머리 꼭대기 선');
      expect(_argbAt(d, 12, 17.8), ink, reason: '아랫단 선');
      expect(_argbAt(d, 12, 20.8), ink, reason: '추 바닥');
      expect(_argbAt(d, 9, 18.6), ink, reason: '추가 아랫단에 닿는 자리');
      expect(_argbAt(d, 12, 11), 0, reason: '몸통 안쪽');
      expect(_argbAt(d, 18.5, 2.5), 0, reason: '점이 없을 때 오른쪽 위');
    });

    testWidgets('새 공지가 있으면 오른쪽 위에 빨간 점을 찍는다', (tester) async {
      final d = await _renderBell(tester, unread: true);
      expect(
        _argbAt(d, NoticeBellPainter.dotCenter.dx, NoticeBellPainter.dotCenter.dy),
        AppColors.noticeUnread.toARGB32(),
      );
      // 점 둘레 한 겹은 바탕색으로 비운다.
      // 테두리 가장자리(번짐)를 피해 점에서 4.6 떨어진 대각선 자리를 읽는다.
      expect(_argbAt(d, 15.25, 8.75), AppColors.bgApp.toARGB32());
    });
  });
}
