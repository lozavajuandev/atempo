import SwiftUI
import AtempoCore

func focusTime(_ minutes: Int) -> String {
    let hours = minutes / 60, rest = minutes % 60
    if hours == 0 { return "\(rest) min" }
    return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
}

/// Where the rest of the day's focus came from, in words that fit after "en" and "on".
func elsewhereName(_ others: [DeviceMetrics]) -> String {
    switch Set(others.map(\.platform)) {
    case ["mac"]: return rhythmText("tu Mac", "your Mac")
    case ["iphone"]: return rhythmText("tu iPhone", "your iPhone")
    default: return rhythmText("otros dispositivos", "other devices")
    }
}

/// Today's focus on every device, with this one first.
struct DayProgress: View {
    let value: DailyFocus
    let elsewhere: String

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if value.reference > 0 || value.elsewhere > 0 {
                GeometryReader { proxy in
                    let whole = Double(max(value.reference, value.minutes, 1))
                    let here = proxy.size.width * Double(value.here) / whole
                    let other = proxy.size.width * Double(value.elsewhere) / whole
                    ZStack(alignment: .leading) {
                        Rectangle().fill(AtempoTheme.line)
                        HStack(spacing: 0) {
                            Rectangle().fill(AtempoTheme.accent).frame(width: here)
                            Rectangle().fill(AtempoTheme.focus).frame(width: other)
                        }
                    }.clipShape(Capsule())
                }.frame(height: 5).accessibilityHidden(true)
            }
            if value.elsewhere > 0 {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 18) { legend }
                    VStack(alignment: .leading, spacing: 4) { legend }
                }
            }
            if value.reached {
                Text(rhythmText("Ya te has dedicado este tiempo. Puedes descansar cuando quieras.",
                                "You made time for yourself today. Take a break when you’re ready."))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var legend: some View {
        part(rhythmText("\(focusTime(value.here)) aquí", "\(focusTime(value.here)) here"), AtempoTheme.accent)
        part(rhythmText("\(focusTime(value.elsewhere)) en \(elsewhere)", "\(focusTime(value.elsewhere)) on \(elsewhere)"), AtempoTheme.focus)
    }
    private func part(_ text: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 6, height: 6).accessibilityHidden(true)
            Text(text).monospacedDigit().fixedSize()
        }
    }
}

extension DailyFocus {
    var label: String {
        reference == 0 ? focusTime(minutes)
            : rhythmText("\(focusTime(minutes)) de \(focusTime(reference))", "\(focusTime(minutes)) of \(focusTime(reference))")
    }
}

/// Set aside anything from half an hour to twelve, or leave the day open.
struct DailyGoalControl: View {
    @Binding var minutes: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    static func name(_ minutes: Int) -> String {
        minutes == 0 ? rhythmText("Sin límite", "No limit") : focusTime(minutes)
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                step(-1, "minus", rhythmText("Media hora menos", "Half an hour less"))
                VStack(spacing: 4) {
                    Text(Self.name(minutes)).font(.system(.largeTitle, design: .serif)).monospacedDigit()
                        .contentTransition(reduceMotion ? .identity : .numericText()).lineLimit(1).minimumScaleFactor(0.6)
                    Text(minutes == 0 ? rhythmText("cuenta todo tu foco", "all your focus counts")
                                      : rhythmText("de foco al día", "of focus a day"))
                        .font(.callout).foregroundStyle(AtempoTheme.muted).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity).accessibilityElement(children: .combine)
                step(1, "plus", rhythmText("Media hora más", "Half an hour more"))
            }
            ChoiceGrid(columns: typeSize.isAccessibilitySize ? 2 : 3, values: DailyGoal.choices, selected: minutes, name: Self.name, pick: set)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(rhythmText("Foco al día", "Daily focus"))
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: minutes)
        #endif
    }

    /// An open day has nothing to adjust, so the buttons step aside.
    private func step(_ direction: Int, _ symbol: String, _ label: String) -> some View {
        let next = minutes + direction * DailyGoal.step
        let possible = minutes > 0 && DailyGoal.range.contains(next)
        return Button { set(next) } label: {
            Image(systemName: symbol).font(.body.weight(.medium)).frame(width: 44, height: 44)
                .overlay(Circle().stroke(AtempoTheme.line)).contentShape(Circle())
        }
        .buttonStyle(.plain).foregroundStyle(AtempoTheme.accent)
        .disabled(!possible).opacity(minutes == 0 ? 0 : possible ? 1 : 0.35)
        .accessibilityLabel(label).accessibilityHidden(minutes == 0)
        .buttonRepeatBehavior(.enabled)
    }
    private func set(_ value: Int) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { minutes = value }
    }
}

/// Underlined choices shared by the daily goal and the session length.
private struct ChoiceGrid<Value: Hashable>: View {
    let columns: Int
    let values: [Value]
    let selected: Value
    let name: (Value) -> String
    let pick: (Value) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 8) {
            ForEach(values, id: \.self) { value in
                let current = value == selected
                Button { pick(value) } label: {
                    VStack(spacing: 8) {
                        Text(name(value)).fontWeight(current ? .semibold : .regular)
                            .foregroundStyle(current ? AtempoTheme.accent : AtempoTheme.muted)
                            .lineLimit(1).minimumScaleFactor(0.76)
                        Capsule().fill(current ? AtempoTheme.accent : AtempoTheme.line)
                            .frame(height: current ? 2.5 : 1).frame(height: 3)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(current ? .isSelected : [])
            }
        }
    }
}

/// How long one session lasts: a common length, any other up to three hours, or no limit.
struct SessionLengthControl: View {
    @Binding var minutes: Int
    @State private var adjusting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private enum Choice: Hashable { case length(Int), other, open }

    static func name(_ minutes: Int) -> String {
        minutes == 0 ? rhythmText("Libre", "Open") : "\(minutes) min"
    }
    private var selected: Choice {
        minutes == 0 ? .open : adjusting || !FocusRhythm.sessions.contains(minutes) ? .other : .length(minutes)
    }

    var body: some View {
        VStack(spacing: 12) {
            ChoiceGrid(columns: typeSize >= .accessibility4 ? 1 : typeSize.isAccessibilitySize ? 2 : 5,
                       values: FocusRhythm.sessions.map(Choice.length) + [.other, .open], selected: selected, name: name) { choice in
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                    adjusting = choice == .other
                    switch choice {
                    case .length(let value): minutes = value
                    case .open: minutes = 0
                    case .other: if minutes == 0 { minutes = 60 }
                    }
                }
            }
            if selected == .other {
                HStack(spacing: 8) {
                    step(-1, "minus", rhythmText("Cinco minutos menos", "Five minutes less"))
                    Text(focusTime(minutes)).font(.system(.title2, design: .serif)).monospacedDigit()
                        .contentTransition(reduceMotion ? .identity : .numericText()).frame(minWidth: 130)
                    step(1, "plus", rhythmText("Cinco minutos más", "Five minutes more"))
                }
            } else if minutes == 0 {
                Text(rhythmText("El reloj avanza hasta que decidas terminar.", "The timer counts up until you decide to finish."))
                    .font(.callout).foregroundStyle(AtempoTheme.muted).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(rhythmText("Duración de la sesión", "Session length"))
        #if os(iOS)
        .sensoryFeedback(.selection, trigger: minutes)
        #endif
    }

    private func name(_ choice: Choice) -> String {
        switch choice {
        case .length(let value): Self.name(value)
        case .other: rhythmText("Otro", "Other")
        case .open: Self.name(0)
        }
    }
    private func step(_ direction: Int, _ symbol: String, _ label: String) -> some View {
        let next = FocusRhythm.adjusted(minutes, by: direction)
        return Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { adjusting = true; minutes = next }
        } label: {
            Image(systemName: symbol).font(.body.weight(.medium)).frame(width: 44, height: 44)
                .overlay(Circle().stroke(AtempoTheme.line)).contentShape(Circle())
        }
        .buttonStyle(.plain).foregroundStyle(AtempoTheme.accent)
        .disabled(next == minutes).opacity(next == minutes ? 0.35 : 1)
        .accessibilityLabel(label).accessibilityValue(focusTime(minutes))
        .buttonRepeatBehavior(.enabled)
    }
}

/// One line about whether this device adds up with the others.
@MainActor func accountStatus(_ session: AccountSession) -> String {
    guard session.account != nil else {
        #if os(macOS)
        return rhythmText("Suma el foco de tu iPhone", "Add focus from your iPhone")
        #else
        return rhythmText("Suma el foco de tu Mac", "Add focus from your Mac")
        #endif
    }
    guard session.automatic else { return rhythmText("Conectada, sin sumar", "Connected, not adding up") }
    if let message = session.message { return message }
    guard let date = session.refreshed else { return rhythmText("Sumando…", "Adding up…") }
    let time = date.formatted(.dateTime.hour().minute().locale(rhythmLocale))
    return rhythmText("Al día a las \(time)", "Up to date at \(time)")
}
