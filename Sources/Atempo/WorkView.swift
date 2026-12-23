import AtempoCore
import SwiftUI

/// Hours at work on one line: the time set for the day as the track, and what was worked on top.
struct WorkBar: View {
    let spans: [TimeSpan]
    /// What the whole width stands for.
    let frame: DateInterval
    var shift: DateInterval?
    /// Marks where the day is right now.
    var live = false

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / max(1, frame.duration), middle = proxy.size.height / 2
            let place = { (date: Date) in min(proxy.size.width, max(0, date.timeIntervalSince(frame.start) * scale)) }
            ZStack(alignment: .topLeading) {
                if let shift {
                    Capsule().fill(AtempoTheme.line).frame(width: max(0, place(shift.end) - place(shift.start)), height: 5)
                        .position(x: (place(shift.start) + place(shift.end)) / 2, y: middle)
                }
                ForEach(spans.indices, id: \.self) { index in
                    let from = place(spans[index].start), to = place(spans[index].end)
                    Capsule().fill(AtempoTheme.accent).frame(width: max(3, to - from), height: 5).position(x: (from + to) / 2, y: middle)
                }
                if live, let end = spans.last?.end {
                    Circle().fill(AtempoTheme.accent).frame(width: 9, height: 9).padding(2).background(AtempoTheme.paper, in: Circle())
                        .position(x: min(proxy.size.width - 4.5, max(4.5, place(end))), y: middle)
                }
            }
        }.frame(height: 13).accessibilityHidden(true)
    }
}

/// The words of the workday, shared by the panel and the window.
@MainActor private struct WorkState {
    let days: [WorkDay]
    let open: Bool
    let shift: DateInterval?
    let spans: [TimeSpan]
    let title: String

    init(_ model: AppModel) {
        let now = model.now, current = model.work.current
        days = model.work.day(of: now)
        open = current != nil
        shift = model.preferences.work.shift(at: current?.start ?? now)
        spans = days.flatMap { $0.spans(until: now, away: $0.end == nil ? model.timer.absence?.start : nil) }
        let worked = focusTime(model.workedToday)
        if open { title = rhythmText("\(worked) de jornada", "\(worked) of work") }
        else if !days.isEmpty { title = rhythmText("Jornada terminada · \(worked)", "Workday done · \(worked)") }
        else if let shift { title = rhythmText("Jornada de \(shift.start.trip) a \(shift.end.trip)", "Workday \(shift.start.trip) to \(shift.end.trip)") }
        else { title = rhythmText("Hoy no tienes horario", "No hours set for today") }
    }
    var start: Date? { days.first?.start }
    /// The check out once there is one. Before it, the end that was set, until it goes by.
    var end: Date? {
        guard open else { return days.compactMap(\.end).max() }
        return shift.flatMap { $0.end > (spans.last?.end ?? $0.start) ? $0.end : nil }
    }
    /// From the check in, so both times sit where they happened.
    var frame: DateInterval? {
        guard let start, let last = end ?? spans.last?.end, last > start else { return nil }
        return DateInterval(start: start, end: last)
    }
}

/// The check in, the check out and how the day is going. It stays above the timer and lets it lead.
struct WorkLine: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        let state = WorkState(model)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                Text(state.title).font(.callout.weight(.medium)).monospacedDigit().fixedSize()
                if let start = state.start, let frame = state.frame {
                    HStack(spacing: 10) {
                        Text(start.trip)
                        WorkBar(spans: state.spans, frame: frame, shift: state.shift, live: state.open).frame(maxWidth: 280)
                        if let end = state.end { Text(end.trip) }
                    }.font(.caption).monospacedDigit().foregroundStyle(AtempoTheme.muted)
                        .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 0)
                if !state.days.isEmpty {
                    Button(rhythmText("Corregir", "Correct")) { model.correct(state.days, on: state.days[0].start) }.buttonStyle(.borderless)
                        .accessibilityLabel(rhythmText("Corregir las horas de hoy", "Correct today’s times"))
                }
                WorkButton()
            }.font(.callout)
            WorkReview()
        }.foregroundStyle(AtempoTheme.ink)
    }
}

/// The same day in the menu panel, between the trip and today's focus.
struct WorkTrip: View {
    @EnvironmentObject private var model: AppModel
    let openWindow: () -> Void

    var body: some View {
        let state = WorkState(model)
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 12) {
                Text(state.title).font(.system(size: 13, weight: .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                WorkButton()
            }
            if let start = state.start, let frame = state.frame {
                HStack(spacing: 9) {
                    Text(start.trip)
                    WorkBar(spans: state.spans, frame: frame, shift: state.shift, live: state.open)
                    if let end = state.end { Text(end.trip) }
                }.font(.caption).monospacedDigit().foregroundStyle(AtempoTheme.muted).accessibilityElement(children: .combine)
            }
            WorkReview(opened: openWindow)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .overlay(alignment: .top) { Rectangle().fill(AtempoTheme.line).frame(height: 1).padding(.horizontal, 20) }
    }
}

private struct WorkButton: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let open = model.work.current != nil
        Button(open ? "Check out" : "Check in") { if open { model.checkOut() } else { model.checkIn() } }
            .buttonStyle(TripActionStyle(main: false, height: 30))
            .help(open ? rhythmText("Termina tu jornada y la sesión en curso", "Ends your workday and the session in progress")
                       : rhythmText("Empieza a contar tu jornada", "Starts counting your workday"))
    }
}

/// Yesterday's check out was a guess. It says so until someone looks at it.
private struct WorkReview: View {
    @EnvironmentObject private var model: AppModel
    var opened: () -> Void = {}
    var body: some View {
        if let day = model.workToReview, let end = day.end {
            let name = day.start.formatted(.dateTime.weekday(.wide).locale(rhythmLocale))
            HStack(spacing: 8) {
                Text(rhythmText("El \(name) no marcaste la salida. Quedó a las \(end.trip).", "You didn’t check out on \(name). It says \(end.trip)."))
                    .foregroundStyle(AtempoTheme.muted).fixedSize(horizontal: false, vertical: true)
                Button(rhythmText("Revisar", "Review")) {
                    model.correct(model.work.day(of: day.start).filter { $0.end != nil }, on: day.start)
                    opened()
                }.buttonStyle(.borderless)
            }.font(.caption)
        }
    }
}

// MARK: - The question

/// Asks to check in or out where the person is already looking, without taking the keyboard.
struct WorkPromptCard: View {
    let kind: AppModel.WorkCard.Kind
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 14) {
            Hiker(elapsed: 0, walking: false, x: 0, terrainSize: CGSize(width: 1_000_000, height: 1)).frame(width: 30, height: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(AtempoTheme.heading(18))
                if let detail { Text(detail).font(.caption).foregroundStyle(AtempoTheme.muted) }
            }.monospacedDigit()
            HStack(spacing: 4) {
                switch kind {
                case .checkIn(let shift):
                    action(rhythmText("Hoy no", "Not today")) { model.putOffWork() }
                    if Date().timeIntervalSince(shift.start) >= 600 {
                        action(rhythmText("Entré a las \(shift.start.trip)", "I started at \(shift.start.trip)")) { model.checkIn(at: shift.start) }
                    }
                    main("Check in") { model.checkIn() }
                case .checkOut(let shift):
                    action("+30 min", rhythmText("Preguntar en media hora", "Ask again in half an hour")) { model.putOffWork() }
                    if Date().timeIntervalSince(shift.end) >= 600 {
                        action(rhythmText("Salí a las \(shift.end.trip)", "I left at \(shift.end.trip)")) { model.checkOut(at: shift.end) }
                    }
                    main("Check out") { model.checkOut() }
                case .checkedIn, .checkedOut: EmptyView()
                }
            }
        }
        .buttonStyle(.plain).fixedSize()
        .padding(.leading, 14).padding(.trailing, asking ? 13 : 22).padding(.vertical, 9)
        .foregroundStyle(AtempoTheme.ink)
        .background(AtempoTheme.paper, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(AtempoTheme.line))
    }
    private var asking: Bool { switch kind { case .checkIn, .checkOut: true; default: false } }
    var title: String {
        switch kind {
        case .checkIn: rhythmText("¿Empiezas tu jornada?", "Starting your workday?")
        case .checkOut: rhythmText("¿Terminas por hoy?", "Done for today?")
        case .checkedIn(let date): rhythmText("Entrada a las \(date.trip)", "Checked in at \(date.trip)")
        case .checkedOut: rhythmText("Jornada terminada", "Workday done")
        }
    }
    private var detail: String? {
        switch kind {
        case .checkIn(let shift): rhythmText("Hoy de \(shift.start.trip) a \(shift.end.trip)", "Today \(shift.start.trip) to \(shift.end.trip)")
        case .checkOut(let shift): rhythmText("Tu horario era hasta las \(shift.end.trip)", "Your hours were until \(shift.end.trip)")
        case .checkedIn: nil
        case .checkedOut(let minutes): rhythmText("\(focusTime(minutes)) de trabajo", "\(focusTime(minutes)) of work")
        }
    }
    private func action(_ title: String, _ label: String? = nil, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title).monospacedDigit().foregroundStyle(AtempoTheme.muted).padding(.horizontal, 9).frame(height: 30).contentShape(Rectangle())
        }.accessibilityLabel(label ?? title)
    }
    private func main(_ title: String, _ perform: @escaping () -> Void) -> some View {
        Button(action: perform) {
            Text(title).fontWeight(.medium).padding(.horizontal, 14).frame(height: 30)
                .foregroundStyle(AtempoTheme.onAccent).background(AtempoTheme.accent, in: Capsule()).contentShape(Capsule())
        }
    }
}

// MARK: - Settings

/// A day of the week with its own hours. Changing them never touches what was already recorded.
struct WorkSettings: View {
    @EnvironmentObject private var model: AppModel
    private var plan: Binding<WorkSchedule> {
        Binding(get: { model.preferences.work }, set: { value in model.changePreferences { $0.work = value } })
    }
    /// The week as this Mac starts it.
    static var weekdays: [Int] { (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 } }
    static func name(_ weekday: Int) -> String {
        var calendar = Calendar.current
        calendar.locale = rhythmLocale
        return calendar.standaloneWeekdaySymbols[weekday - 1].capitalized(with: rhythmLocale)
    }

    var body: some View {
        Section(rhythmText("Jornada", "Workday")) {
            Toggle(rhythmText("Marcar entrada y salida", "Check in and out"), isOn: plan.enabled)
            Text(rhythmText("Mide tu jornada sin contar el almuerzo ni el tiempo AFK. Se queda en este Mac.",
                            "Measures your workday without lunch or time AFK. It stays on this Mac."))
                .font(.caption).foregroundStyle(AtempoTheme.muted)
            if plan.wrappedValue.enabled {
                Toggle(rhythmText("Preguntarme al empezar y al terminar mi horario", "Ask me when my hours start and end"), isOn: plan.reminds)
            }
        }
        if plan.wrappedValue.enabled {
            Section(rhythmText("Horario", "Hours")) {
                ForEach(Self.weekdays, id: \.self) { WorkHoursRow(name: Self.name($0), hours: hours($0)) }
                if let first = Self.weekdays.first(where: { plan.wrappedValue.days[$0] != nil }), let model = plan.wrappedValue.days[first],
                   plan.wrappedValue.days.values.contains(where: { $0 != model }) {
                    Button(rhythmText("Usar el horario del \(Self.name(first).lowercased()) en todos", "Use \(Self.name(first))’s hours for all")) {
                        plan.wrappedValue.days = plan.wrappedValue.days.mapValues { _ in model }
                    }
                }
            }
        }
    }
    private func hours(_ weekday: Int) -> Binding<WorkHours?> {
        Binding(get: { plan.wrappedValue.days[weekday] }, set: { plan.wrappedValue.days[weekday] = $0 })
    }
}

private struct WorkHoursRow: View {
    let name: String
    @Binding var hours: WorkHours?
    /// Back on, the day keeps the hours it had.
    @State private var kept = WorkHours()

    var body: some View {
        HStack(spacing: 8) {
            Toggle(name, isOn: Binding(get: { hours != nil }, set: { on in
                if let hours { kept = hours }
                hours = on ? kept : nil
            })).toggleStyle(.checkbox).frame(width: 130, alignment: .leading)
            Spacer(minLength: 0)
            if let value = hours {
                Text(focusTime(value.minutes) + (value.overnight ? rhythmText(", hasta el día siguiente", ", into the next day") : ""))
                    .font(.caption).monospacedDigit().foregroundStyle(AtempoTheme.muted)
                time(rhythmText("\(name), entrada", "\(name), start"), \.start)
                Text("–").foregroundStyle(AtempoTheme.muted).accessibilityHidden(true)
                time(rhythmText("\(name), salida", "\(name), end"), \.end)
            } else {
                Text(rhythmText("Libre", "Free")).foregroundStyle(AtempoTheme.muted)
            }
        }.frame(minHeight: 24)
    }
    private func time(_ label: String, _ path: WritableKeyPath<WorkHours, Int>) -> some View {
        // Any day without a clock change will do. Only the hour and the minute are kept.
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 15))!
        return DatePicker(label, selection: Binding(get: {
            Calendar.current.date(byAdding: .minute, value: (hours ?? kept)[keyPath: path], to: day)!
        }, set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            guard var value = hours else { return }
            value[keyPath: path] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            // Both ends on the same minute would be a day with no hours.
            if value.isValid { hours = value }
        }), displayedComponents: .hourAndMinute).labelsHidden().datePickerStyle(.stepperField).fixedSize()
    }
}

// MARK: - Corrections

/// The times of one day, for when the click came late or never came.
struct WorkEditor: View {
    let correction: AppModel.Correction
    @EnvironmentObject private var model: AppModel
    @State private var drafts: [WorkDay]

    init(_ correction: AppModel.Correction) {
        self.correction = correction
        _drafts = State(initialValue: correction.days)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(correction.date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(rhythmLocale)).capitalizedFirst).font(AtempoTheme.heading(23))
            if drafts.contains(where: \.estimated) {
                Text(rhythmText("Nadie marcó la salida, así que quedó en la última vez que usaste este Mac.",
                                "Nobody checked out, so it ends when this Mac was last used."))
                    .font(.callout).foregroundStyle(AtempoTheme.muted).fixedSize(horizontal: false, vertical: true)
            }
            ForEach($drafts) { $day in
                VStack(alignment: .leading, spacing: 10) {
                    row(rhythmText("Entrada", "Check in"), $day.start, ...min(day.end ?? model.now, model.now))
                    if let end = Binding($day.end) { row(rhythmText("Salida", "Check out"), end, day.start...max(day.start, model.now)) }
                    HStack {
                        Text(summary(day)).font(.callout).monospacedDigit().foregroundStyle(AtempoTheme.muted)
                        Spacer(minLength: 12)
                        if drafts.count > 1 || !isNew {
                            Button(rhythmText("Quitar", "Remove"), role: .destructive) { drafts.removeAll { $0.id == day.id } }.buttonStyle(.borderless)
                                .accessibilityLabel(rhythmText("Quitar esta jornada", "Remove this workday"))
                        }
                    }
                }
                Divider()
            }
            if drafts.isEmpty { Text(rhythmText("Al guardar, este día queda sin jornada.", "Saving leaves this day without work.")).font(.callout).foregroundStyle(AtempoTheme.muted) }
            HStack {
                Spacer()
                Button(rhythmText("Cancelar", "Cancel")) { model.correcting = nil }.keyboardShortcut(.cancelAction)
                Button(rhythmText("Guardar", "Save")) {
                    model.saveCorrection(drafts.map { var day = $0; day.estimated = false; return day })
                }.keyboardShortcut(.defaultAction).disabled(drafts.contains { ($0.end ?? model.now) <= $0.start })
            }
        }
        .padding(24).frame(width: 380).background(AtempoTheme.paper).foregroundStyle(AtempoTheme.ink)
    }
    private var isNew: Bool { !model.work.days.contains { day in correction.days.contains { $0.id == day.id } } }
    private func row(_ title: String, _ date: Binding<Date>, _ range: PartialRangeThrough<Date>) -> some View {
        labeled(title, DatePicker(title, selection: date, in: range))
    }
    private func row(_ title: String, _ date: Binding<Date>, _ range: ClosedRange<Date>) -> some View {
        labeled(title, DatePicker(title, selection: date, in: range))
    }
    private func labeled(_ title: String, _ picker: some View) -> some View {
        HStack { Text(title); Spacer(minLength: 12); picker.labelsHidden().datePickerStyle(.stepperField).fixedSize() }
    }
    private func summary(_ day: WorkDay) -> String {
        let worked = WorkLog.worked([day], until: model.now), away = (day.end ?? model.now).timeIntervalSince(day.start) - worked
        let time = rhythmText("\(focusTime(worked.minutes)) de trabajo", "\(focusTime(worked.minutes)) of work")
        return away < 60 ? time : time + rhythmText(", \(focusTime(away.minutes)) fuera", ", \(focusTime(away.minutes)) away")
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: - Reports

/// One line for each day of the period, all on the same hours so they can be compared at a glance.
struct WorkReport: View {
    @EnvironmentObject private var model: AppModel
    @State private var all = false
    private struct Day: Identifiable { let id: Date; let days: [WorkDay]; let spans: [TimeSpan] }

    private var days: [Day] {
        let range = model.reportRange, calendar = Calendar.current
        let inside = model.work.days.filter { $0.start >= range.start && $0.start < range.end }
        return Dictionary(grouping: inside) { calendar.startOfDay(for: $0.start) }.map { date, days in
            Day(id: date, days: days, spans: days.flatMap { $0.spans(until: model.now, away: $0.end == nil ? model.timer.absence?.start : nil) })
        }.sorted { $0.id > $1.id }
    }

    var body: some View {
        let days = days
        if model.preferences.work.enabled || !days.isEmpty {
            let shown = all ? days : Array(days.prefix(7))
            let total = days.reduce(0) { $0 + time($1) }
            // The widest hours of the period, so every line shares them.
            let first = days.flatMap(\.spans).map { offset($0.start) }.min() ?? 0
            let last = days.flatMap { day in day.spans.map { $0.end.timeIntervalSince(day.id) } }.max() ?? 1
            Divider()
            HStack(alignment: .firstTextBaseline) {
                Text(rhythmText("Jornada", "Workday")).font(AtempoTheme.heading(24))
                if !days.isEmpty {
                    Text(rhythmText("\(focusTime(total)) en \(days.count) \(days.count == 1 ? "día" : "días")", "\(focusTime(total)) over \(days.count) \(days.count == 1 ? "day" : "days")"))
                        .monospacedDigit().foregroundStyle(AtempoTheme.muted)
                }
                Spacer()
                Button(rhythmText("Añadir…", "Add…")) { add() }.buttonStyle(.borderless)
                    .accessibilityLabel(rhythmText("Añadir una jornada", "Add a workday"))
            }
            if days.isEmpty {
                Text(rhythmText("No hay jornadas en este periodo.", "No workdays in this period.")).foregroundStyle(AtempoTheme.muted)
            }
            VStack(spacing: 0) {
                ForEach(shown) { day in
                    HStack(spacing: 14) {
                        Text(day.id.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(rhythmLocale))).frame(width: 92, alignment: .leading)
                        WorkBar(spans: day.spans, frame: DateInterval(start: day.id.addingTimeInterval(first), end: day.id.addingTimeInterval(max(last, first + 1))))
                        Text(hours(day)).foregroundStyle(AtempoTheme.muted).frame(width: 118, alignment: .trailing)
                        Text(focusTime(time(day))).frame(width: 84, alignment: .trailing)
                        Button(rhythmText("Corregir", "Correct")) { model.correct(day.days, on: day.id) }.buttonStyle(.borderless)
                    }.monospacedDigit().padding(.vertical, 9)
                    Divider()
                }
            }.font(.subheadline)
            if days.contains(where: { $0.days.contains(where: \.estimated) }) {
                Text(rhythmText("≈ Nadie marcó la salida. Es la última vez que usaste este Mac.", "≈ Nobody checked out. It is when this Mac was last used."))
                    .font(.caption).foregroundStyle(AtempoTheme.muted)
            }
            if days.count > shown.count {
                Button(rhythmText("Ver las \(days.count) jornadas", "Show all \(days.count) workdays")) { all = true }.buttonStyle(.borderless)
            }
        }
    }
    private func offset(_ date: Date) -> TimeInterval { date.timeIntervalSince(Calendar.current.startOfDay(for: date)) }
    private func time(_ day: Day) -> Int { WorkLog.worked(day.days, until: model.now, away: model.timer.absence?.start).minutes }
    private func hours(_ day: Day) -> String {
        guard let start = day.days.map(\.start).min() else { return "" }
        guard day.days.allSatisfy({ $0.end != nil }), let end = day.days.compactMap(\.end).max() else { return "\(start.trip) – " + rhythmText("ahora", "now") }
        return "\(start.trip) – " + (day.days.contains(where: \.estimated) ? "≈ " : "") + end.trip
    }
    /// Starts from the hours set for the latest day of the period that has none recorded.
    private func add() {
        let calendar = Calendar.current, plan = model.preferences.work, taken = Set(days.map(\.id))
        var date = calendar.startOfDay(for: min(model.now, model.reportRange.end.addingTimeInterval(-1)))
        while date > model.reportRange.start, taken.contains(date) || plan.shift(beginning: date).map({ $0.end > model.now }) ?? true {
            date = calendar.date(byAdding: .day, value: -1, to: date)!
        }
        let hours = plan.shift(beginning: date) ?? DateInterval(start: date.addingTimeInterval(8 * 3600), duration: 9 * 3600)
        let end = min(hours.end, model.now), start = min(hours.start, end.addingTimeInterval(-3600))
        model.correct([WorkDay(start: start, end: end)], on: start)
    }
}
