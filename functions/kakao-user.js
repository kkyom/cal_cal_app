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

/**
 * 이미 있는 카카오 계정의 이메일이 지금 카카오에서 인증된 이메일이 아니면 지운다.
 * 지웠으면 true.
 *
 * 예전에는 인증 여부를 보지 않고 이메일을 넣었다. 카카오가 인증 여부를 알려 주는
 * 때는 로그인할 때뿐이라 그때마다 견준다. 다른 로그인 수단이 이어진 계정은 그쪽
 * 이메일일 수 있어 건드리지 않는다.
 */
async function removeUntrustedEmail(user, { kakaoAccount, removeEmail }) {
  if (!user.email || user.providerData.length > 0) return false;
  // Firebase는 이메일을 소문자로 저장한다.
  const trusted = trustedKakaoEmail(kakaoAccount)?.toLowerCase();
  if (user.email.toLowerCase() === trusted) return false;
  await removeEmail(user.uid);
  return true;
}

/**
 * Firebase 계정의 이메일을 지운다. Admin SDK의 updateUser는 이메일을 바꿀 수만
 * 있고 지우지 못해 REST API를 바로 부른다. [http]는 axios이고, 테스트가 바꿔 넣는다.
 *
 * [emulatorHost]가 있으면 Auth 에뮬레이터로 보낸다. 계정은 에뮬레이터에서 읽고
 * 이메일은 운영에서 지우는 일을 막는다.
 */
async function deleteAuthEmail(
  http,
  { projectId, accessToken, uid, emulatorHost }
) {
  const api = "identitytoolkit.googleapis.com/v1";
  const base = emulatorHost ? `http://${emulatorHost}/${api}` : `https://${api}`;
  // 에뮬레이터는 "owner"를 관리자 토큰으로 받는다.
  const token = emulatorHost ? "owner" : accessToken;
  await http.post(
    `${base}/projects/${projectId}/accounts:update`,
    { localId: uid, deleteAttribute: ["EMAIL"] },
    { headers: { Authorization: `Bearer ${token}` }, timeout: 5000 }
  );
}

module.exports = {
  KAKAO_APP_ID,
  fetchKakaoUser,
  trustedKakaoEmail,
  createKakaoUser,
  removeUntrustedEmail,
  deleteAuthEmail,
};
