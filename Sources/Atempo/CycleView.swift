import AtempoCore
import SwiftUI

/// Sessions done before the long break.
struct CycleDots: View {
    let done: Int
    let rounds: Int
    /// Rings the session on its way.
    var current = false
    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<rounds, id: \.self) { index in
                Circle().fill(index < done ? AtempoTheme.accent : AtempoTheme.line).frame(width: 7, height: 7)
                    .overlay { if current, index == done { Circle().fill(AtempoTheme.paper).overlay(Circle().strokeBorder(AtempoTheme.accent, lineWidth: 1.8)) } }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(rhythmText("\(min(done, rounds)) de \(rounds) sesiones", "\(min(done, rounds)) of \(rounds) sessions"))
    }
}

/// One whole cycle to scale: focus in the accent, rest in sage.
struct CycleStrip: View {
    let timer: TimerConfiguration

    private var parts: [(length: Double, rest: Bool)] {
        // An open session has no length to draw, so it takes a common one.
        let focus = timer.focus == 0 ? 1500 : timer.focus
        guard timer.rounds > 0 else { return (0..<3).flatMap { _ in [(focus, false), (timer.shortBreak, true)] } }
        return (1...timer.rounds).flatMap { [(focus, false), ($0 == timer.rounds ? timer.longBreak : timer.shortBreak, true)] }
    }
    private var summary: String {
        let focus = timer.focus == 0 ? rhythmText("foco libre", "open focus") : rhythmText("\(focusTime(timer.focus.minutes)) de foco", "\(focusTime(timer.focus.minutes)) of focus")
        let short = focusTime(timer.shortBreak.minutes)
        guard timer.rounds > 0 else { return rhythmText("\(focus) y \(short) de descanso, siempre igual", "\(focus), then \(short) of rest, every time") }
        let long = focusTime(timer.longBreak.minutes)
        let whole = timer.cycle.map { rhythmText(". Un ciclo dura \(focusTime($0.minutes))", ". One cycle takes \(focusTime($0.minutes))") } ?? ""
        return timer.rounds == 1
            ? rhythmText("\(focus) y \(long) de descanso", "\(focus), then \(long) of rest") + whole
            : rhythmText("\(timer.rounds) sesiones de \(focus), con \(short) de descanso entre ellas y \(long) al final",
                         "\(timer.rounds) sessions of \(focus), with \(short) of rest between them and \(long) at the end") + whole
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            GeometryReader { proxy in
                let gap = 3.0, whole = parts.reduce(0) { $0 + $1.length }
                let room = max(0, proxy.size.width - gap * Double(parts.count - 1))
                HStack(spacing: gap) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                        RoundedRectangle(cornerRadius: 1.5).fill(part.rest ? AtempoTheme.focus : AtempoTheme.accent)
                            .frame(width: room * part.length / whole)
                    }
                }
            }.frame(height: 7).accessibilityHidden(true)
            Text(summary + ".").font(.callout).foregroundStyle(AtempoTheme.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Breaks and how often the long one comes. Shared by the timer, the custom settings and each profile.
struct CycleControls: View {
    @Binding var timer: TimerConfiguration

    var body: some View {
        length(rhythmText("Descanso corto", "Short break"), \.shortBreak, 1...60)
        Toggle(rhythmText("Descanso largo al final de cada ciclo", "Long break at the end of each cycle"),
               isOn: Binding(get: { timer.rounds > 0 }, set: { timer.rounds = $0 ? 4 : 0 }))
        if timer.rounds > 0 {
            row(rhythmText("Sesiones de foco por ciclo", "Focus sessions per cycle"), "\(timer.rounds)",
                Binding(get: { timer.rounds }, set: { timer.rounds = $0 }), 1...TimerConfiguration.roundRange.upperBound)
            length(rhythmText("Descanso largo", "Long break"), \.longBreak, 1...120)
        }
    }
    private func length(_ title: String, _ path: WritableKeyPath<TimerConfiguration, TimeInterval>, _ range: ClosedRange<Int>) -> some View {
        row(title, focusTime(timer[keyPath: path].minutes),
            Binding(get: { timer[keyPath: path].minutes }, set: { timer[keyPath: path] = Double($0 * 60) }), range)
    }
    private func row(_ title: String, _ value: String, _ binding: Binding<Int>, _ range: ClosedRange<Int>) -> some View {
        HStack(spacing: 8) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading)
            Text(value).monospacedDigit()
            Stepper(title, value: binding, in: range).labelsHidden()
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            let next = binding.wrappedValue + (direction == .increment ? 1 : -1)
            if range.contains(next) { binding.wrappedValue = next }
        }
    }
}

/// Where this cycle is, with its rhythm one click away.
struct CycleLine: View {
    @EnvironmentObject private var model: AppModel
    @State private var editing = false

    var body: some View {
        let next = model.preferences.timerConfiguration
        let rounds = model.timer.phase == .ready ? next.rounds : model.timer.rounds
        HStack(spacing: 9) {
            if rounds > 0 {
                CycleDots(done: model.timer.round, rounds: rounds)
                Text(rhythmText("\(min(model.timer.round, rounds)) de \(rounds) sesiones", "\(min(model.timer.round, rounds)) of \(rounds) sessions"))
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            Text(rounds > 0 ? rhythmText("\(focusTime(next.longBreak.minutes)) de descanso al final", "\(focusTime(next.longBreak.minutes)) of rest at the end")
                            : rhythmText("Solo descansos cortos", "Short breaks only"))
            Button(rhythmText("Cambiar", "Adjust")) { editing = true }.buttonStyle(.borderless)
                .accessibilityLabel(rhythmText("Cambiar los descansos y el ciclo", "Adjust breaks and cycle"))
                .popover(isPresented: $editing, arrowEdge: .bottom) { CycleEditor(close: { editing = false }) }
        }.font(.caption).foregroundStyle(AtempoTheme.muted)
    }
}

struct CycleEditor: View {
    @EnvironmentObject private var model: AppModel
    var close: () -> Void = {}

    var body: some View {
        let timer = Binding(get: { model.preferences.timerConfiguration }, set: { value in model.changePreferences { $0.setRhythm(value) } })
        VStack(alignment: .leading, spacing: 16) {
            Text(rhythmText("Tu ritmo de descanso", "Your rest rhythm")).font(AtempoTheme.heading(21))
            CycleStrip(timer: timer.wrappedValue)
            VStack(alignment: .leading, spacing: 12) { CycleControls(timer: timer) }
            Divider()
            Toggle(rhythmText("Empezar solo el siguiente foco", "Start the next focus by itself"),
                   isOn: Binding(get: { model.preferences.rest.continues }, set: { value in model.changePreferences { $0.rest.continues = value } }))
            HStack {
                Button(rhythmText("Más opciones…", "More options…")) { close(); model.showSettings(.focus) }
                Spacer()
                Button(rhythmText("Ver un ejemplo", "See an example")) { close(); model.showRestSample() }
            }
            if model.preferences.selectedProfile != nil {
                Text(rhythmText("Al cambiar algo usarás el temporizador personalizado. Tu perfil se conserva.",
                                "Changing something switches to Custom. Your saved profile stays intact."))
                    .font(.caption).foregroundStyle(AtempoTheme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .toggleStyle(SpreadSwitch())
        .padding(22).frame(width: 372).background(AtempoTheme.paper).foregroundStyle(AtempoTheme.ink)
    }
}

/// A switch on the trailing edge, as in a settings form.
private struct SpreadSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            Toggle(isOn: configuration.$isOn) { configuration.label }.labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}

/// How a break arrives and what follows it.
struct BreakSettings: View {
    @EnvironmentObject private var model: AppModel
    private var plan: Binding<RestPlan> {
        Binding(get: { model.preferences.rest }, set: { value in model.changePreferences { $0.rest = value } })
    }

    var body: some View {
        Picker(rhythmText("Al terminar el foco", "When focus ends"), selection: plan.style) {
            Text(rhythmText("Ocupar la pantalla", "Cover the screen")).tag(RestPlan.Style.screen)
            Text(rhythmText("Descansar sin ocupar la pantalla", "Rest without covering it")).tag(RestPlan.Style.quiet)
            Text(rhythmText("Esperar a que yo empiece", "Wait for me")).tag(RestPlan.Style.manual)
        }
        Text(detail).font(.caption).foregroundStyle(AtempoTheme.muted)
        if plan.wrappedValue.style == .screen {
            Picker(rhythmText("Avisar antes", "Warn me before"), selection: plan.notice) {
                ForEach(Set(RestPlan.notices + [plan.wrappedValue.notice]).sorted(), id: \.self) { seconds in
                    Text(seconds == 0 ? rhythmText("No", "Off") : seconds % 60 == 0 ? "\(seconds / 60) min" : "\(seconds) s").tag(seconds)
                }
            }
        }
        Toggle(rhythmText("Empezar solo el siguiente foco", "Start the next focus by itself"), isOn: plan.continues)
        Button(rhythmText("Ver un ejemplo", "See an example")) { model.showRestSample() }
    }
    private var detail: String {
        switch plan.wrappedValue.style {
        case .screen: rhythmText("El descanso empieza solo. Puedes aplazarlo, saltarlo u ocultarlo con Escape.",
                                 "The break starts by itself. You can postpone it, skip it or hide it with Escape.")
        case .quiet: rhythmText("El descanso empieza solo y se ve en la barra de menú. Activa las notificaciones para enterarte.",
                                "The break starts by itself in the menu bar. Turn on notifications so you notice it.")
        case .manual: rhythmText("Inicias cada descanso desde el temporizador.", "You start each break from the timer.")
        }
    }
}
