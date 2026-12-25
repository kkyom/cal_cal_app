// 카카오 토큰 확인과 그 사용자의 Firebase 계정 만들기. index.js의 kakaoSignIn과
// test/가 함께 쓴다.

// 카카오 디벨로퍼스의 우리 앱 ID(앱 키와 달리 비밀이 아니다). 앱을 새로 만들어
// 옮기면 함께 바꾼다. 틀리면 카카오 로그인이 모두 막힌다.
const KAKAO_APP_ID = 1531129;

const KAKAO_API_URL = "https://kapi.kakao.com";

/**
 * 앱이 보낸 카카오 액세스 토큰을 확인하고 카카오 사용자 정보를 돌려준다. 토큰이
 * 유효하지 않거나 우리 앱에서 발급된 것이 아니면 던진다.
 *
 * 사용자 정보 조회는 어느 앱의 토큰이든 유효하기만 하면 성공한다. 그래서 토큰을
 * 발급한 앱도 따로 본다. [http]는 axios이고, 테스트가 바꿔 넣는다.
 */
async function fetchKakaoUser(http, accessToken) {
  const get = async (path) => {
    const response = await http.get(`${KAKAO_API_URL}${path}`, {
      headers: { Authorization: `Bearer ${accessToken}` },
      timeout: 15000,
      validateStatus: () => true,
    });
    if (response.status !== 200) {
      throw new Error(`카카오 조회 실패 (${path}, ${response.status})`);
    }
    return response.data;
  };
  const [tokenInfo, user] = await Promise.all([
    get("/v1/user/access_token_info"),
    get("/v2/user/me"),
  ]);
  if (tokenInfo?.app_id !== KAKAO_APP_ID) {
    throw new Error(`다른 카카오 앱의 토큰 (app_id ${tokenInfo?.app_id})`);
  }
  return user;
}

/**
 * 계정에 넣어도 되는 카카오 이메일. 유효하고 인증된 것만 돌려주고, 아니면 undefined.
 *
 * Firebase는 이메일이 같은 계정을 하나로 본다. 인증하지 않은 이메일을 넣으면, 그
 * 이메일의 진짜 주인이 나중에 Google로 로그인할 때 이 카카오 계정으로 들어온다.
 */
function trustedKakaoEmail(kakaoAccount) {
  if (kakaoAccount?.is_email_valid !== true) return undefined;
  if (kakaoAccount?.is_email_verified !== true) return undefined;
  return kakaoAccount.email || undefined;
}

/**
 * 카카오 사용자의 Firebase 계정을 만든다.
 *
 * 같은 이메일의 계정이 이미 있으면(예: Google로 먼저 가입) 이메일 없이 만든다.
 * 그러지 않으면 그 사용자는 카카오로 로그인할 수 없다.
 */
async function createKakaoUser(auth, { uid, kakaoAccount }) {
  const email = trustedKakaoEmail(kakaoAccount);
  const profile = {
    uid,
    displayName: kakaoAccount?.profile?.nickname || undefined,
  };
  try {
    await auth.createUser({ ...profile, email });
  } catch (error) {
    if (!email || error?.code !== "auth/email-already-exists") throw error;
    await auth.createUser(profile);
  }
}

module.exports = {
  KAKAO_APP_ID,
  fetchKakaoUser,
  trustedKakaoEmail,
  createKakaoUser,
};
