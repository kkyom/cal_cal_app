import 'package:cal_cal_app/number_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// 화면 숫자 글자는 천 단위 쉼표를 넣는다(DESIGN_RULES 8절 숫자 표기).
void main() {
  test('withThousands: 정수에 천 단위 쉼표', () {
    expect(withThousands(0), '0');
    expect(withThousands(999), '999');
    expect(withThousands(1840), '1,840');
    expect(withThousands(-2000), '-2,000');
  });

  test('groupThousands: 소수는 정수 부분에만, 이미 넣었거나 숫자가 아니면 그대로', () {
    expect(groupThousands('1234.5'), '1,234.5');
    expect(groupThousands('514.5'), '514.5');
    expect(groupThousands('1,234'), '1,234');
    expect(groupThousands('-'), '-');
    expect(groupThousands(''), '');
  });

  test('kcalNumber: 반올림한 뒤 쉼표', () {
    expect(kcalNumber(1539.4), '1,539');
    expect(kcalNumber(1539.5), '1,540');
    expect(kcalNumber(0), '0');
    expect(kcalNumber(double.nan), '0');
    expect(kcalNumber(double.infinity), '0');
  });
}
