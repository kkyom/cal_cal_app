/**
 * 하루 기록 리마인더 푸시의 문구. 불꽃이가 직접 말하는 반말이다.
 *
 * 저녁 8시까지 그날 기록이 없는 사람에게만 가므로, "기록 안 한 날 저녁"에
 * 맞는 세기로 조른다. 기록하면 바로 풀리는 압박만 건다.
 * - 쓰지 않는 말: 몸·외모, 실망·화, 명령("그만 먹어"), 어제 일을 끄는 말.
 * - 반말의 "~줘"·"~주라"는 붙여 쓴다("알려줘", "적어주라").
 * - "먹든 말든"은 앱 이름을 받아치는 말이라 한 줄에만 둔다. 줄마다 넣으면
 *   금방 질린다.
 *
 * 제목은 앱 이름이 아니라 말하는 이다. 알림에는 앱 이름이 따로 보인다.
 * 문구를 고칠 때는 이 배열만 바꾼다. 줄 수가 바뀌어도 고르는 방식은 그대로다.
 */
const DAILY_REMINDER_TITLE = "불꽃이";

const DAILY_REMINDER_BODIES = [
  "먹든 말든 상관없다고는 했지만... 알려주면 안돼?",
  "오늘 기록 아직이야. 이러다가 불 꺼지겠어",
  "나 아직 불 못 붙었어... 한 끼만 적어주라",
  "하루가 다 가는데, 한 줄도 없네?",
  "저녁까지 조용하네. 뭐 먹었는지 알려줘!",
];

/**
 * 날짜("YYYY-MM-DD", 서울 기준)로 그날의 문구를 고른다. 같은 날에는 모두
 * 같은 문구를 받고, 다음 날에는 다음 줄로 넘어간다. 무작위가 아니라서
 * 어느 날 어떤 문구가 나갔는지 날짜만으로 알 수 있다.
 */
function dailyReminderBodyFor(dateKey) {
  const [y, m, d] = String(dateKey).split("-").map(Number);
  const dayNumber = Math.floor(Date.UTC(y, m - 1, d) / 86400000);
  if (!Number.isFinite(dayNumber)) return DAILY_REMINDER_BODIES[0];
  const n = DAILY_REMINDER_BODIES.length;
  return DAILY_REMINDER_BODIES[((dayNumber % n) + n) % n];
}

module.exports = {
  DAILY_REMINDER_TITLE,
  DAILY_REMINDER_BODIES,
  dailyReminderBodyFor,
};
