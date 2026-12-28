import 'models.dart';

// 공공데이터 식품영양성분DB 매핑 (출력메세지 엑셀 기준):
// AMT_NUM1=에너지(kcal), AMT_NUM3=단백질(g), AMT_NUM4=지방(g),
// AMT_NUM6=탄수화물(g), AMT_NUM8=식이섬유(g)
// SERVING_SIZE=영양성분함량기준량(보통 100g/100ml), Z10500=식품중량(상품 1개)

/// 공공데이터 API 응답 한 건을 나타내는 검색용 모델.
class FoodItem {
  final String name;

  /// 식약처 식품코드(예: "P109-201020000-1167"). 검색 결과에만 있다. 직접 입력,
  /// 사진 분석, 이 값을 저장하지 않던 예전 항목은 빈 문자열이다. 같은 음식인지
  /// 볼 때 쓴다([isSameFood]).
  final String foodCode;

  /// 브랜드/제조사 표시명 (없으면 빈 문자열)
  final String brand;

  /// 검색 결과 카드에 붙일 뱃지 글자(예: "많이 기록한 음식"). 붙일 음식인지와
  /// 글자는 서버가 정하고(functions/popular-foods.js), 없으면 빈 문자열이다.
  /// 날마다 달라지는 값이라 [toJson]에 넣지 않는다. 마이 식단이나 식사 기록에
  /// 저장하면 옛 뱃지가 남는다.
  final String recordBadge;

  /// 상품 1개 용량 라벨 (예: "130g", "354ml") — 식품중량 우선
  final String rawServingSize;

  /// 기본 섭취량 숫자 (상품 1개 용량)
  final double servingAmount;

  /// 파싱된 단위 문자열 ("g" 또는 "ml")
  final String servingUnit;

  /// [servingAmount]를 셀 때 쓰는 말(예: "개", "모"). 서버가 1개 무게를 아는
  /// 원재료(계란, 두부 등)와 1회분으로 보여 줄 대용량 봉지("회분")에만 채운다. 비어 있으면 [servingAmount]는 상품 용량이나
  /// 100g 기준량이라 개수로 부르지 않는다.
  final String unitName;

  /// [servingAmount]가 상품 1개 용량이 아니라 기준량(100g)인지. 1개 무게를
  /// 모르는 원재료(소고기, 쌀)만 true이고, 상세 화면이 "1개(100g)" 대신
  /// "100g 기준"으로 보여 준다. [unitName]만으로는 포장 상품과 갈리지 않아
  /// 따로 둔다. 이 값을 저장하지 않던 예전 항목은 false라 전과 같이 보인다.
  final bool isBasisAmount;

  /// [servingAmount]가 마이 식단에서 사용자가 고친 기준량인지([withServing], [withEdits]).
  /// 상세 화면이 "1개(110g)" 대신 "110g 기준"으로 보여 준다. [isBasisAmount]와
  /// 나눈 까닭: 불꽃이 리포트는 그 값이 켜진 음식의 기록한 양 전체를 한 번 먹은
  /// 양으로 세는데, 고친 기준량은 전처럼 한 번 먹는 양으로 세야 한다.
  final bool isCustomServing;

  /// 1회분으로 보여 주는 대용량 상품의 한 봉지 용량([servingUnit] 단위). 서버가
  /// 1회분으로 바꾼 상품에만 보내고(functions/pack-serving-sizes.js), 없으면 0이다.
  /// 상세 화면만 "한 봉지 800g" 버튼으로 보여 준다. 기준량을 고쳐도 봉지 용량은
  /// 그대로라 [unitName]과 달리 버리지 않는다.
  final double packAmount;

  /// 음식 사진 분석으로 들어온 음식인지. 마이 식단 카드에 '사진 분석' 꼬리표를
  /// 붙인다. 사용자가 이름이나 영양을 고쳐도 남는다. 이 값을 저장하지 않던 예전
  /// 기록은 직접 입력과 가를 수 없어 false다.
  final bool isFromPhoto;

  /// [servingAmount] 기준 영양소 값
  final double kcal;
  final double carb;
  final double protein;
  final double fat;
  final double fiber;

  /// 1단위(1g 또는 1ml)당 영양소 — 비례식 계산용
  final double kcalPerUnit;
  final double carbPerUnit;
  final double proteinPerUnit;
  final double fatPerUnit;
  final double fiberPerUnit;

  FoodItem._({
    required this.name,
    this.foodCode = '',
    this.brand = '',
    this.recordBadge = '',
    required this.rawServingSize,
    required this.servingAmount,
    required this.servingUnit,
    this.unitName = '',
    this.isBasisAmount = false,
    this.isCustomServing = false,
    this.packAmount = 0,
    this.isFromPhoto = false,
    required this.kcal,
    required this.carb,
    required this.protein,
    required this.fat,
    required this.fiber,
    required this.kcalPerUnit,
    required this.carbPerUnit,
    required this.proteinPerUnit,
    required this.fatPerUnit,
    required this.fiberPerUnit,
  });

  /// 목록에 보여 줄 기준량. 1개 무게를 아는 원재료는 "1개(55g)", 나머지는
  /// "130g"처럼 용량만 보여 준다.
  String get servingLabel {
    final amount = rawServingSize.isNotEmpty
        ? rawServingSize
        : '${servingAmount.toStringAsFixed(0)}$servingUnit';
    return unitName.isEmpty ? amount : '1$unitName($amount)';
  }

  /// 담은 양 [amount]를 목록에 보여 줄 글자. 1개 무게를 아는 원재료는
  /// "2개(110g)", "0.5모(150g)"처럼 개수를 함께 보여 준다. 개수가 0.5 단위로
  /// 떨어지지 않거나(계란 70g) 셀 수 없는 음식이면 "70g"처럼 양만 보여 준다.
  String loggedLabel(double amount) {
    final label = formatServingLabel(amount, servingUnit);
    if (unitName.isEmpty || servingAmount <= 0) return label;
    final halves = amount / servingAmount * 2;
    final rounded = halves.round();
    if (rounded < 1 || (halves - rounded).abs() > 0.001) return label;
    final count =
        rounded.isEven ? '${rounded ~/ 2}' : (rounded / 2).toStringAsFixed(1);
    return '$count$unitName($label)';
  }

  /// 같은 음식인지. 마이 식단의 별과 중복 막기, 한 끼니의 기록 합치기가 이 기준을
  /// 쓴다(기록 합치기는 영양까지 같아야 한다. food_merge.dart).
  ///
  /// 양쪽에 식품코드가 있으면 코드만 본다. 이름, 브랜드, 단위는 서버가 다듬는
  /// 표시 값이라 나중에 바뀔 수 있고, 다른 회사 상품이 이름과 영양까지 같을 수도
  /// 있다. 한쪽이라도 코드가 없으면(직접 입력, 예전에 저장한 항목) 이름과 단위당
  /// 영양으로 본다. 이때 g과 ml는 가르지 않는다. 서버가 숫자는 그대로 두고 단위만
  /// 바꿔 보내는 음식이 있다(docs/food-search-rules.md 7절).
  bool isSameFood(FoodItem other) {
    if (foodCode.isNotEmpty && other.foodCode.isNotEmpty) {
      return foodCode == other.foodCode;
    }
    return name == other.name && hasSameNutrition(other);
  }

  /// 단위당 열량과 탄단지가 같은지.
  bool hasSameNutrition(FoodItem other) {
    bool numEq(double x, double y) => (x - y).abs() < 1e-6;
    return numEq(kcalPerUnit, other.kcalPerUnit) &&
        numEq(carbPerUnit, other.carbPerUnit) &&
        numEq(proteinPerUnit, other.proteinPerUnit) &&
        numEq(fatPerUnit, other.fatPerUnit);
  }

  // ── 비례 계산 ──────────────────────────────────────────────
  double kcalFor(double amount) => kcalPerUnit * amount;
  double carbFor(double amount) => carbPerUnit * amount;
  double proteinFor(double amount) => proteinPerUnit * amount;
  double fatFor(double amount) => fatPerUnit * amount;
  double fiberFor(double amount) => fiberPerUnit * amount;

  /// 입력 섭취량을 기반으로 기록용 [FoodRecord]를 생성
  FoodRecord toRecord(double amount) => FoodRecord(
        name: name,
        carb: carbFor(amount),
        protein: proteinFor(amount),
        fat: fatFor(amount),
        kcalOverride: kcalFor(amount),
        sourceFoodItemJson: toJson(),
        sourceLoggedAmount: amount,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        if (foodCode.isNotEmpty) 'foodCode': foodCode,
        'brand': brand,
        'rawServingSize': rawServingSize,
        'servingAmount': servingAmount,
        'servingUnit': servingUnit,
        'unitName': unitName,
        if (isBasisAmount) 'isBasisAmount': true,
        if (isCustomServing) 'isCustomServing': true,
        if (packAmount > 0) 'packAmount': packAmount,
        if (isFromPhoto) 'isFromPhoto': true,
        'kcal': kcal,
        'carb': carb,
        'protein': protein,
        'fat': fat,
        'fiber': fiber,
        'kcalPerUnit': kcalPerUnit,
        'carbPerUnit': carbPerUnit,
        'proteinPerUnit': proteinPerUnit,
        'fatPerUnit': fatPerUnit,
        'fiberPerUnit': fiberPerUnit,
      };

  factory FoodItem.fromJson(Map<String, dynamic> m) {
    double d(String k) => _toDouble(m[k]);
    return FoodItem._(
      name: (m['name'] ?? '').toString(),
      foodCode: (m['foodCode'] ?? '').toString(),
      brand: (m['brand'] ?? '').toString(),
      rawServingSize: (m['rawServingSize'] ?? '').toString(),
      servingAmount: d('servingAmount'),
      servingUnit: (m['servingUnit'] ?? 'g').toString(),
      unitName: (m['unitName'] ?? '').toString(),
      isBasisAmount: m['isBasisAmount'] == true,
      isCustomServing: m['isCustomServing'] == true,
      packAmount: d('packAmount'),
      isFromPhoto: m['isFromPhoto'] == true,
      kcal: d('kcal'),
      carb: d('carb'),
      protein: d('protein'),
      fat: d('fat'),
      fiber: d('fiber'),
      kcalPerUnit: d('kcalPerUnit'),
      carbPerUnit: d('carbPerUnit'),
      proteinPerUnit: d('proteinPerUnit'),
      fatPerUnit: d('fatPerUnit'),
      fiberPerUnit: d('fiberPerUnit'),
    );
  }

  /// 기록된 [FoodRecord]로부터 상세 화면용 [FoodItem]을 만든다.
  /// API 스냅샷이 있으면 그대로 복원한다. 없으면(직접 기록 등) 실제 섭취량
  /// ([FoodRecord.sourceLoggedAmount])을 기준으로 역산하고, 섭취량을 모르는
  /// 옛 기록은 100g 가상 모델로 대체한다.
  factory FoodItem.fromFoodRecord(FoodRecord r) {
    if (r.sourceFoodItemJson != null && r.sourceFoodItemJson!.isNotEmpty) {
      return FoodItem.fromJson(r.sourceFoodItemJson!);
    }
    final base = (r.sourceLoggedAmount != null && r.sourceLoggedAmount! > 0)
        ? r.sourceLoggedAmount!
        : 100.0;
    final k = r.kcal;
    final c = r.carb;
    final p = r.protein;
    final f = r.fat;
    final fb = r.fiber;
    return FoodItem._(
      name: r.name,
      rawServingSize: formatServingLabel(base, 'g'),
      servingAmount: base,
      servingUnit: 'g',
      kcal: k,
      carb: c,
      protein: p,
      fat: f,
      fiber: fb,
      kcalPerUnit: k / base,
      carbPerUnit: c / base,
      proteinPerUnit: p / base,
      fatPerUnit: f / base,
      fiberPerUnit: fb / base,
    );
  }

  /// [FoodItem.fromFoodRecord]와 같지만, 기록 당시 실제 섭취량
  /// ([FoodRecord.sourceLoggedAmount])을 "1단위" 기준으로 삼는다.
  /// 직접 입력한 음식처럼 1개 용량이 따로 없을 때 적은 양을 기준량으로 쓴다.
  /// 기준량이 1개가 아니게 되므로 [unitName]은 버린다. 담은 음식의 별은
  /// [FoodItem.forMyDiet]를 쓴다.
  factory FoodItem.fromFoodRecordAtLoggedAmount(FoodRecord r) {
    final base = FoodItem.fromFoodRecord(r);
    final amount = r.sourceLoggedAmount;
    if (amount == null || amount <= 0 || amount == base.servingAmount) {
      return base;
    }
    return FoodItem._(
      name: base.name,
      foodCode: base.foodCode,
      brand: base.brand,
      rawServingSize: formatServingLabel(amount, base.servingUnit),
      servingAmount: amount,
      servingUnit: base.servingUnit,
      isBasisAmount: base.isBasisAmount,
      packAmount: base.packAmount,
      isFromPhoto: base.isFromPhoto,
      kcal: base.kcalPerUnit * amount,
      carb: base.carbPerUnit * amount,
      protein: base.proteinPerUnit * amount,
      fat: base.fatPerUnit * amount,
      fiber: base.fiberPerUnit * amount,
      kcalPerUnit: base.kcalPerUnit,
      carbPerUnit: base.carbPerUnit,
      proteinPerUnit: base.proteinPerUnit,
      fatPerUnit: base.fatPerUnit,
      fiberPerUnit: base.fiberPerUnit,
    );
  }

  /// 담은 음식의 별로 "마이 식단"에 저장할 음식. 검색한 음식([foodCode]가 있는
  /// 것)은 먹은 양과 상관없이 검색 결과의 별처럼 1개(1회분, 모르면 100g)를
  /// 기준량으로 저장한다. 계란 2개를 먹은 날 저장해도 "1개(55g)"다.
  ///
  /// 식품코드가 없는 직접 입력과 사진 분석은 먹은 양을 기준량으로 둔다. 1개라고
  /// 할 양이 없고, 사진 분석의 처음 값은 사용자가 고치기 전의 추정치다. 코드를
  /// 저장하지 않던 예전 기록은 사진 분석과 가를 수 없어 같이 먹은 양을 쓴다.
  factory FoodItem.forMyDiet(FoodRecord r) {
    final food = FoodItem.fromFoodRecord(r);
    return food.foodCode.isNotEmpty
        ? food
        : FoodItem.fromFoodRecordAtLoggedAmount(r);
  }

  /// 마이 식단에서 기준량만 [amount]로 바꾼다. 1g(ml)당 영양은 그대로다. 기준량이
  /// 같으면 개수 이름·용량 표시([unitName]·[rawServingSize])와 영양 값도 그대로,
  /// 바뀌면 "350g"처럼 용량만 보인다. 바꾼 양은 1개 용량이 아니므로
  /// [isCustomServing]을 켠다(계란 110g이 "1개(110g)"로 보이지 않는다). 직접
  /// 입력한 음식([isManual])은 사용자가 적은 양이 곧 1개라 켜지 않는다.
  FoodItem withServing(double amount, {bool isManual = false}) {
    final same = amount == servingAmount;
    return _copyForMyDiet(
      name: name,
      foodCode: foodCode,
      amount: amount,
      isManual: isManual,
      kcal: same ? kcal : kcalFor(amount),
      carb: same ? carb : carbFor(amount),
      protein: same ? protein : proteinFor(amount),
      fat: same ? fat : fatFor(amount),
      fiber: same ? fiber : fiberFor(amount),
      kcalPerUnit: kcalPerUnit,
      carbPerUnit: carbPerUnit,
      proteinPerUnit: proteinPerUnit,
      fatPerUnit: fatPerUnit,
      fiberPerUnit: fiberPerUnit,
    );
  }

  /// 마이 식단의 '음식 수정' 결과 [r]를 담은 음식. 이름·기준량·영양을 [r]의 값으로
  /// 바꾸고 브랜드, 단위(g·ml), 한 봉지 용량, [isFromPhoto]는 남긴다. [r]의 영양은 새 기준량의
  /// 값이다. 영양과 기준량이 그대로면 1g(ml)당 값도 다시 나누지 않는다.
  ///
  /// [foodCode]는 버린다. 사용자가 고친 음식이 코드로 원래 음식과 같다고 여겨지면,
  /// 검색 화면에서 원래 음식의 별을 끌 때 이 항목이 지워진다.
  FoodItem withEdits(FoodRecord r, {bool isManual = false}) {
    final amount = r.sourceLoggedAmount!;
    double perUnit(double value, double old, double oldPerUnit) =>
        amount == servingAmount && value == old ? oldPerUnit : value / amount;
    return _copyForMyDiet(
      name: r.name,
      foodCode: '',
      amount: amount,
      isManual: isManual,
      kcal: r.kcal,
      carb: r.carb,
      protein: r.protein,
      fat: r.fat,
      fiber: r.fiber,
      kcalPerUnit: perUnit(r.kcal, kcal, kcalPerUnit),
      carbPerUnit: perUnit(r.carb, carb, carbPerUnit),
      proteinPerUnit: perUnit(r.protein, protein, proteinPerUnit),
      fatPerUnit: perUnit(r.fat, fat, fatPerUnit),
      fiberPerUnit: perUnit(r.fiber, fiber, fiberPerUnit),
    );
  }

  /// [withServing]과 [withEdits]가 같이 쓰는 복사. 기준량에 딸린 표시 값을 맞춘다.
  FoodItem _copyForMyDiet({
    required String name,
    required String foodCode,
    required double amount,
    required bool isManual,
    required double kcal,
    required double carb,
    required double protein,
    required double fat,
    required double fiber,
    required double kcalPerUnit,
    required double carbPerUnit,
    required double proteinPerUnit,
    required double fatPerUnit,
    required double fiberPerUnit,
  }) {
    final same = amount == servingAmount;
    return FoodItem._(
      name: name,
      foodCode: foodCode,
      brand: brand,
      rawServingSize:
          same ? rawServingSize : formatServingLabel(amount, servingUnit),
      servingAmount: amount,
      servingUnit: servingUnit,
      unitName: same ? unitName : '',
      isBasisAmount: isBasisAmount,
      isCustomServing: same ? isCustomServing : !isManual,
      packAmount: packAmount,
      isFromPhoto: isFromPhoto,
      kcal: kcal,
      carb: carb,
      protein: protein,
      fat: fat,
      fiber: fiber,
      kcalPerUnit: kcalPerUnit,
      carbPerUnit: carbPerUnit,
      proteinPerUnit: proteinPerUnit,
      fatPerUnit: fatPerUnit,
      fiberPerUnit: fiberPerUnit,
    );
  }

  // ── SERVING_SIZE / 식품중량 파싱 ───────────────────────────
  /// "100g", "100 G", "200ml", "100mL", "130.000g", "100" 형태 처리.
  /// 단위가 없으면 기본 "g", 숫자가 없거나 0이면 기본 100g.
  static ({double amount, String unit}) parseServingSize(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return (amount: 100, unit: 'g');

    final match = RegExp(
      r'([0-9]+(?:[.,][0-9]+)?)\s*(ml|mL|ML|㎖|g|G|그램)?',
      caseSensitive: false,
    ).firstMatch(s);
    if (match == null) return (amount: 100, unit: 'g');

    final numStr = match.group(1)!.replaceAll(',', '.');
    final amount = double.tryParse(numStr) ?? 100;
    final rawUnit = (match.group(2) ?? '').toLowerCase();
    final unit = (rawUnit == 'ml' || rawUnit == '㎖') ? 'ml' : 'g';

    return (amount: amount > 0 ? amount : 100, unit: unit);
  }

  static String formatServingLabel(double amount, String unit) {
    final a = (amount - amount.round()).abs() < 0.05
        ? amount.round().toString()
        : amount.toStringAsFixed(1);
    return '$a$unit';
  }

  // ── 팩토리 ───────────────────────────────────────────────
  factory FoodItem.fromApiRow(Map<dynamic, dynamic> map, String fallback) {
    double field(List<String> keys) => _toDouble(_get(map, keys));
    String str(List<String> keys) =>
        (_get(map, keys) ?? '').toString().trim();

    /// 빈 문자열·null 표기는 건너뛰고 첫 유효 값.
    String firstStr(List<String> keys) {
      for (final k in keys) {
        final v = str([k]);
        if (v.isEmpty) continue;
        if (v.toLowerCase() == 'null' || v == '-') continue;
        return v;
      }
      return '';
    }

    final name = str(const ['FOOD_NM_KR', 'DESC_KOR', 'PRDLST_NM', 'RCP_NM']);
    // 식약처 DB 원본 표기("달걀_난백_삶은것" 등)의 "_"는 화면에 그대로
    // 노출하지 않는다.
    final cleanedName = name
        .replaceAll('_', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    final displayName = cleanedName.isNotEmpty ? cleanedName : fallback;

    // 서버는 공장·위탁 제조사처럼 브랜드로 보여 주지 않을 이름이면
    // BRAND_DISPLAY를 빈 값으로 보낸다. 키가 있으면 빈 값이어도 그대로
    // 따른다. 빈 값을 건너뛰고 MAKER_NM으로 넘어가면 서버가 숨긴 공장
    // 이름("(주)함소아제약 익산공장")이 그대로 보인다. MAKER_NM은
    // BRAND_DISPLAY가 없는 응답에서만 쓴다.
    final brand = _get(map, const ['BRAND_DISPLAY']) != null
        ? firstStr(const ['BRAND_DISPLAY'])
        : firstStr(const ['MAKER_NM', 'MAKER_NAME']);

    // SERVING_SIZE = 영양성분함량기준량 (보통 100g/100ml). AMT_NUM* 값의 기준.
    final rawNutrientBasis = firstStr(const [
      'SERVING_SIZE',
      'serving_size',
      'SERVING_WT',
      'SERVING_WGT',
    ]);
    final nutrientBasis = parseServingSize(rawNutrientBasis);
    final basisAmount =
        nutrientBasis.amount > 0 ? nutrientBasis.amount : 100.0;

    // Z10500 = 식품중량(상품 1개 용량). 없으면 1회 섭취/분량 참고량.
    final rawProduct = firstStr(const [
      'Z10500',
      'NUTRI_AMOUNT_SERVING',
      'DISH_ONE_SERVING',
    ]);
    final hasProduct = rawProduct.isNotEmpty;
    var product = hasProduct
        ? parseServingSize(rawProduct)
        : nutrientBasis;
    // 서버가 1개 무게를 채운 원재료(withRawUnitWeight)와 1회분으로 바꾼 대용량
    // 봉지(withPackServing)에만 오는 값(functions/food-search.js). 무게 없이 오면 셀 대상이 없으니 쓰지 않는다.
    final unitName = hasProduct ? firstStr(const ['UNIT_NAME']) : '';
    final packWeight = firstStr(const ['PACK_WEIGHT']);
    final foodCode = firstStr(const ['FOOD_CD']);

    // 음료 등: 기준은 ml인데 식품중량만 g로 오는 경우 → 용량 단위는 ml로 표시.
    var productUnit = product.unit;
    if (nutrientBasis.unit == 'ml' && product.unit == 'g') {
      productUnit = 'ml';
    }

    final kcal = field(const ['AMT_NUM1', 'NUTR_CONT1', 'ENERC_KCAL', 'KCAL']);
    final carb = field(const ['AMT_NUM6', 'NUTR_CONT2']);
    final protein = field(const ['AMT_NUM3', 'NUTR_CONT3']);
    final fat = field(const ['AMT_NUM4', 'NUTR_CONT4']);
    final fiber = field(const ['AMT_NUM8', 'NUTR_CONT5']);

    final kcalPerUnit = kcal / basisAmount;
    final carbPerUnit = carb / basisAmount;
    final proteinPerUnit = protein / basisAmount;
    final fatPerUnit = fat / basisAmount;
    final fiberPerUnit = fiber / basisAmount;

    final servingAmount = product.amount > 0 ? product.amount : basisAmount;
    final servingLabel = formatServingLabel(servingAmount, productUnit);

    return FoodItem._(
      name: displayName,
      foodCode: foodCode,
      brand: brand,
      recordBadge: firstStr(const ['RECORD_BADGE']),
      rawServingSize: servingLabel,
      servingAmount: servingAmount,
      servingUnit: productUnit,
      unitName: unitName,
      // 식품코드가 R로 시작하면 원재료다. 가공식품(P)과 음식(D)은 용량이 비어
      // 있어도 전과 같이 보여 준다.
      isBasisAmount: !hasProduct && foodCode.startsWith('R'),
      packAmount: packWeight.isEmpty ? 0 : parseServingSize(packWeight).amount,
      // 목록·상세 기본 표시는 상품 1개(식품중량) 기준 영양
      kcal: kcalPerUnit * servingAmount,
      carb: carbPerUnit * servingAmount,
      protein: proteinPerUnit * servingAmount,
      fat: fatPerUnit * servingAmount,
      fiber: fiberPerUnit * servingAmount,
      kcalPerUnit: kcalPerUnit,
      carbPerUnit: carbPerUnit,
      proteinPerUnit: proteinPerUnit,
      fatPerUnit: fatPerUnit,
      fiberPerUnit: fiberPerUnit,
    );
  }
}

/// 마이 식단에 음식이 들어온 길. 목록의 꼬리표를 가른다.
enum MyDietSource {
  /// 음식 검색 결과(공공 데이터)나 별로 저장했다. 담은 음식의 별은 사진 분석과 직접
  /// 기록도 이것으로 저장하므로, 검색한 음식인지는 [MyDietItem.isEditable]처럼
  /// 식품코드로 본다. 이 값을 저장하지 않던 예전 문서도 이것으로 읽는다.
  search,

  /// 영양 값을 사용자가 적었다(마이 식단 '직접 입력', 직접 기록 시트의 '마이
  /// 식단에도 저장'). 목록에 '직접 입력' 꼬리표가 붙는다.
  manual,
}

/// "마이 식단"에 저장된 즐겨찾는 음식 한 건 — [FoodItem] 스냅샷 + 삭제용 id
/// + 들어온 길([source]).
class MyDietItem {
  final String id;
  final FoodItem food;
  final MyDietSource source;

  const MyDietItem({
    required this.id,
    required this.food,
    this.source = MyDietSource.search,
  });

  /// 영양 값을 사용자가 적은 음식인지('직접 입력' 꼬리표).
  bool get isManual => source == MyDietSource.manual;

  /// 카드 메뉴의 '수정'으로 이름과 영양을 고칠 수 있는지. 식품코드가 있는 검색한
  /// 음식은 공공 데이터 값이라 고치지 않고, 기준량만 상세 화면에서 바꾼다
  /// (2026-12-29 사용자 결정).
  bool get isEditable => food.foodCode.isEmpty;

  /// `source`는 기본값(search)이 아닐 때만 쓴다. 검색으로 저장한 항목은 예전과
  /// 같은 모양으로 남는다.
  Map<String, dynamic> toMap() => {
        'id': id,
        'food': food.toJson(),
        if (source != MyDietSource.search) 'source': source.name,
      };

  /// `source`가 없거나(예전 문서) 모르는 값이면 [MyDietSource.search].
  factory MyDietItem.fromMap(Map map) => MyDietItem(
        id: (map['id'] ?? '').toString(),
        food: FoodItem.fromJson(
          Map<String, dynamic>.from(map['food'] as Map),
        ),
        source: MyDietSource.values.asNameMap()[map['source']] ??
            MyDietSource.search,
      );
}

// ── 내부 헬퍼 ──────────────────────────────────────────────

double _toDouble(dynamic v) {
  if (v == null) return 0;
  if (v is num) return v.toDouble();
  final s = v.toString().trim().replaceAll(',', '.');
  if (s.isEmpty) return 0;
  return double.tryParse(s) ?? 0;
}

Map<String, dynamic> _stringKeyMap(Map map) => {
      for (final e in map.entries) e.key.toString(): e.value,
    };

dynamic _get(Map map, List<String> keys) {
  final sm = _stringKeyMap(map);
  final lower = {for (final e in sm.entries) e.key.toLowerCase(): e.value};
  for (final k in keys) {
    if (sm.containsKey(k)) return sm[k];
    if (lower.containsKey(k.toLowerCase())) return lower[k.toLowerCase()];
  }
  return null;
}
