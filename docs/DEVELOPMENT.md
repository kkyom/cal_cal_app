# 먹든말든 개발 가이드

앱 소개는 [README](../README.md)를 참고하세요. 이 문서는 개발·배포 환경 설정을 다룹니다.

> 광고(AdMob)는 현재 비활성화되어 있습니다. 되살리려면 `pubspec.yaml`의 `google_mobile_ads`, `lib/main.dart`, `lib/ad_banner_widget.dart`의 주석을 해제합니다.
> 인앱결제(구독)는 앱 코드에 켜져 있습니다. 결제를 검증하는 서버 함수는 아직 운영에 배포하지 않았고, 구독을 출시할 때 배포합니다.

## 기술 스택

| 영역 | 사용 기술 |
|---|---|
| 앱 | Flutter (Dart ^3.11), iOS / Android |
| 인증 | Firebase Auth (Google, Apple, Kakao → Custom Token) |
| 데이터 | Cloud Firestore, Firebase App Check |
| 서버 | Cloud Functions for Firebase (Node.js 22) |
| 외부 API | 공공데이터포털 식품영양성분DB, Google Gemini, App Store Server API |
| 알림 | Firebase Cloud Messaging, flutter_local_notifications |

## 프로젝트 구조

```
lib/                  # Flutter 앱 소스
  main.dart           # 진입점 (Firebase/App Check/Kakao SDK 초기화)
  *_screen.dart       # 화면
  *_service.dart      # Auth, Firestore, 알림, 구독 등 서비스 계층
functions/            # Cloud Functions
  index.js            # 함수 정의 (아래 표 참고)
  food-search.js      # 음식 검색 로직(firebase 없이 불러올 수 있음)
  test/               # node:test 단위 테스트, 음식 검색 평가 세트
  certs/              # Apple 루트 인증서(공개 인증서)
docs/                 # 개인정보처리방침, 이용약관, 운영 로그
firestore.rules       # Firestore 보안 규칙
```

### Cloud Functions

| 함수 | 역할 |
|---|---|
| `searchFood` | 음식 검색. 식약처 식품영양성분DB 전체를 함수에 번들해 메모리에서 찾음 |
| `parseNutritionLabel` | Gemini로 영양성분표 이미지 인식 |
| `kakaoSignIn` | 카카오 토큰 검증 후 Firebase Custom Token 발급 |
| `registerAppleRefreshToken` | Apple 로그인 refresh token 저장 (탈퇴 시 revoke용) |
| `updateNickname` | 닉네임 중복 확인 및 변경 |
| `deleteAccount` | 회원 탈퇴 (데이터 삭제 + Apple 토큰 revoke) |
| `sendDailyReminderPush` | 매일 12:30·18:30(KST) 식사 기록 리마인더 푸시. 그 끼니 칸이 빈 사용자에게만 보낸다 |
| `updatePopularFoods` | 매일 04:00(KST) 최근 30일 식사 기록을 세어 "많이 기록한 음식" 뱃지를 붙일 식품코드 목록 갱신 (운영 배포 전) |
| `getOrCreateAppAccountToken` / `verifyPurchase` / `appStoreServerNotifications` | 인앱결제 구독 검증 (운영 배포 전) |

## 개발 환경 설정

비밀값과 Firebase 설정 파일은 저장소에 포함되어 있지 않습니다. 아래 파일을 직접 준비해야 합니다.

### 1. Firebase 설정 파일

[FlutterFire CLI](https://firebase.google.com/docs/flutter/setup)로 생성합니다.

```bash
flutterfire configure --project=cal-cal-app
```

생성되는 파일 (모두 `.gitignore` 대상):

- `lib/firebase_options.dart`
- `ios/Runner/GoogleService-Info.plist`
- `android/app/google-services.json`

### 2. Cloud Functions 환경 변수

```bash
cp functions/.env.example functions/.env
```

`functions/.env`에 값을 채웁니다.

| 변수 | 설명 |
|---|---|
| `FOOD_API_KEY` | 공공데이터포털 식품영양성분DB 인증키 (Encoding 키). 함수 실행에는 쓰지 않고, 음식 데이터를 다시 내려받을 때만 필요 |
| `GEMINI_API_KEY` | Google AI Studio API 키 |

App Store 구독 검증 환경은 따로 정하지 않습니다. 함수가 거래를 운영에서 먼저 찾고, 없으면 Sandbox에서 찾습니다. 그래서 심사자·TestFlight 결제와 실제 결제를 모두 받습니다. 운영 검증에는 `functions/app-store.js`의 `APP_STORE_APP_APPLE_ID`(App Store Connect의 앱 Apple ID)가 필요합니다.

### 3. Secret Manager

`.p8` 비밀키 등은 `.env`가 아닌 Secret Manager로 관리합니다.

```bash
firebase functions:secrets:set APPLE_SIGNIN_KEY_ID
firebase functions:secrets:set APPLE_SIGNIN_PRIVATE_KEY
firebase functions:secrets:set APP_STORE_ISSUER_ID
firebase functions:secrets:set APP_STORE_KEY_ID
firebase functions:secrets:set APP_STORE_PRIVATE_KEY
```

### 4. Kakao

Kakao 네이티브 앱 키는 앱에 포함되는 공개 키이며 아래 세 곳의 값이 일치해야 합니다.

- `lib/main.dart`의 `_kakaoNativeAppKey`
- `ios/Runner/Info.plist`의 URL scheme `kakao{키}`
- `android/app/src/main/AndroidManifest.xml`의 scheme `kakao{키}`

Kakao Developers 콘솔 **[앱] → [플랫폼 키] → [네이티브 앱 키]**에 iOS 번들 ID와 Android 패키지명/키 해시를 등록해야 로그인이 동작합니다.

### 5. App Check (디버그 빌드만)

`searchFood`, `kakaoSignIn`, `analyzeFoodPhoto`, `parseNutritionLabel`은 App Check를 통과한 앱의 요청만 받습니다. 릴리즈 빌드는 기기 증명(App Attest)으로 자동 통과하므로 할 일이 없습니다. 디버그 빌드와 시뮬레이터는 디버그 토큰을 등록해야 음식 검색, 카카오 로그인, 사진 인식이 됩니다.

1. Xcode의 **Product > Scheme > Edit Scheme > Run > Arguments**에 `-FIRDebugEnabled`를 넣고 실행합니다.
2. 콘솔 로그의 `App Check debug token: '...'`에서 토큰을 복사합니다.
3. Firebase 콘솔의 **App Check > 앱** 탭에서 앱의 점 세 개 메뉴 > **디버그 토큰 관리**에 등록합니다.

앱을 지웠다 다시 설치하면 토큰이 바뀌어 다시 등록해야 합니다. 토큰이 있으면 우리 앱이 아니어도 통과하므로 커밋하거나 남에게 보내지 않습니다.

## 실행

```bash
flutter pub get
cd ios && pod install && cd ..
flutter run
```

### Cloud Functions 배포

```bash
cd functions && npm install && cd ..
firebase deploy --only functions:searchFood   # 바꾼 함수 이름만 적는다. 여럿이면 쉼표로 잇는다(functions:a,functions:b)
firebase deploy --only firestore:rules,firestore:indexes
```

`--only functions`로 전체를 배포하지 않습니다. 아직 운영에 올리지 않은 함수
(식사 기록 리마인더 푸시, 구독 검증)까지 함께 올라갑니다. 운영에 있는 함수는
`firebase functions:list`로 확인합니다.

식사 기록 리마인더 푸시는 배포하지 않고도 계정 하나의 기기에 시험으로 보낼 수
있습니다. `--apply`를 빼면 보내지 않고 확인만 합니다.

```bash
node tool/meal_reminder/send-test.js --email <이메일> --slot lunch   # 저녁은 dinner
```

`functions/data/foods.bin.gz`(음식 데이터)가 함수와 함께 배포됩니다. 이 파일이
없거나 깨져 있으면 음식 검색이 전부 `unavailable` 오류를 내므로, 함수 배포 전에
`tool/food_dataset/check.js`가 자동으로 돌아 파일을 점검합니다(CI에서도 같은 점검).
이 파일을 Git LFS로 옮기면 포인터 파일이 배포되어 같은 장애가 납니다.

### 음식 데이터 갱신

식약처 DB에 새로 등록된 식품은 데이터를 다시 받아 배포해야 검색됩니다.

```bash
# 저장소 루트에서. API를 약 3,500회 호출한다(일일 한도 10,000회).
FOOD_API_KEY=... node tool/food_dataset/dump.js
firebase deploy --only functions:searchFood
```

- 중간에 끊기면 같은 명령으로 이어받습니다. 단, 처음 받기 시작한 지 하루가
  지나면 이어받지 않습니다(그사이 바뀐 원본과 섞이지 않게).
- 받은 원본은 `tool/food_dataset/.cache/`(git 제외)에 남습니다. 응답에 넣을
  필드를 바꿀 때는 `dump.js`의 `OUTPUT_FIELDS`를 고치고 `--build-only`로
  파일만 다시 만들면 됩니다.
- 전체 건수가 달라졌거나 중복 행이 나오면 스크립트가 멈추고 배포용 파일을
  건드리지 않습니다. 캐시 폴더를 지우고 처음부터 받습니다.
- 파일을 만들 때 손보는 것은 두 가지뿐입니다: 제조사가 "테스트"인 시험 행 제외,
  수치의 천 단위 쉼표 제거("1,056.000g" → "1056.000g"). 나머지 값은 원본 그대로입니다.
- 파일에는 검색용으로 정규화한 이름도 미리 계산해 넣습니다(인스턴스가 뜰 때
  걸리는 시간을 줄이려고). `functions/food-dataset.js`의 `stripForMatch`나 파일
  형식을 고치면 `--build-only`로 파일을 다시 만들어 함께 커밋합니다. 빠뜨리면
  배포 전 점검이 실패합니다. `--build-only`는 캐시 폴더의 원본으로 만들기
  때문에, 캐시가 없는 PC에서는 처음부터 다시 받아야 합니다.
- 이름에 든 한자는 정규화할 때 한글 읽기로 바꿉니다("辛당동" → "신당동"으로
  검색됨). 읽기 표는 `functions/hanja-readings.js`이고, 표에 없는 한자는
  지워집니다. 이 표도 정규화의 일부라 고치면 `--build-only`로 다시 만듭니다.
  표시 이름에서는 "신(辛)라면"처럼 괄호 안에 단 한자만 지웁니다.
- 원재료 행은 1개 무게(식품중량)가 비어 있어, 흔한 원재료의 1개 무게를
  `functions/raw-food-unit-weights.js`에 식품코드로 적어 두고 검색 결과에
  채웁니다. 새 데이터에서 코드가 바뀌거나 사라지면 배포 전 점검이 실패하니,
  점검 메시지대로 표의 코드와 이름을 고칩니다.

## 커밋 메시지

커밋 메시지는 Conventional Commits 형식으로 씁니다. 자세한 규칙은 [COMMIT_CONVENTION.md](COMMIT_CONVENTION.md)를 참고하세요.

## 브랜치·PR

브랜치와 PR은 주제 하나에 하나씩 만들고 merge commit으로 병합합니다. 자세한 규칙은 [BRANCH_PR_RULES.md](BRANCH_PR_RULES.md)를 참고하세요.

## 보안 메모

- API 키·비밀키는 절대 커밋하지 않습니다. `.env*`, `*.p8`, `*.p12`, `*.jks`, Firebase 설정 파일은 `.gitignore`로 차단되어 있습니다.
- 클라이언트는 외부 API 키를 갖지 않으며, 모든 외부 API 호출은 Cloud Functions를 거칩니다.
- Firestore 규칙상 사용자는 본인 데이터만 접근할 수 있고, 구독 상태·스캔 한도·닉네임 인덱스는 서버(Admin SDK)만 쓸 수 있습니다.
- Admin SDK는 Firestore 규칙을 거치지 않습니다. `users/{uid}` 문서는 규칙이 막은 필드(`appAccountToken`)를 빼면 앱이 마음대로 쓸 수 있으므로, 함수가 그런 값을 근거로 다른 문서를 지우거나 바꾸면 안 됩니다. 닉네임 예약은 예약 문서의 `uid`로 주인을 확인합니다(`functions/nickname.js`).
- 카카오 로그인은 토큰을 발급한 앱이 우리 앱(`KAKAO_APP_ID`)인지 확인합니다. 카카오 디벨로퍼스에서 앱을 새로 만들어 옮기면 이 값도 바꿔야 합니다.
- 카카오 이메일은 유효하고 인증된 것만 Firebase 계정에 넣습니다. 인증하지 않은 이메일은 그 주소의 진짜 주인이 Google로 로그인할 때 남의 계정으로 이어질 수 있습니다. 예전에 넣은 이메일은 카카오로 로그인할 때마다 다시 견줘, 인증된 이메일이 아니면 지웁니다(`functions/kakao-user.js`).
- 로그인 전에도 부를 수 있는 `searchFood`와 `kakaoSignIn`은 `maxInstances`로 동시 처리 수를 묶어 요금이 치솟지 않게 하고, App Check로 우리 앱의 요청만 받습니다. 검색이나 로그인에 429가 보이면 `functions/index.js`의 상한을 올립니다.
