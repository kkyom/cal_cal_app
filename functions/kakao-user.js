// 카카오 로그인으로 만드는 Firebase 사용자. index.js의 kakaoSignIn과 test/가 함께 쓴다.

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

module.exports = { trustedKakaoEmail, createKakaoUser };
