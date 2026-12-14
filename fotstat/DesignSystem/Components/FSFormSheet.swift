import SwiftUI

/// 폼 시트 상단 헤더: 왼쪽 "취소"(시트 닫기) · 가운데 제목 · 오른쪽 저장 버튼.
/// 기록·경기·선수·인바디·훈련·참석 폼 시트마다 복붙돼 있던 HStack 을 한곳에 모은다.
struct FSSheetHeader<Trailing: View>: View {
    let title: String
    /// 헤더 아래 여백 — 바로 아래 내용에 따라 화면마다 다르다.
    var bottomPadding: CGFloat = 32
    @ViewBuilder let trailing: () -> Trailing
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fsTheme) private var t

    var body: some View {
        HStack {
            Button { dismiss() } label: {
                Text("취소").foregroundColor(t.textSec)
            }
            Spacer()
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(t.text)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 24)
        .padding(.top, 20)
        .padding(.bottom, bottomPadding)
    }
}

/// 폼 입력 칸 공통 모양: 높이 52 + bgElev 배경 + 10 라운드 + 얇은 line 테두리.
/// 텍스트 필드·DatePicker·폼 하단 삭제 버튼이 같은 상자를 쓴다.
struct FSFieldBoxModifier: ViewModifier {
    @Environment(\.fsTheme) private var t

    func body(content: Content) -> some View {
        content
            .frame(height: 52)
            .background(t.bgElev)
            .cornerRadius(10)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(t.line, lineWidth: 0.5))
    }
}

extension View {
    /// 폼 입력 칸 상자(height 52 + bgElev + cornerRadius 10 + line stroke).
    func fsFieldBox() -> some View { modifier(FSFieldBoxModifier()) }
}
