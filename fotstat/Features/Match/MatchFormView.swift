import SwiftUI

struct MatchFormView: View {
    let onSave: (String, Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.fsTheme) var t
    @State private var awayName = ""
    @State private var matchDate = Date()

    var body: some View {
        ZStack {
            t.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                FSSheetHeader(title: "경기 추가") {
                    FSSaveButton(isSaving: false, isEnabled: !awayName.isEmpty) {
                        onSave(awayName, matchDate)
                        dismiss()
                    }
                }

                VStack(spacing: 12) {
                    TextField("상대팀 이름", text: $awayName)
                        .font(.system(size: 16))
                        .foregroundColor(t.text)
                        .padding(.horizontal, 16)
                        .fsFieldBox()
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                    DatePicker("경기 일시", selection: $matchDate, displayedComponents: [.date, .hourAndMinute])
                        .padding(.horizontal, 16)
                        .fsFieldBox()
                        .foregroundColor(t.text)
                }
                .padding(.horizontal, 24)

                Spacer()
            }
        }
    }
}
