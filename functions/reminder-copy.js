/**
 * 식사 기록 리마인더 푸시의 문구. 불꽃이가 직접 말하는 반말이다.
 *
 * 낮 12시 반에는 점심 칸, 저녁 6시 반에는 저녁 칸이 빈 사람에게만 간다. 막
 * 먹으려는 때라, 빠뜨린 일을 따지지 않고 무엇을 먹는지 묻는 세기로 조른다.
 * - 다른 끼니는 기록했을 수 있다. "오늘 기록이 없다"는 뜻의 말은 쓰지 않는다.
 * - 쓰지 않는 말: 몸·외모, 실망·화, 명령("그만 먹어"), 어제 일을 끄는 말.
 * - 반말의 "~줘"·"~주라"는 붙여 쓴다("알려줘", "적어주라").
 * - "먹든 말든"은 앱 이름을 받아치는 말이라 한 줄에만 둔다. 줄마다 넣으면
 *   금방 질린다.
 * - 점심과 저녁의 같은 번째 줄은 같은 날 나간다. 비슷한 말을 나란히 두지 않는다.
 *
 * 제목은 앱 이름이 아니라 말하는 이다. 알림에는 앱 이름이 따로 보인다.
 * 문구를 고칠 때는 이 배열만 바꾼다. 줄 수가 바뀌어도 고르는 방식은 그대로다.
 */
const MEAL_REMINDER_TITLE = "불꽃이";

const MEAL_REMINDER_BODIES = {
  lunch: [
    "점심시간이다! 오늘은 뭐 먹어?",
    "점심 뭐 먹는지 나도 알려줘!",
    "나도 배고파... 점심 한 줄만 적어주라",
    "점심 칸이 비어있네? 나 기다리는 중이야",
    "맛있는 거 먹어? 나만 빼고...",
  ],
  dinner: [
    "먹든 말든 상관없다고는 했지만... 알려주면 안돼?",
    "저녁 칸이 비었어. 이러다가 불 꺼지겠어",
    "벌써 저녁이네? 뭐 먹는지 알려줘!",
    "저녁 뭐 먹어? 나만 모르잖아...",
    "저녁 한 끼만 적어주라. 나 활활 타고 싶어",
  ],
};

/**
 * 날짜("YYYY-MM-DD", 서울 기준)로 그날 그 끼니의 문구를 고른다. 같은 날에는
 * 모두 같은 문구를 받고, 다음 날에는 다음 줄로 넘어간다. 무작위가 아니라서
 * 어느 날 어떤 문구가 나갔는지 날짜만으로 알 수 있다.
 *
 * @param {"lunch"|"dinner"} slotKey
 * @param {string} dateKey
 */
function mealReminderBodyFor(slotKey, dateKey) {
  const bodies = MEAL_REMINDER_BODIES[slotKey];
  const [y, m, d] = String(dateKey).split("-").map(Number);
  const dayNumber = Math.floor(Date.UTC(y, m - 1, d) / 86400000);
  if (!Number.isFinite(dayNumber)) return bodies[0];
  const n = bodies.length;
  return bodies[((dayNumber % n) + n) % n];
}

module.exports = {
  MEAL_REMINDER_TITLE,
  MEAL_REMINDER_BODIES,
  mealReminderBodyFor,
};
