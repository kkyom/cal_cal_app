/**
 * 식약처 DB의 제조사명(MAKER_NM)이 사람들이 아는 브랜드명과 다를 때 쓰는 목록.
 * 정리 로직은 food-search.js에 있고, 여기에는 규칙과 예외 테이블만 둔다.
 */

/**
 * 법인 표기 잡음 제거용 접미/접두 패턴.
 * 예: "(주)오뚜기" → "오뚜기", "농심주식회사" → "농심"
 */
const CORPORATE_MARKERS = [
  /\(주\)/g,
  /㈜/g,
  /\(유\)/g,
  /주식회사/g,
  /유한회사/g,
  /유한책임회사/g,
  /합자회사/g,
  /합명회사/g,
  /영농조합법인/g,
  /협동조합/g,
  /co\.?,?\s*ltd\.?/gi,
  /corp\.?/gi,
  /inc\.?/gi,
];

/**
 * 상품 이름에 든 상표로 브랜드를 정하는 표.
 *
 * 가공식품 행의 제조사 칸에는 위탁 생산한 공장 이름이 적힌 경우가 많다
 * ("오양 찐만두"의 제조사는 "(주)사조오양 임실공장"). 공장 이름은 숨기므로
 * (FACTORY_SUFFIX_MARKERS) 그런 행은 브랜드가 빈다. 상품 이름에 상표가
 * 있으면 이 표로 브랜드를 채운다.
 *
 * 줄의 모양: { keyword, brand, override?, scope?, except?, where?, basis? }
 * - override가 없는 줄(채우는 줄)은 제조사로 브랜드를 정하지 못한 가공식품
 *   (식품코드 P) 행에만 쓴다. 이미 브랜드가 보이는 행은 바꾸지 않는다.
 *   원재료와 음식 행에는 쓰지 않는다("종가"가 원재료 "도토리, 가루,
 *   종가시도토리"에 걸린다).
 * - override: true인 줄(덮어쓰는 줄)은 제조사보다 먼저 본다. 제조사 칸의
 *   이름이 보여도 이 브랜드로 덮어쓰고, 식품코드도 가리지 않는다. 위탁 회사
 *   이름이 브랜드처럼 보이는 행("더단백드링크 초코"의 "자연과사람들")을 상표
 *   회사로 맞출 때 쓴다. 사람들은 만든 공장이 아니라 상표 회사로 상품을
 *   알아본다. **이미 보이던 브랜드가 바뀌므로**, 넣기 전에 바뀌는 행을 모두
 *   뽑아 한 줄씩 확인한다.
 * - keyword는 이름의 낱말 첫머리에서 시작해야 걸린다. 낱말은 한글·영문·숫자가
 *   아닌 글자(공백, 괄호, 쉼표 등)로 나눈다. "오양"은 "오양 찐만두"와
 *   "오양맛살"에 걸리고 "카카오양갱"에는 걸리지 않는다. 대소문자는 가리지
 *   않는다.
 * - 이름에서 낱말이 갈리는 자리는 keyword에도 띄어 적은 자리여야 한다.
 *   "오양"은 "오!양파 뻥이요"에 걸리지 않는다. 띄어 쓴 이름과 붙여 쓴 이름이
 *   둘 다 있으면 띄어 적는다. "The 미식"은 "The미식"과 "THE 미식"에 다 걸린다.
 *   붙여 적은 "The미식"은 "THE 미식"에 걸리지 않는다.
 * - scope: 'drinks'인 줄은 국내에서 만든 음료에만 쓴다. 두 가지를 본다.
 *   - 식품코드가 음료류(P109)나 유가공품(P119)이어야 한다. 음료 상표는 빵,
 *     과자, 아이스크림 협업 상품에 많이 붙는다("연세우유 마롱생크림빵",
 *     "비타500 젤리"). 그런 행은 만든 회사 이름이 맞으므로 덮지 않는다.
 *   - 제조사 칸이 해외 회사(한글이 없는 이름)면 쓰지 않는다. 수입 상품은
 *     국내 상표 회사가 만들지도 팔지도 않았다("조지아 고호비 카페오레"의
 *     "HOKKAIDOCOCACOLABOTTLINGCO.,LTD").
 *   한 상표를 음료에서는 덮고 다른 식품에서는 빈칸만 채우려면 덮어쓰는 줄
 *   (scope: 'drinks')과 채우는 줄을 따로 적는다("상하목장").
 * - except: [...]에 적은 말이 이름에 걸리면 그 줄을 쓰지 않는다. 그 줄의
 *   where와 상관없이 낱말 첫머리에서 찾고, 낱말을 넘지 않는다. 같은 글자로
 *   시작하는 다른 상품을 뺄 때 쓴다("조지아"는 조지아산 주스
 *   "조지아스내추럴석류주스"에 걸린다). 빼려는 상품만 걸리게 길게 적는다.
 *   "조지아스"라고만 적으면 붙여 쓴 "조지아스위트아메리카노"까지 빠진다.
 * - where로 걸리는 자리를 바꾼다.
 *   - where: 'leading'은 이름이 이 상표로 시작할 때만 걸린다. 다른 회사가
 *     이름 중간에 쓰는 말일 때 쓴다("더단백 크런치바"에는 걸리고 "tft 더단백
 *     파우더"에는 걸리지 않는다).
 *   - where: 'anywhere'는 이름 어디에 있어도 걸린다(낱말 첫머리를 보지
 *     않는다). 우연한 일치가 많아 정해 둔 줄에만 쓴다: 채우는 줄이 생기기
 *     전부터 있던 "닥터유"와, 이름 끝에 붙여 쓰는 "득템"("라면득템"). 새
 *     줄에는 쓰지 않는다(check.js가 막는다).
 *
 * 줄을 더하는 기준(틀린 브랜드를 보여 주느니 비워 둔다):
 * - 브랜드는 데이터 안의 근거로만 정한다. 그 키워드가 든 행의 제조사 칸이
 *   한 회사(그 회사의 공장 포함)로 모일 때만 넣고, 기억으로만 아는 브랜드는
 *   넣지 않는다. 회사가 여럿으로 갈리는 말("해태")과 일반 낱말("큰컵",
 *   "덴마크")은 넣지 않는다. 다른 이름의 첫머리에 걸리는 말도 넣지 않는다
 *   ("남양"은 "남양주 쫄 떡볶이"에 걸린다).
 * - 덮어쓰는 줄은 제조사 칸이 위탁 회사 여럿으로 갈려도 넣는다(그래서 덮는
 *   것이다). 다만 그 상표의 행 가운데 제조사 칸에 상표 회사가 적힌 행이
 *   있어야 한다. 상표 회사가 식품 종류마다 다르면 맞는 종류로 범위를 가둔다
 *   ("델몬트"는 음료에서만 롯데칠성음료다).
 * - 데이터에 근거가 없는 브랜드는 사용자가 확인한 것만 넣고 basis: 'user'로
 *   적는다. 가공식품 행의 제조사 칸에 나오지 않는 이름이 그렇다: 회사가
 *   아니라 상표 이름을 보이기로 한 것("랩노쉬", 편의점 상표 "유어스",
 *   "스타벅스"는 매장 음식 행의 제조사 칸에만 나온다), 위탁 회사 행만 있는
 *   상표("얼티브"는 씨제이제일제당). check.js는 이 표시가 없는 줄에만 데이터
 *   근거를 요구한다. 이 표시가 붙은 줄의 목록은 단위 테스트가 고정한다.
 * - brand는 그 회사의 다른 행이 지금 보이는 이름 그대로 적는다("해태제과"가
 *   아니라 "해태제과식품"). 같은 회사가 행마다 다른 이름으로 보이지 않게
 *   하려는 것이다.
 * - 구체적인 하위 상표를 위에, 넓은 상표를 아래에 둔다(먼저 맞은 줄을 쓴다).
 * - 줄을 더하거나 고친 뒤 tool/food_dataset/check.js를 돌린다. 키워드 길이,
 *   앞 줄에 가려지는 줄, 쓰이지 않는 줄, 그 상표의 행 어디에도 제조사로 적혀
 *   있지 않은 브랜드 이름을 잡는다.
 */
const BRAND_KEYWORDS = [
  // 제조사 칸에 위탁 회사 이름("한국에스비식품")이 보이는 행도 오리온으로 맞춘다.
  { keyword: '닥터유', brand: '오리온', override: true, where: 'anywhere' },
  // 빙그레의 단백질 상표다(음료, 크런치바, 팝칩). 위탁 회사 이름
  // ("자연과사람들", "삼아인터내셔날")이 보이던 행도 빙그레로 맞춘다. 다른
  // 회사가 이름 중간에 쓰는 말이라("tft 더단백 파우더") 이름 첫머리만 본다.
  { keyword: '더단백', brand: '빙그레', override: true, where: 'leading' },

  // 사용자가 정한 브랜드(2026-12-21). 식품 종류를 가리지 않고 덮는다.
  // 편의점 자체 상표(GS25 유어스, CU HEYROO와 delaffe, 세븐일레븐 7-SELECT).
  // 만든 회사가 상품마다 다르고("유어스 틈새라면"은 팔도, "HEYROO커피우유"는
  // 매일유업) 사람들은 편의점 상표로 찾는다. 이름에 다른
  // 상표가 같이 있어도("youus 자연은 토마토") 편의점 상표가 먼저다. 보이는
  // 이름은 데이터에 더 많이 적힌 꼴로 맞췄다.
  { keyword: 'youus', brand: '유어스', override: true, basis: 'user' },
  { keyword: '유어스', brand: '유어스', override: true, basis: 'user' },
  { keyword: 'heyroo', brand: 'HEYROO', override: true, basis: 'user' },
  { keyword: '헤이루', brand: 'HEYROO', override: true, basis: 'user' },
  { keyword: 'delaffe', brand: 'delaffe', override: true, basis: 'user' },
  { keyword: '델라페', brand: 'delaffe', override: true, basis: 'user' },
  { keyword: '7-SELECT', brand: '7-SELECT', override: true, basis: 'user' },
  { keyword: '세븐셀렉트', brand: '7-SELECT', override: true, basis: 'user' },
  // CU는 2025년에 자체 상표 이름을 HEYROO에서 PBICK으로 바꿨다. 이름에 적힌
  // 상표대로 보인다.
  { keyword: 'PBICK', brand: 'PBICK', override: true, basis: 'user' },
  { keyword: '피빅', brand: 'PBICK', override: true, basis: 'user' },
  // 마트 자체 상표(2026-12-23). 이마트 노브랜드와 피코크, 롯데마트
  // 온리프라이스, 코스트코 커클랜드. 편의점 상표와 같은 이유다. 커클랜드는
  // 거의 수입 상품이고 제조사 칸에 해외 공장 이름이 적혀 있다.
  { keyword: '노브랜드', brand: '노브랜드', override: true, basis: 'user' },
  { keyword: 'no brand', brand: '노브랜드', override: true, basis: 'user' },
  { keyword: '피코크', brand: '피코크', override: true, basis: 'user' },
  { keyword: '온리프라이스', brand: '온리프라이스', override: true, basis: 'user' },
  { keyword: 'only price', brand: '온리프라이스', override: true, basis: 'user' },
  { keyword: '커클랜드', brand: '커클랜드', override: true, basis: 'user' },
  { keyword: 'kirkland', brand: '커클랜드', override: true, basis: 'user' },
  // 회사(이그니스)가 아니라 상표 이름으로 보인다. "닥터랩노쉬"는 그 상표의
  // 구미 상품이다.
  { keyword: '랩노쉬', brand: '랩노쉬', override: true, basis: 'user' },
  { keyword: '닥터랩노쉬', brand: '랩노쉬', override: true, basis: 'user' },
  // 캔과 병은 동서식품, 컵은 서울우유, 가루 커피는 네슬레가 만든다. 회사로
  // 가르지 않고 상표 이름으로 보인다.
  { keyword: '스타벅스', brand: '스타벅스', override: true, basis: 'user' },
  { keyword: 'starbucks', brand: '스타벅스', override: true, basis: 'user' },
  // 씨제이제일제당의 식물성 음료 상표다. 데이터에는 위탁 회사 행만 있다.
  { keyword: '얼티브', brand: '씨제이제일제당', override: true, basis: 'user' },
  { keyword: 'altive', brand: '씨제이제일제당', override: true, basis: 'user' },
  // 음료와 과자, 분말을 모두 그 회사로 맞춘다. "셀렉스티알 씬"은 수입 주류다.
  { keyword: '셀렉스', brand: '매일유업', override: true, except: ['셀렉스티알'] },
  { keyword: '하이뮨', brand: '일동후디스', override: true },

  // 편의점에서 사는 음료(RTD). 같은 음료가 공장과 위탁 회사마다 따로 등록돼
  // 제조사 칸에 "해태에이치티비", "자연과사람들", "튤립인터내셔널" 같은 위탁
  // 회사 이름이 적혀 있다. 상표 회사로 맞춘다. 음료와 유가공품 행만 덮는다.
  // 코카콜라음료
  // "조지아스 내추럴"은 조지아산 주스다. "조지아 블렌드"는 다른 회사
  // ("에이엠씨")의 커피 가루이고 코카콜라음료 상품이라는 근거가 없다.
  {
    keyword: '조지아',
    brand: '코카콜라음료',
    override: true,
    scope: 'drinks',
    except: ['조지아스 내추럴', '조지아 블렌드'],
  },
  { keyword: '미닛메이드', brand: '코카콜라음료', override: true, scope: 'drinks' },
  { keyword: '환타', brand: '코카콜라음료', override: true, scope: 'drinks' },
  { keyword: '스프라이트', brand: '코카콜라음료', override: true, scope: 'drinks' },
  { keyword: '킨 사이다', brand: '코카콜라음료', override: true, scope: 'drinks' },
  { keyword: '파워에이드', brand: '코카콜라음료', override: true, scope: 'drinks' },
  { keyword: '토레타', brand: '코카콜라음료', override: true, scope: 'drinks' },
  { keyword: '씨그램', brand: '코카콜라음료', override: true, scope: 'drinks' },
  { keyword: '슈웹스', brand: '코카콜라음료', override: true, scope: 'drinks' },
  // 상표 주인은 아니지만 국내에서 만들어 파는 회사다(데이터에 그 이름으로 있다).
  { keyword: '몬스터 에너지', brand: '코카콜라음료', override: true, scope: 'drinks' },
  // 롯데칠성음료
  { keyword: '칸타타', brand: '롯데칠성음료', override: true, scope: 'drinks' },
  { keyword: '레쓰비', brand: '롯데칠성음료', override: true, scope: 'drinks' },
  { keyword: '쌕쌕', brand: '롯데칠성음료', override: true, scope: 'drinks' },
  { keyword: '델몬트', brand: '롯데칠성음료', override: true, scope: 'drinks' },
  // 동아오츠카
  { keyword: '데미소다', brand: '동아오츠카', override: true, scope: 'drinks' },
  { keyword: '나랑드', brand: '동아오츠카', override: true, scope: 'drinks' },
  // 웅진식품
  { keyword: '자연은', brand: '웅진식품', override: true, scope: 'drinks' },
  { keyword: '아침햇살', brand: '웅진식품', override: true, scope: 'drinks' },
  { keyword: '초록매실', brand: '웅진식품', override: true, scope: 'drinks' },
  // "하늘보리"는 제조사 칸에 웅진식품이 적힌 행이 없다(사용자 확인).
  {
    keyword: '하늘보리',
    brand: '웅진식품',
    override: true,
    scope: 'drinks',
    basis: 'user',
  },
  // 광동제약
  { keyword: '비타500', brand: '광동제약', override: true, scope: 'drinks' },
  // 썬키스트 음료의 상표 사용권은 2024년에 해태에이치티비에서 광동제약으로
  // 넘어갔다. 지금 상표 회사인 광동제약으로 맞춘다(사용자 결정, 2026-12-23).
  // 제조사 칸에 해태에이치티비가 적힌 옛 행도 광동제약으로 보인다. 음료가
  // 아닌 썬키스트(사탕, 젤리)는 덮지 않고 제조사 칸대로 둔다.
  {
    keyword: '썬키스트',
    brand: '광동제약',
    override: true,
    scope: 'drinks',
    basis: 'user',
  },
  // 남양유업
  { keyword: '테이크핏', brand: '남양유업', override: true, scope: 'drinks' },
  { keyword: '초코에몽', brand: '남양유업', override: true, scope: 'drinks' },
  { keyword: '프렌치카페', brand: '남양유업', override: true, scope: 'drinks' },
  // 매일유업. "셀렉스"는 위에 있다(식품 종류를 가리지 않는다).
  { keyword: '매일두유', brand: '매일유업', override: true, scope: 'drinks' },
  { keyword: '상하목장', brand: '매일유업', override: true, scope: 'drinks' },
  { keyword: '바리스타룰스', brand: '매일유업', override: true, scope: 'drinks' },
  { keyword: '마이카페라떼', brand: '매일유업', override: true, scope: 'drinks' },
  // 빙그레
  { keyword: '따옴', brand: '빙그레', override: true, scope: 'drinks' },
  // 해태에이치티비. "썬키스트"는 광동제약 줄에 있다.
  { keyword: '과일촌', brand: '해태에이치티비', override: true, scope: 'drinks' },
  // 띄어 적지 않는다. "갈아만든 배"는 다른 회사도 쓰는 말이다(꽃샘식품
  // "갈아만든 배", "갈아만든 배도라지").
  { keyword: '갈아만든배', brand: '해태에이치티비', override: true, scope: 'drinks' },
  // 정식품, 삼육식품
  { keyword: '베지밀', brand: '정식품', override: true, scope: 'drinks' },
  { keyword: '삼육두유', brand: '삼육식품', override: true, scope: 'drinks' },

  // CU의 초저가 상품이다. 2021년에 "HEYROO 득템"으로 나와 HEYROO로 보인다
  // (사용자 결정, 2026-12-23). 이름에 상표가 없는 행은 PBICK으로 바뀐 뒤의
  // 상품이어도 HEYROO로 보인다. "라면득템", "김득템"처럼 이름 끝에 붙여 써서
  // 이름 어디에 있어도 걸리게 한다. 가장 넓게 걸리는 줄이라 덮어쓰는 줄의
  // 맨 아래에 둔다. 이름에 다른 상표("PBICK")가 적힌 행은 위 줄이 먼저
  // 잡는다.
  { keyword: '득템', brand: 'HEYROO', override: true, where: 'anywhere', basis: 'user' },

  // 하림: "The미식"·"푸디버디"는 하림산업 공장에서 만든다.
  { keyword: 'The 미식', brand: '하림' },
  { keyword: '푸디버디', brand: '하림' },
  { keyword: '하림', brand: '하림' },

  // 대상, 대상웰라이프
  { keyword: '뉴케어', brand: '대상웰라이프' },
  { keyword: '이엔솔브', brand: '대상웰라이프' },
  { keyword: '청정원', brand: '대상' },
  // "종가육수"(한울바이오)처럼 다른 회사도 쓰는 말이다. 덮어쓰는 줄로
  // 바꾸면 안 된다.
  { keyword: '종가', brand: '대상' },

  // 매일유업. 음료 행은 위의 덮어쓰는 줄이 먼저 정한다("셀렉스"와
  // "바리스타룰스"는 거기에만 있다).
  { keyword: '상하치즈', brand: '매일유업' },
  { keyword: '상하목장', brand: '매일유업' },
  { keyword: '메디웰', brand: '매일유업' },
  { keyword: '앱솔루트', brand: '매일유업' },
  { keyword: '썬업', brand: '매일유업' },
  { keyword: '매일두유', brand: '매일유업' },
  { keyword: '매일우유', brand: '매일유업' },
  { keyword: '아몬드 브리즈', brand: '매일유업' },

  // 남양유업: "남양"은 "남양주"에 걸려서 상품 이름으로 적는다.
  // "프렌치카페"는 음료뿐이라 위의 덮어쓰는 줄에만 있다.
  { keyword: '불가리스', brand: '남양유업' },
  { keyword: '맛있는 두유GT', brand: '남양유업' },

  // 빙그레. "더단백"은 위의 덮어쓰는 줄에 있다.
  { keyword: '요플레', brand: '빙그레' },
  { keyword: '아카페라', brand: '빙그레' },

  // 해태: 회사가 셋(해태제과식품, 해태가루비, 해태아이스크림)이라 "해태"는
  // 적지 않고 상품 이름으로 적는다.
  { keyword: '자유시간', brand: '해태제과식품' },
  { keyword: '고향만두', brand: '해태제과식품' },
  { keyword: '생생감자칩', brand: '해태가루비' },

  // 롯데웰푸드
  { keyword: '파스퇴르', brand: '롯데웰푸드' },
  { keyword: '빵빠레', brand: '롯데웰푸드' },

  // 동원F&B
  { keyword: '소와나무', brand: '동원F&B' },
  { keyword: '바른어묵', brand: '동원F&B' },

  // 그 밖의 회사
  { keyword: '서울우유', brand: '서울우유' },
  { keyword: '오양', brand: '사조오양' },
  { keyword: '오뚜기', brand: '오뚜기' },
  { keyword: '비비고', brand: '씨제이제일제당' },
  { keyword: '맵탱', brand: '삼양식품' },
  { keyword: '꼬북칩', brand: '오리온' },
  { keyword: '마이쮸', brand: '크라운제과' },
  { keyword: '첫맛', brand: '청우식품' },
  { keyword: '존쿡 델리미트', brand: '에쓰푸드' },
  { keyword: '베키아에누보', brand: '신세계푸드' },
  { keyword: '젤리블리', brand: '엠디에스코리아' },
  { keyword: '판다의', brand: '샐러드판다' },
  { keyword: '마마쿡', brand: '마마쿡' },
];

/**
 * 제조사 이름을 다른 이름으로 바꿔 보여 주는 표. 제조사 칸의 글자에서
 * 공백만 뗀 것이 키다("(주)", "주식회사"도 그대로 적는다). 공장 이름인지
 * 보기 전에 찾으므로, 공장 표시(FACTORY_SUFFIX_MARKERS)에 걸려 숨겨지는
 * 회사 이름을 살릴 때도 쓴다.
 *
 * 여기 적는 것은 공장이 아닌 회사 이름뿐이다. "○○ 공장" 행은 다른 회사의
 * 상품을 위탁 생산한 것일 수 있어 적지 않는다.
 *
 * 이 표로 살린 이름은 화면에 보이지만, 합친 묶음의 대표 행을 고를 때는
 * 브랜드로 치지 않는다(food-search.js의 ownBrandOf). 줄을 더해도 대표 행은
 * 바뀌지 않는다.
 */
const BRAND_OVERRIDES = {
  // "음료"로 끝나서 숨겨지던 회사
  '롯데칠성음료(주)': '롯데칠성음료',
  '코카콜라음료(주)': '코카콜라음료',
  '코카-콜라음료(주)': '코카콜라음료',
  '코카콜라음료주식회사': '코카콜라음료',
  // "에프앤비"가 들어 숨겨지던 회사. "(주)동원F&B" 행이 보이는 이름에 맞춘다.
  '(주)동원에프앤비': '동원F&B',
  '(주)동원에프앤비((주)동원F&B)': '동원F&B',
  // 공장이 아니라 양념육을 만드는 회사다. 숨겨지면 재료 이름("상하치즈 담은
  // 닭주물럭")이 채우는 키워드에 걸려 매일유업으로 보인다.
  '(주)케이지에프앤비': '케이지에프앤비',
  // 같은 회사가 "㈜정식품"으로도 적혀 있다. 한 이름으로 보이게 맞춘다.
  '(주)정.식품': '정식품',
};

/**
 * 브랜드가 아니라 제조원(공장/위탁생산업체/물류)임을 나타내는 흔한 접미어.
 * 법인 표기 제거 후에도 이 패턴에 걸리면 브랜드로 노출하지 않는다 —
 * 틀린 이름을 보여주는 것보다 안 보여주는 게 낫다는 원칙.
 */
const FACTORY_SUFFIX_MARKERS = [
  /제\s*\d+\s*공장/,
  /공장/,
  /패키징/,
  /에프(앤|엔)비/,
  /음료$/,
  /가공/,
  /물류/,
  /oem/i,
];

function normalizeKey(name) {
  return String(name ?? '')
    .trim()
    .replace(/\s+/g, '');
}

// 비교할 때 남기는 글자. 나머지(공백, 괄호, 쉼표, 한자 등)는 지우고, 그
// 자리에서 낱말이 갈린다고 본다.
const MATCH_CHAR = /[\p{Script=Hangul}\p{Script=Latin}0-9]/u;

/**
 * 비교용 이름(norm)과 그 안에서 낱말이 시작하는 자리(starts).
 * norm은 food-dataset.js의 stripForMatch와 같은 정규화에서 한자 읽기
 * 바꾸기만 뺀 것이다. 브랜드 키워드는 한글·영문이라 한자를 읽을 필요가
 * 없다. 이 파일은 독립 모듈로 유지하기 위해 자체 구현.
 */
function splitWords(s) {
  let norm = '';
  const starts = new Set();
  let atWordStart = true;
  for (const ch of String(s ?? '').normalize('NFC').toLowerCase()) {
    if (MATCH_CHAR.test(ch)) {
      if (atWordStart) starts.add(norm.length);
      norm += ch;
      atWordStart = false;
    } else {
      atWordStart = true;
    }
  }
  return { norm, starts };
}

function normalizeForMatch(s) {
  return splitWords(s).norm;
}

// 키워드는 한 번만 정규화해 둔다. 검색마다 수십 행의 브랜드를 정한다.
// breaks는 키워드 안에서 낱말이 갈려도 되는 자리(띄어 적은 자리)다.
function prepareKeyword(keyword) {
  const { norm, starts } = splitWords(keyword);
  starts.delete(0);
  return { norm, breaks: starts };
}
const KEYWORD_ROWS = BRAND_KEYWORDS.map((row) => ({
  ...row,
  ...prepareKeyword(row.keyword),
  // 목록이 아니게 적은 except는 check.js가 잡는다. 여기서는 죽지 않게만 한다.
  exceptions: (Array.isArray(row.except) ? row.except : []).map(
    prepareKeyword
  ),
}));
const OVERRIDING_KEYWORDS = KEYWORD_ROWS.filter((row) => row.override);
const FILLING_KEYWORDS = KEYWORD_ROWS.filter((row) => !row.override);

/**
 * 키워드 줄이 이름에 걸리는가. 낱말 첫머리에서 시작해야 하고, 걸린 구간
 * 안에서 이름의 낱말이 갈리는 자리는 키워드에도 띄어 적은 자리여야 한다.
 * where: 'leading'이면 이름의 맨 앞에서만, 'anywhere'면 이름 어디에 있어도
 * 걸린다.
 */
function matchesKeyword({ norm, starts }, { norm: needle, breaks, where }) {
  if (!needle) return false;
  if (where === 'anywhere') return norm.includes(needle);
  for (
    let at = norm.indexOf(needle);
    at >= 0;
    at = where === 'leading' ? -1 : norm.indexOf(needle, at + 1)
  ) {
    if (where === 'leading' && at !== 0) return false;
    if (!starts.has(at)) continue;
    let crossesWord = false;
    for (let k = 1; k < needle.length; k++) {
      if (starts.has(at + k) && !breaks.has(k)) {
        crossesWord = true;
        break;
      }
    }
    if (!crossesWord) return true;
  }
  return false;
}

/** 음료류(P109)나 유가공품(P119) 행인가. scope: 'drinks' 줄이 쓰는 범위다. */
function isDrinkCode(foodCode) {
  return /^P1[01]9-/.test(String(foodCode ?? ''));
}

/**
 * 제조사 칸이 해외 회사인가. 이름이 있는데 한글이 한 글자도 없으면 그렇게
 * 본다. 한글로 적은 해외 회사나 국내 회사와 함께 적힌 해외 회사는 가리지
 * 못한다(데이터에 그런 음료 행은 없다).
 */
function isForeignMaker(makerNm) {
  const name = String(makerNm ?? '').trim();
  return name !== '' && !/\p{Script=Hangul}/u.test(name);
}

/** 이 줄을 이 행(식품코드, 제조사)에 써도 되는가. */
function inScope(row, foodCode, makerNm) {
  if (row.scope !== 'drinks') return true;
  return isDrinkCode(foodCode) && !isForeignMaker(makerNm);
}

/** 이 줄이 이 행에 걸리는가. 범위 안이고, 키워드가 걸리고, except는 안 걸린다. */
function rowApplies(row, words, foodCode, makerNm) {
  return (
    inScope(row, foodCode, makerNm) &&
    matchesKeyword(words, row) &&
    !row.exceptions.some((exception) => matchesKeyword(words, exception))
  );
}

/** 이름에 걸리는 덮어쓰는 줄. 표의 위에서부터 먼저 맞은 줄. */
function findOverridingKeyword(words, foodCode, makerNm) {
  return OVERRIDING_KEYWORDS.find((row) =>
    rowApplies(row, words, foodCode, makerNm)
  );
}

/** 이름에 걸리는 채우는 줄. 표의 위에서부터 먼저 맞은 줄. */
function findFillingKeyword(words, foodCode, makerNm) {
  return FILLING_KEYWORDS.find((row) =>
    rowApplies(row, words, foodCode, makerNm)
  );
}

/**
 * except 때문에 이 행에 쓰이지 않은 줄과 그 말([{ keyword, word }]).
 * 표 점검(check.js)이 except가 실제로 쓰이는지 볼 때 쓴다.
 */
function exceptHits(foodName, foodCode, makerNm) {
  const words = splitWords(foodName);
  const hits = [];
  for (const row of KEYWORD_ROWS) {
    if (row.exceptions.length === 0) continue;
    if (!inScope(row, foodCode, makerNm)) continue;
    if (!matchesKeyword(words, row)) continue;
    row.exceptions.forEach((exception, index) => {
      if (matchesKeyword(words, exception)) {
        hits.push({ keyword: row.keyword, word: row.except[index] });
      }
    });
  }
  return hits;
}

/**
 * 상품 이름에 걸리는 키워드 줄({ keyword, brand, override? }). 없으면 null.
 * 식품코드와 제조사는 줄의 범위(scope)를 볼 때만 쓴다. 제조사로 브랜드를
 * 정하지는 않는다. 표 점검(check.js)이 쓴다.
 */
function matchBrandKeyword(foodName, foodCode, makerNm) {
  const words = splitWords(foodName);
  const hit =
    findOverridingKeyword(words, foodCode, makerNm) ??
    findFillingKeyword(words, foodCode, makerNm);
  if (!hit) return null;
  const { keyword, brand, override } = hit;
  return override ? { keyword, brand, override } : { keyword, brand };
}

function stripCorporateSuffix(name) {
  let result = String(name ?? '');
  for (const pattern of CORPORATE_MARKERS) {
    result = result.replace(pattern, '');
  }
  return result.replace(/\s+/g, ' ').trim();
}

/** 가공식품 행인가. 식품코드 첫 글자가 P다(R 원재료, D 음식). */
function isProcessedFoodCode(foodCode) {
  return String(foodCode ?? '').startsWith('P');
}

function looksLikeFactoryName(name) {
  return FACTORY_SUFFIX_MARKERS.some((pattern) => pattern.test(name));
}

/**
 * 브랜드 표(키워드, 예외 표)를 쓰지 않고 제조사 이름만으로 보이는 브랜드.
 * 법인 표기만 뗀 이름이고, 비었거나 공장·위탁 생산 업체처럼 보이면 ''.
 * 합친 묶음의 대표 행을 고를 때 쓴다(food-search.js의 ownBrandOf). 표에 줄을
 * 더해도 이 값은 바뀌지 않으므로 대표 행도 바뀌지 않는다.
 */
function plainMakerBrand(makerNm) {
  const cleaned = stripCorporateSuffix(String(makerNm ?? '').trim());
  if (!cleaned || cleaned === '-' || cleaned.toLowerCase() === 'null') {
    return '';
  }
  return looksLikeFactoryName(cleaned) ? '' : cleaned;
}

/**
 * 제조사 이름만으로 정한 브랜드({ brand, rescued }). 예외 표에 있으면 그
 * 이름, 없으면 법인 표기만 뗀 이름이다. 비었거나 공장·위탁 생산 업체처럼
 * 보이면 brand는 ''.
 * rescued는 예외 표가 없었다면 숨겨졌을 이름인가다(공장 표시에 걸리는 회사
 * 이름을 표로 살렸다).
 */
function brandFromMaker(makerNm) {
  const raw = String(makerNm ?? '').trim();
  if (!raw) return { brand: '', rescued: false };

  const plain = plainMakerBrand(raw);

  // 예외 표는 자기 속성만 본다("constructor" 같은 제조사 이름이 물려받은
  // 속성에 걸리지 않게).
  const key = normalizeKey(raw);
  if (Object.hasOwn(BRAND_OVERRIDES, key)) {
    return { brand: BRAND_OVERRIDES[key], rescued: plain === '' };
  }
  return { brand: plain, rescued: false };
}

/**
 * 상품 이름과 제조사 이름으로 화면에 보일 브랜드를 정하고, 어디서 나왔는지
 * (source)를 함께 돌려준다.
 * 1) 'override-keyword': 이름에 덮어쓰는 키워드(override: true)가 있다.
 * 2) 'maker': 제조사 이름(예외 표 → 법인 표기 떼기).
 *    'maker-rescued': 공장 표시에 걸려 숨겨질 제조사 이름을 예외 표로 살렸다.
 *    공장 이름이고 예외 표에도 없으면 3)으로 넘어간다.
 * 3) 'fill-keyword': 제조사로 못 정한 가공식품 행이고 이름에 키워드가 있다.
 * 4) 'none': 브랜드를 보여 주지 않는다(brand는 '').
 * 키워드로 정했으면 그 줄의 keyword도 돌려준다.
 *
 * 'maker-rescued'와 'fill-keyword'는 표에 줄을 더해서 생긴 브랜드다. 화면에는
 * 똑같이 보이지만, 합친 묶음의 대표 행을 고를 때는 치지 않는다
 * (food-search.js의 ownBrandOf).
 *
 * foodCode(식품코드)는 가공식품인지, 줄의 범위(scope) 안인지 볼 때 쓴다. 주지
 * 않으면 3)과 scope가 있는 줄은 하지 않는다.
 */
function resolveBrand({ foodName, makerNm, foodCode } = {}) {
  // 이름 정규화는 키워드를 볼 때 한 번만 한다.
  const words = splitWords(foodName);

  const overriding = findOverridingKeyword(words, foodCode, makerNm);
  if (overriding) {
    return {
      brand: overriding.brand,
      source: 'override-keyword',
      keyword: overriding.keyword,
    };
  }

  const maker = brandFromMaker(makerNm);
  if (maker.brand) {
    return {
      brand: maker.brand,
      source: maker.rescued ? 'maker-rescued' : 'maker',
    };
  }

  const filling = isProcessedFoodCode(foodCode)
    ? findFillingKeyword(words, foodCode, makerNm)
    : undefined;
  if (filling) {
    return {
      brand: filling.brand,
      source: 'fill-keyword',
      keyword: filling.keyword,
    };
  }
  return { brand: '', source: 'none' };
}

/** 화면에 보일 브랜드 이름. 보여 주지 않을 때는 ''. */
function brandDisplayNameOf(row) {
  return resolveBrand(row).brand;
}

module.exports = {
  BRAND_KEYWORDS,
  BRAND_OVERRIDES,
  normalizeKey,
  normalizeForMatch,
  stripCorporateSuffix,
  isDrinkCode,
  exceptHits,
  matchBrandKeyword,
  plainMakerBrand,
  resolveBrand,
  brandDisplayNameOf,
};
