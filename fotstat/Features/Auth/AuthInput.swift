import Foundation

/// 가입·로그인 입력 검사와 서버 오류 문구. 서버(fotstat_go)와 같은 규칙을 쓴다.
/// 순수 함수라 MainActor 에 묶지 않는다(프로젝트 기본 격리가 MainActor).
enum AuthInput {
    nonisolated static let invalidEmailMessage = "이메일 형식을 확인해 주세요. (공백·한글·':' 없이, '@' 하나)"
    nonisolated static let passwordTooLongMessage = "비밀번호는 72바이트(한글 24자)까지 쓸 수 있습니다."
    nonisolated static let nameTooLongMessage = "이름은 100자까지 쓸 수 있습니다."

    /// 서버 `models.IsValidAccountEmail` 과 같은 규칙: ASCII 출력 문자만, '@' 가 정확히 하나(앞뒤에 글자),
    /// ':' 없음, 255바이트 이하. 서버가 거절할 이메일을 보내기 전에 알려 준다.
    nonisolated static func isValidAccountEmail(_ email: String) -> Bool {
        let bytes = Array(email.utf8)
        guard !bytes.isEmpty, bytes.count <= 255 else { return false }
        var at: Int?
        for (i, b) in bytes.enumerated() {
            if b <= 0x20 || b > 0x7E || b == UInt8(ascii: ":") { return false }
            if b == UInt8(ascii: "@") {
                if at != nil { return false }
                at = i
            }
        }
        guard let at else { return false }
        return at > 0 && at < bytes.count - 1
    }

    /// 서버 bcrypt 한도(72바이트)
    nonisolated static func isValidPassword(_ password: String) -> Bool {
        password.utf8.count <= 72
    }

    /// 서버 `models.IsValidUserName` 과 같은 한도(유니코드 스칼라 100개, Go 의 rune 수)
    nonisolated static func isValidUserName(_ name: String) -> Bool {
        name.unicodeScalars.count <= 100
    }

    /// 서버가 영어로 주는 오류 문구를 화면용 한국어로 바꾼다. 모르는 영어 문구(내부 오류 등)는 nil 을 돌려
    /// 호출부의 일반 문구를 쓰게 하고, 서버가 한국어로 준 문구는 그대로 보여 준다.
    nonisolated static func localizedServerMessage(_ message: String?) -> String? {
        guard let message, !message.isEmpty else { return nil }
        switch message {
        case "email already in use": return "이미 사용 중인 이메일입니다."
        case "invalid email": return invalidEmailMessage
        case "password is required": return "비밀번호를 입력해 주세요."
        case "password too long (max 72 bytes)": return passwordTooLongMessage
        case "user not found", "wrong password":
            return "이메일 또는 비밀번호가 맞지 않습니다. Apple로 가입했다면 'Apple로 계속하기'를 눌러 주세요."
        case "name is required": return "이름을 입력해 주세요."
        case "name is too long": return nameTooLongMessage
        default:
            return message.unicodeScalars.allSatisfy(\.isASCII) ? nil : message
        }
    }

    /// Apple identityToken(JWT) 본문의 email. 화면에 채워 주는 용도로만 쓴다(검증은 서버가 한다).
    nonisolated static func emailInAppleIdentityToken(_ token: String) -> String? {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, !parts[1].isEmpty else { return nil }
        var payload = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while payload.count % 4 != 0 { payload += "=" }
        guard let data = Data(base64Encoded: payload),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let email = object["email"] as? String, !email.isEmpty else { return nil }
        return email
    }
}
