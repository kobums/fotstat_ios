import Foundation
import Combine

@MainActor
final class AuthViewModel: ObservableObject {
    @Published var email = ""
    @Published var password = ""
    @Published var name = ""
    @Published var isLoading = false
    @Published var errorMessage: String?
    /// Apple 이메일로 이미 다른 계정이 있어 사용자에게 고르게 할 때의 상태. 있으면 선택 창을 띄운다.
    @Published var appleConflict: AppleEmailConflict?

    let appleCoordinator = AppleSignInCoordinator()

    /// 이메일이 겹친 Apple 로그인. "Apple로 새 계정 만들기"를 고르면 같은 자격 증명으로 다시 보낸다.
    struct AppleEmailConflict {
        let message: String
        let identityToken: String
        let authorizationCode: String
        let name: String
        let receivedAt: Date
    }

    /// authorizationCode 는 5분 안에 한 번만 쓸 수 있다(Apple). 이보다 오래 고민했으면 다시 받는다.
    /// 그대로 보내면 로그인은 되어도 Apple refresh token 을 못 받아, 계정 삭제 때 Apple 연결 해제가 빠진다.
    /// Debug 에서는 실행 인자 `-appleCredentialMaxAge 0` 으로 줄여 다시 받는 경로를 바로 시험할 수 있다.
    private static var appleCredentialMaxAge: TimeInterval {
        #if DEBUG
        if let override = UserDefaults.standard.object(forKey: "appleCredentialMaxAge") as? Double {
            return override
        }
        #endif
        return 4 * 60
    }

    /// 앞뒤 공백을 지운 이메일. 바뀌었을 때만 대입한다(칸에 보낸 값을 보여 준다).
    private func trimEmail() {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed != email { email = trimmed }
    }

    /// AuthResponse 처리 공통: 성공(code=="ok" + token + user)이면 세션을 저장하고 true,
    /// 실패면 errorMessage 를 설정하고 false. login/apple/guest/upgrade 가 공유한다.
    private func handleAuthResponse(_ response: AuthResponse, failMessage: String, isGuest: Bool = false) -> Bool {
        guard response.code == "ok", let token = response.token, let user = response.user else {
            errorMessage = AuthInput.localizedServerMessage(response.message) ?? failMessage
            return false
        }
        AuthManager.shared.save(token: token, refresh: response.refresh, user: user, isGuest: isGuest)
        return true
    }

    /// isLoading 가드를 두지 않는다: register() 가 isLoading 인 채로 이어서 부른다.
    func login() async {
        guard !email.isEmpty, !password.isEmpty else {
            errorMessage = "이메일과 비밀번호를 입력해주세요."
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let response = try await APIClient.shared.request(
                .login(email: email, passwd: password),
                responseType: AuthResponse.self
            )
            _ = handleAuthResponse(response, failMessage: "로그인에 실패했습니다.")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loginWithApple(identityToken: String, authorizationCode: String, name: String, createNewAccount: Bool = false) async {
        guard !isLoading else { return }
        // 자격 증명을 받은 시각(요청을 보내기 전). 응답을 기다린 시간도 만료 계산에 넣는다.
        let credentialReceivedAt = Date()
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let response = try await APIClient.shared.request(
                .appleLogin(identityToken: identityToken, authorizationCode: authorizationCode, name: name,
                            createNewAccount: createNewAccount),
                responseType: AuthResponse.self
            )
            if response.reason == "email_in_use", !createNewAccount {
                // 그 이메일로 다른 계정(비밀번호 계정 등)이 이미 있다. 자동으로 들어가지 않고 고르게 한다.
                appleConflict = AppleEmailConflict(
                    message: response.message
                        ?? "이 이메일로 가입한 계정이 이미 있습니다. 그 계정으로 로그인하거나, Apple로 새 계정을 만들 수 있습니다.",
                    identityToken: identityToken,
                    authorizationCode: authorizationCode,
                    name: name,
                    receivedAt: credentialReceivedAt
                )
                return
            }
            _ = handleAuthResponse(response, failMessage: "Apple 로그인에 실패했습니다.")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 이메일이 겹친 Apple 로그인에서 "Apple로 새 계정 만들기"를 골랐다.
    /// 오래 지나 자격 증명이 만료됐을 수 있으면 Apple 에 다시 받아서 보낸다. Apple 은 이름을 처음에만 주므로
    /// 다시 받은 자격 증명에 이름이 없으면 처음 받은 이름을 쓴다.
    func createSeparateAppleAccount(_ conflict: AppleEmailConflict) async {
        appleConflict = nil
        guard Date().timeIntervalSince(conflict.receivedAt) > Self.appleCredentialMaxAge else {
            await loginWithApple(identityToken: conflict.identityToken,
                                 authorizationCode: conflict.authorizationCode,
                                 name: conflict.name,
                                 createNewAccount: true)
            return
        }
        appleCoordinator.onCompletion = { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .success(let cred):
                    await self.loginWithApple(identityToken: cred.identityToken,
                                              authorizationCode: cred.authorizationCode,
                                              name: cred.name.isEmpty ? conflict.name : cred.name,
                                              createNewAccount: true)
                case .failure:
                    self.errorMessage = "Apple 인증에 실패했습니다. 'Apple로 계속하기'를 다시 눌러 주세요."
                }
            }
        }
        appleCoordinator.signIn()
    }

    /// 이메일이 겹친 Apple 로그인에서 "이메일로 로그인"을 골랐다. Apple 이 알려 준 이메일을 칸에 채운다.
    func useEmailLoginInstead(_ conflict: AppleEmailConflict) {
        appleConflict = nil
        if let appleEmail = AuthInput.emailInAppleIdentityToken(conflict.identityToken),
           !appleEmail.hasSuffix("@privaterelay.appleid.com") {
            email = appleEmail
            password = ""
        }
    }

    func continueAsGuest() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let response = try await APIClient.shared.request(
                .guest(),
                responseType: AuthResponse.self
            )
            _ = handleAuthResponse(response, failMessage: "게스트 시작에 실패했습니다.", isGuest: true)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Converts the current guest account into a full account in place,
    /// keeping all data. Returns true on success so the caller can dismiss.
    func upgradeAccount() async -> Bool {
        trimEmail()
        guard !email.isEmpty, !password.isEmpty else {
            errorMessage = "이메일과 비밀번호를 입력해주세요."
            return false
        }
        if let message = signupInputError() {
            errorMessage = message
            return false
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let response = try await APIClient.shared.request(
                .upgradeAccount(email: email, password: password, name: name),
                responseType: AuthResponse.self
            )
            return handleAuthResponse(response, failMessage: "가입에 실패했습니다.", isGuest: false)
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// 가입·업그레이드 입력을 서버와 같은 규칙으로 미리 검사한다. 문제가 없으면 nil.
    private func signupInputError() -> String? {
        if !AuthInput.isValidAccountEmail(email) { return AuthInput.invalidEmailMessage }
        if !AuthInput.isValidPassword(password) { return AuthInput.passwordTooLongMessage }
        if !AuthInput.isValidUserName(name.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return AuthInput.nameTooLongMessage
        }
        return nil
    }

    func register() async {
        trimEmail()
        guard !email.isEmpty, !password.isEmpty, !name.isEmpty else {
            errorMessage = "모든 항목을 입력해주세요."
            return
        }
        if let message = signupInputError() {
            errorMessage = message
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            let response = try await APIClient.shared.request(
                .register(email: email, password: password, name: name),
                responseType: CodeResponse.self
            )
            guard response.code == "ok" else {
                // 서버가 거절한 이유(이미 사용 중인 이메일 등)를 보여 준다.
                errorMessage = AuthInput.localizedServerMessage(response.message) ?? "회원가입에 실패했습니다."
                return
            }
            await login()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
