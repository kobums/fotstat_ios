import SwiftUI

struct PlayerFormView: View {
    let title: String
    var initialName: String = ""
    var initialNumber: Int? = nil
    var initialPos: String? = nil
    var initialBirthdate: String? = nil
    let onSave: (String, Int?, String?, String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.fsTheme) var t
    @State private var name: String
    @State private var numberText: String
    @State private var pos: String?
    @State private var birthDate: Date
    @State private var hasBirthdate: Bool

    private let positions = ["GK", "CB", "LB", "RB", "CDM", "CM", "CAM", "LW", "RW", "ST"]

    init(title: String, initialName: String = "", initialNumber: Int? = nil,
         initialPos: String? = nil, initialBirthdate: String? = nil,
         onSave: @escaping (String, Int?, String?, String?) -> Void) {
        self.title = title
        self.initialName = initialName
        self.initialNumber = initialNumber
        self.initialPos = initialPos
        self.initialBirthdate = initialBirthdate
        self.onSave = onSave
        _name = State(initialValue: initialName)
        _numberText = State(initialValue: initialNumber.map { "\($0)" } ?? "")
        _pos = State(initialValue: initialPos)
        let parsed = initialBirthdate.flatMap { DateFormats.day.date(from: $0) }
        _birthDate = State(initialValue: parsed ?? Calendar.current.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? Date())
        _hasBirthdate = State(initialValue: parsed != nil)
    }

    private var birthdateString: String? {
        hasBirthdate ? DateFormats.day.string(from: birthDate) : nil
    }

    var body: some View {
        ZStack {
            t.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                // 헤더
                FSSheetHeader(title: title) {
                    FSSaveButton(isSaving: false, isEnabled: !name.isEmpty) {
                        onSave(name, Int(numberText), pos, birthdateString)
                        dismiss()
                    }
                }

                VStack(spacing: 12) {
                    // 이름
                    TextField("선수 이름", text: $name)
                        .font(.system(size: 16))
                        .foregroundColor(t.text)
                        .padding(.horizontal, 16)
                        .fsFieldBox()
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)

                    // 등번호
                    TextField("등번호 (선택)", text: $numberText)
                        .font(.system(size: 16))
                        .foregroundColor(t.text)
                        .padding(.horizontal, 16)
                        .fsFieldBox()
                        .keyboardType(.numberPad)

                    // 포지션
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(positions, id: \.self) { p in
                                Button { pos = (pos == p ? nil : p) } label: {
                                    Text(p)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(pos == p ? .white : t.textSec)
                                        .padding(.horizontal, 12).padding(.vertical, 7)
                                        .background(pos == p ? t.accent : t.bgElev)
                                        .cornerRadius(8)
                                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(t.line, lineWidth: 0.5))
                                }
                            }
                        }
                    }

                    // 생년월일 (선택)
                    HStack {
                        Text("생년월일")
                            .font(.system(size: 16))
                            .foregroundColor(t.text)
                        Spacer()
                        if hasBirthdate {
                            DatePicker("", selection: $birthDate, in: ...Date(), displayedComponents: .date)
                                .labelsHidden()
                                .environment(\.locale, Locale(identifier: "ko_KR"))
                            Button { hasBirthdate = false } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(t.textTer)
                            }
                        } else {
                            Button { hasBirthdate = true } label: {
                                Text("추가")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundColor(t.accent)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .fsFieldBox()
                }
                .padding(.horizontal, 24)

                Spacer()
            }
        }
    }
}
