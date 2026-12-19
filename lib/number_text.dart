/// 화면에 보이는 숫자 글자. 앱 전체가 같은 꼴을 쓴다(docs/DESIGN_RULES.md 8절):
/// 천 단위 쉼표("1,840"), kcal 은 숫자와 띄어 쓰고("1,840 kcal"), g·원·% 같은
/// 단위는 붙여 쓴다("30g", "2,900원"). 입력칸 글자에는 쓰지 않는다(쉼표가 들어가면
/// 숫자로 다시 읽지 못한다).
library;

/// 천 단위 쉼표("1,840").
String withThousands(int n) => groupThousands('$n');

/// 이미 만든 숫자 글자의 정수 부분에 천 단위 쉼표를 넣는다("1234.5" → "1,234.5").
/// 쉼표가 이미 있으면 다시 넣지 않는다. 숫자가 아닌 글자('-' 등)는 그대로 둔다.
String groupThousands(String number) {
  final match = RegExp(r'^(-?)(\d+)(\.\d+)?$').firstMatch(number);
  if (match == null) return number;
  final sign = match.group(1)!;
  final digits = match.group(2)!;
  final fraction = match.group(3) ?? '';
  final out = StringBuffer(sign);
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  out.write(fraction);
  return out.toString();
}

/// kcal 숫자: 반올림한 정수에 천 단위 쉼표. 단위는 붙이지 않는다(" kcal"은 부르는
/// 쪽이 띄어 붙인다).
/// 깨진 값(NaN·무한대)은 화면이 죽지 않게 '0'으로 둔다.
String kcalNumber(num kcal) =>
    kcal.isFinite ? withThousands(kcal.round()) : '0';
