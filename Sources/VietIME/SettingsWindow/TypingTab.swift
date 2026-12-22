import SwiftUI
import TelexEngine

/// macOS English dictionary verdict, same as the one the key handler uses.
func systemDictionaryKnows(_ word: String) -> Bool {
    SpellCheck.isEnglish(word)
}

/// Why the word came out as it did, in the words of the "Thử gõ" table.
func reasonText(_ word: TypingBuffer.ReplayedWord) -> String {
    let raw = word.raw, result = word.text
    guard let reason = word.reason else { return "Dài quá \(TypingBuffer.maxKeys) phím, giữ nguyên" }
    switch reason {
    case .unchanged: return "Giữ nguyên"
    case .vietnamese:
        return systemDictionaryKnows(raw) ? "Trùng âm tiết tiếng Việt" : "Âm tiết tiếng Việt hợp lệ"
    case .userEnglishWord: return "Trong danh sách từ tiếng Anh"
    case .notVietnamese: return "Không phải âm tiết tiếng Việt, giữ nguyên"
    case .collapsedByDictionary:
        return "Bỏ “\(firstDifference(raw, result))” gõ đúp vì “\(result)” có trong từ điển"
    case .collapsedByImpossibleDouble:
        let run = repeatedRun(in: raw, around: Telex.cancelledKeys(in: raw).impossible.first)
        return "Có “\(run)”, tiếng Anh không viết vậy nên bỏ hết phím gõ đúp"
    case .keptByDictionary:
        let run = repeatedRun(in: raw, around: Telex.cancelledKeys(in: raw).all.first)
        return "Giữ “\(run)” vì “\(result)” có trong từ điển"
    case .restoreDisabled: return "Đã tắt tự trả về tiếng Anh"
    }
}

/// The first key of `raw` that `result` dropped: "s" for pussh → push.
private func firstDifference(_ raw: String, _ result: String) -> String {
    let a = Array(raw.lowercased()), b = Array(result.lowercased())
    let i = zip(a, b).prefix { $0 == $1 }.count
    return i < a.count ? String(a[i]) : ""
}

/// The run of one repeated key around the key at `offset` in `raw`: "ss" for the
/// "s" that cancelled the tone in "success", "ddd" for the last "d" of "ddd".
/// Taken from the engine's cancelled keys, not from the first run in the word,
/// which would say "cc" for "success".
private func repeatedRun(in raw: String, around offset: Int?) -> String {
    let chars = raw.map { Character($0.lowercased()) }
    guard let offset, chars.indices.contains(offset) else { return "" }
    var start = offset
    var end = offset
    while start > 0, chars[start - 1] == chars[offset] { start -= 1 }
    while end + 1 < chars.count, chars[end + 1] == chars[offset] { end += 1 }
    return String(chars[start...end])
}

struct TypingTab: View {
    @ObservedObject var settings = Settings.shared
    @State private var sample = "pussh class wworrktrree thuowr this"

    var body: some View {
        SettingsPage {
            SettingsSection(title: "Kiểu gõ") {
                SettingsRow(title: "Kiểu gõ") {
                    Picker("Kiểu gõ", selection: .constant("Telex")) {
                        Text("Telex").tag("Telex")
                    }
                    .labelsHidden()
                    .fixedSize()
                    .help("Hiện chỉ có Telex")
                }
                RowDivider()
                SettingsRow(title: "Đặt dấu") {
                    Picker("Đặt dấu", selection: $settings.toneStyle) {
                        Text("Kiểu mới: hoà, thuý").tag(ToneStyle.modern)
                        Text("Kiểu cũ: hòa, thúy").tag(ToneStyle.classic)
                    }
                    .labelsHidden()
                    .pickerStyle(.radioGroup)
                    .horizontalRadioGroupLayout()
                    .fixedSize()
                }
            }
            SettingsSection(title: "Gõ lẫn tiếng Anh") {
                SettingsRow(title: "Tự trả về từ tiếng Anh",
                            subtitle: "Gõ google rồi bấm cách thì ra google, không ra gôgle") {
                    SettingsSwitch(label: "Tự trả về từ tiếng Anh", isOn: $settings.restoreEnglish)
                }
                RowDivider()
                SettingsRow(title: "Hiểu gõ đúp kiểu Unikey",
                            subtitle: "pussh ra push, classs ra class. Dùng từ điển tiếng Anh của macOS") {
                    SettingsSwitch(label: "Hiểu gõ đúp kiểu Unikey", isOn: $settings.unikeyDoubleKeys)
                }
                .modifier(NeedsRestoreEnglish(settings: settings))
                RowDivider()
                SettingsRow(title: "Hiện tiếng Anh ngay khi đang gõ",
                            subtitle: "Không chờ dấu cách: gõ tới chữ h của push là thấy push, không thấy púh",
                            badge: "Thử nghiệm") {
                    SettingsSwitch(label: "Hiện tiếng Anh ngay khi đang gõ", isOn: $settings.livePreview)
                }
                .modifier(NeedsRestoreEnglish(settings: settings))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Thử gõ").font(.system(size: 13, weight: .semibold)).padding(.leading, 4)
                SettingsBox {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("pussh class wworrktrree thuowr this", text: $sample)
                            .textFieldStyle(SettingsFieldStyle())
                            .autocorrectionDisabled()
                            .accessibilityLabel("Thử gõ")
                        TryTypingTable(sample: sample, settings: settings)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
            }
        }
    }
}

/// Greys out an option that does nothing while "Tự trả về từ tiếng Anh" is off.
private struct NeedsRestoreEnglish: ViewModifier {
    @ObservedObject var settings: Settings

    func body(content: Content) -> some View {
        content
            .disabled(!settings.restoreEnglish)
            .opacity(settings.restoreEnglish ? 1 : 0.5)
            .help(settings.restoreEnglish ? "" : "Cần bật “Tự trả về từ tiếng Anh”")
    }
}

private struct TryTypingTable: View {
    let sample: String
    @ObservedObject var settings: Settings

    private var words: [String] {
        Array(sample.split(whereSeparator: \.isWhitespace).prefix(30).map(String.init))
    }

    var body: some View {
        let config = settings.typingConfig()
        if words.isEmpty {
            Text("Gõ phím Telex thô vào ô trên để xem VietIME xử lý từng từ ra sao.")
                .font(.system(size: 11.5))
                .foregroundColor(SettingsPalette.secondary)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                row(Text("Phím gõ"), Text("Ra"), Text("Vì sao"))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(SettingsPalette.secondary)
                    .padding(.bottom, 4)
                ForEach(Array(words.enumerated()), id: \.offset) { _, raw in
                    let result = TypingBuffer.replay(raw, config)
                    let why = reasons(result.words)
                    RowDivider()
                    row(
                        Text(raw).font(.mono(12.5)).foregroundColor(SettingsPalette.body),
                        Text(result.text).font(.mono(12.5, weight: .semibold)),
                        HStack(spacing: 10) {
                            Text(why).foregroundColor(SettingsPalette.body).help(why)
                            if let word = result.words.first(where: { $0.text != $0.raw && systemDictionaryKnows($0.raw) }) {
                                Button("Giữ tiếng Anh") { settings.addEnglishWord(word.raw) }
                                    .buttonStyle(.link)
                                    .font(.system(size: 12.5, weight: .semibold))
                            }
                        }
                    )
                    .font(.system(size: 12.5))
                    .frame(height: 28)
                }
            }
        }
    }

    /// "Vieetj-Nam" is two words to VietIME; a row explains the ones that aren't
    /// plain "Giữ nguyên", each reason once.
    private func reasons(_ words: [TypingBuffer.ReplayedWord]) -> String {
        var texts: [String] = []
        for word in words where word.reason != .unchanged {
            let text = reasonText(word)
            if !texts.contains(text) { texts.append(text) }
        }
        return texts.isEmpty ? "Giữ nguyên" : texts.joined(separator: "; ")
    }

    private func row(_ keys: some View, _ output: some View, _ why: some View) -> some View {
        HStack(spacing: 12) {
            keys.lineLimit(1).frame(width: 120, alignment: .leading)
            output.lineLimit(1).frame(width: 90, alignment: .leading)
            why.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
