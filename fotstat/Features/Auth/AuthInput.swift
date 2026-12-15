import Foundation

/// 가입·로그인 입력 검사와 서버 오류 문구. 서버(fotstat_go)와 같은 규칙을 쓴다.
enum AuthInput {
    /// 서버 `models.IsValidAccountEmail` 과 같은 규칙: ASCII 출력 문자만, '@' 가 정확히 하나(앞뒤에 글자),
    /// ':' 없음, 255바이트 이하. 서버가 거절할 이메일을 보내기 전에 알려 준다.
    static func isValidAccountEmail(_ email: String) -> Bool {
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

    /// 서버가 영어로 주는 오류 문구를 화면용 한국어로 바꾼다. 모르는 문구는 그대로 보여 준다.
    static func localizedServerMessage(_ message: String?) -> String? {
        guard let message, !message.isEmpty else { return nil }
        switch message {
        case "email already in use": return "이미 사용 중인 이메일입니다."
        case "invalid email": return "사용할 수 없는 이메일입니다. 이메일 형식을 확인해 주세요."
        case "password is required": return "비밀번호를 입력해 주세요."
        case "password too long (max 72 bytes)": return "비밀번호는 72바이트(한글 24자)까지 쓸 수 있습니다."
        case "user not found", "wrong password": return "이메일 또는 비밀번호가 맞지 않습니다."
        case "name is required": return "이름을 입력해 주세요."
        case "name is too long": return "이름은 100자까지 쓸 수 있습니다."
        default: return message
        }
    }
}
