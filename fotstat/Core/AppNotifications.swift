import Foundation

/// 화면 사이 재조회 알림. 한 탭에서 데이터를 바꾸면 다른 탭·목록이 이 알림을 받아
/// 다시 불러오거나 로컬에 반영한다. 이름 문자열("fotstat.*")은 그대로 유지한다.
extension Notification.Name {
    /// 선수 삭제 시 부상 명단·통계 등 다른 탭 화면이 재조회하도록 알림
    static let playerDeleted = Notification.Name("fotstat.playerDeleted")
    /// 선수 정보 수정 시 선수단 목록 등 다른 화면이 재조회하도록 알림
    static let playerChanged = Notification.Name("fotstat.playerChanged")
    /// 경기 상세 화면에서 경기가 삭제되면 목록 화면이 로컬 반영하도록 알림
    static let matchDeleted = Notification.Name("fotstat.matchDeleted")
    /// 부상 등록·수정·삭제 시 홈 부상 섹션·통계 등 다른 탭 화면이 재조회하도록 알림
    static let injuryChanged = Notification.Name("fotstat.injuryChanged")
    /// 훈련·참석 변경 시 홈 달력 등 다른 탭 화면이 재조회하도록 알림
    static let trainingChanged = Notification.Name("fotstat.trainingChanged")
}
