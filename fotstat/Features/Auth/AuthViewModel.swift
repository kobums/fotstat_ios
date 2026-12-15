import Foundation
import Combine

@MainActor
final class AuthViewModel: ObservableObject {
    @Published var email = ""
    @Published var password = ""
    @Published var name = ""
    @Published var isLoading = false
    @Published var errorMessage: String?
    /// Apple 이메일로 이미 다른 계정이 있어 사용자에게 고르게 할 때 띄우는 안내.
    @Published var appleEmailConflictMessage: String?

    let appleCoordinator = AppleSignInCoordinator()

    /// 고르기를 기다리는 Apple 로그인. "Apple로 새 계정 만들기"를 고르면 같은 자격 증명으로 다시 보낸다.
    private var pendingAppleLogin: (identityToken: String, authorizationCode: String, name: String)?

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
                // 그 이메일로 비밀번호 계정이 이미 있다. 자동으로 들어가지 않고 고르게 한다.
                pendingAppleLogin = (identityToken, authorizationCode, name)
                appleEmailConflictMessage = response.message
                    ?? "이 이메일로 가입한 계정이 이미 있습니다. 이메일과 비밀번호로 로그인하거나, Apple로 새 계정을 만들 수 있습니다."
                return
            }
            _ = handleAuthResponse(response, failMessage: "Apple 로그인에 실패했습니다.")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 이메일이 겹친 Apple 로그인에서 "Apple로 새 계정 만들기"를 골랐다.
    func createSeparateAppleAccount() async {
        guard let pending = pendingAppleLogin else { return }
        pendingAppleLogin = nil
        await loginWithApple(identityToken: pending.identityToken,
                             authorizationCode: pending.authorizationCode,
                             name: pending.name,
                             createNewAccount: true)
    }

    /// 이메일이 겹친 Apple 로그인에서 "이메일로 로그인"이나 취소를 골랐다.
    func cancelAppleEmailConflict() {
        pendingAppleLogin = nil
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
        email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty, !password.isEmpty else {
            errorMessage = "이메일과 비밀번호를 입력해주세요."
            return false
        }
        guard AuthInput.isValidAccountEmail(email) else {
            errorMessage = "이메일 형식을 확인해 주세요. (영문·숫자, @ 하나, : 없이)"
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

    func register() async {
        email = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty, !password.isEmpty, !name.isEmpty else {
            errorMessage = "모든 항목을 입력해주세요."
            return
        }
        guard AuthInput.isValidAccountEmail(email) else {
            errorMessage = "이메일 형식을 확인해 주세요. (영문·숫자, @ 하나, : 없이)"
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
