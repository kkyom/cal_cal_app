# 공지사항 올리기

홈 머리줄 벨에서 여는 공지사항의 글은 `notices.json`에 쓰고 `upload.js`로 Firestore `notices` 컬렉션에 올린다. 앱 업데이트 없이 바로 보인다.

## 글 쓰기

`notices.json`은 글의 배열이다. 순서는 상관없고, 앱은 `publishedAt`이 새로운 순으로 보여 준다.

```json
[
  {
    "id": "2026-12-19-meal-icons",
    "publishedAt": "2026-12-19T09:00:00+09:00",
    "visible": true,
    "title": "식사 아이콘이 새로워졌어요",
    "body": "홈 식단 기록의 아이콘을 더 크고 또렷하게 바꿨어요.",
    "linkLabel": "구독 살펴보기",
    "link": "app:paywall"
  }
]
```

| 칸 | 내용 |
| --- | --- |
| `id` | 문서 id. 영어 소문자·숫자·하이픈 3~60자. 한 번 올린 뒤에는 바꾸지 않는다(바꾸면 새 글이 된다) |
| `publishedAt` | 게시 시각. 시간대를 붙인다(`+09:00`). 목록 순서와 벨의 새 공지 점이 이 값을 본다 |
| `visible` | `false`면 앱에 보이지 않는다. 미리 써 둔 글이나 내릴 글에 쓴다. 미리 써 둔 글을 `true`로 바꿀 때는 `publishedAt`도 올리는 시각으로 고친다 |
| `title` | 제목, 40자까지 |
| `body` | 본문, 1000자까지. 3줄을 넘으면 앱이 '더 보기'로 접는다 |
| `linkLabel`, `link` | 글 아래 글자 버튼(선택). 둘 다 쓰거나 둘 다 뺀다. `link`는 `https://` 주소이거나 `app:paywall`(구독 화면), `app:terms`(이용약관), `app:privacy`(개인정보 처리방침) |

말투는 해요체 안내문이다. 문구 규칙은 [docs/DESIGN_RULES.md](../../docs/DESIGN_RULES.md) 8절을 따른다("AI"를 쓰지 않는다, 보조용언은 붙여 쓴다).

## 올리기

```sh
firebase login                           # 처음 한 번(이미 했으면 건너뛴다)
(cd functions && npm ci)                # 패키지가 없을 때
node tool/notices/upload.js             # 검사하고 바뀔 글만 보여 준다
node tool/notices/upload.js --apply     # 실제로 올린다
```

- 인증은 `firebase login`으로 로그인한 계정을 쓴다. 그 계정이 프로젝트에 가진 권한 그대로 쓰고, 보안 규칙은 건너뛴다. `GOOGLE_APPLICATION_CREDENTIALS`나 gcloud 기본 자격 증명이 있으면 그것이 먼저다.
- 파일에서 뺀 글은 서버에서 지워지지 않는다. 내리려면 파일에 둔 채 `visible`을 `false`로 바꿔 올린다.
- 보이는 글의 `publishedAt`은 서로 달라야 하고, 지금보다 뒤일 수 없다(예약 게시는 없다). 앱은 마지막으로 본 글의 시각보다 뒤인 글만 새 공지로 알리기 때문이다.
- 이미 본 글의 `publishedAt`을 뒤로 옮기면 그 글이 다시 새 공지로 알려진다. 오타를 고칠 때는 `publishedAt`을 그대로 둔다.
- 앱 안 화면 이름(`app:…`)을 늘릴 때는 `lib/notice.dart`의 `NoticeAppTarget`과 `notices-lib.js`의 `APP_TARGETS`를 같이 고친다. 옛 앱은 모르는 이름의 버튼을 숨긴다.
