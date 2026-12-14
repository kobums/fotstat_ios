import Foundation

/// 앱 전역에서 재사용하는 날짜 포맷터. 로캘 영향을 받지 않도록 en_US_POSIX 로 고정해
/// 백엔드 형식("yyyy-MM-dd", "yyyy-MM-dd HH:mm:ss")을 파싱·생성한다. DateFormatter 는
/// 생성 비용이 크므로 static 캐시로 공유한다.
enum DateFormats {
    /// 날짜만: "yyyy-MM-dd"
    static let day: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    /// 날짜+시간: "yyyy-MM-dd HH:mm:ss" (백엔드 datetime)
    static let dateTime: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    // MARK: - 화면 표시용
    // 리스트 셀·카드마다 새로 만들지 않도록 여기서 한 번만 만든다. 한글 요일·오전/오후가
    // 들어가는 형식은 ko_KR 로 고정하고, 숫자만 있는 형식은 기기 로캘을 그대로 쓴다.

    /// "19:00"
    static let hourMinute = display("HH:mm")
    /// "06/01" — 경기 목록 행
    static let monthDaySlash = display("MM/dd")
    /// "26.06.01" — 기간 필터 버튼
    static let shortDay = display("yy.MM.dd")
    /// "2026.06.01 · 19:00" — 경기 상세 헤더
    static let dotDateTime = display("yyyy.MM.dd · HH:mm")
    /// "6월 1일 (월) · 19:00" — 다음 경기·훈련 행·참석 체크
    static let koDayTime = display("M월 d일 (E) · HH:mm", korean: true)
    /// "6월 1일 (월) 오후 7:00" — 리포트 경기 카드
    static let koDayAmPmTime = display("M월 d일 (E) a h:mm", korean: true)
    /// "6월 1일 일정" — 홈 선택 날짜 섹션 제목
    static let koDaySchedule = display("M월 d일 일정", korean: true)
    /// "2026년 6월" — 홈 캘린더 월 제목
    static let koYearMonth = display("yyyy년 M월", korean: true)

    private static func display(_ format: String, korean: Bool = false) -> DateFormatter {
        let f = DateFormatter()
        f.dateFormat = format
        if korean { f.locale = Locale(identifier: "ko_KR") }
        return f
    }
}

extension Date {
    /// 오늘(로컬 캘린더)을 "yyyy-MM-dd" 문자열로.
    static var todayYMD: String { DateFormats.day.string(from: Date()) }
}

extension StringProtocol {
    /// 날짜/일시 문자열의 앞 10자("yyyy-MM-dd"). 형식이 고정폭이라 문자열 비교에 안전.
    var dayPrefix: String { String(prefix(10)) }
}
