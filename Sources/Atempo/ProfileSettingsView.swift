import SwiftUI
import AtempoCore

struct ProfileSelectionView: View {
    @EnvironmentObject private var model: AppModel
    var compact = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !compact {
                HStack {
                    Text("Profile").font(.caption).foregroundStyle(AtempoTheme.muted)
                    Spacer()
                    Button("Edit profiles") { model.showSettings(.focus) }.buttonStyle(.borderless).font(.caption)
                }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    choice("Custom", id: nil)
                    ForEach(model.preferences.profiles) { profile in choice(profile.name, id: profile.id) }
                }
            }.scrollIndicators(.hidden)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func choice(_ name: String, id: UUID?) -> some View {
        let selected = model.preferences.selectedProfileID == id
        return Button { model.changePreferences { $0.selectedProfileID = id } } label: {
            HStack(spacing: 5) {
                if selected { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
                Text(name).lineLimit(1).frame(maxWidth: compact ? 124 : nil, alignment: .leading)
                    .help(name)
            }.font(.subheadline.weight(selected ? .semibold : .regular))
                .padding(.horizontal, 10).padding(.vertical, 7)
                .foregroundStyle(selected ? AtempoTheme.accent : AtempoTheme.muted)
                .background(selected ? AtempoTheme.line.opacity(0.65) : AtempoTheme.surface, in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Profile: \(name)")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ProfileSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var draft: FocusProfile?
    @State private var deleting: FocusProfile?

    var body: some View {
        if model.preferences.profiles.isEmpty {
            Text("Save a rhythm for work, study, or reading.").foregroundStyle(AtempoTheme.muted)
        }
        ForEach(model.preferences.profiles) { profile in
            HStack {
                Button {
                    model.changePreferences { $0.selectedProfileID = profile.id }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: model.preferences.selectedProfileID == profile.id ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(model.preferences.selectedProfileID == profile.id ? AtempoTheme.accent : AtempoTheme.muted)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(profile.name).font(.body.weight(.medium)).foregroundStyle(AtempoTheme.ink)
                            Text("\(profile.timer.focus == 0 ? rhythmText("Libre", "Open") : "\(profile.timer.focus.minutes)m") focus · \(profile.timer.shortBreak.minutes)m / \(profile.timer.longBreak.minutes)m breaks")
                                .font(.caption).foregroundStyle(AtempoTheme.muted)
                        }
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Use \(profile.name) for next session")
                    .accessibilityAddTraits(model.preferences.selectedProfileID == profile.id ? .isSelected : [])
                Spacer()
                Button("Edit") { draft = profile }
                Menu {
                    Button("Duplicate") {
                        draft = FocusProfile(name: String(profile.name.prefix(35)) + " copy", timer: profile.timer)
                    }
                    Button("Delete…", role: .destructive) { deleting = profile }
                } label: { Image(systemName: "ellipsis") }.fixedSize().accessibilityLabel("More actions for \(profile.name)")
            }
        }
        Button("Create profile") { draft = FocusProfile(name: "", timer: model.preferences.timer) }
        if let draft {
            FocusProfileEditor(profile: draft, save: { if model.saveProfile($0) { self.draft = nil } }, cancel: { self.draft = nil })
                .id(draft.id)
        }
        Text("Choose a profile for the next session. Current and past sessions keep their original settings.")
            .font(.caption).foregroundStyle(AtempoTheme.muted)
        .confirmationDialog("Delete \(deleting?.name ?? "profile")?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
                Button("Delete profile", role: .destructive) {
                    if let deleting { model.deleteProfile(deleting.id) }; deleting = nil
                }
                Button("Cancel", role: .cancel) { deleting = nil }
            } message: { Text("Past and current sessions keep their saved profile. The custom timer will be used if this profile was selected.") }
    }
}

/// A precise length, down to the minute, or no limit at all.
struct FocusLengthRow: View {
    @Binding var focus: TimeInterval
    var body: some View {
        Toggle(rhythmText("Foco sin límite de tiempo", "Focus without a time limit"),
               isOn: Binding(get: { focus == 0 }, set: { focus = $0 ? 0 : 1500 }))
        if focus > 0 {
            Stepper("Focus: \(focus.minutes) min", value: Binding(get: { focus.minutes }, set: { focus = Double($0 * 60) }),
                    in: 1...FocusRhythm.range.upperBound)
        }
    }
}

private struct FocusProfileEditor: View {
    @State var profile: FocusProfile
    var save: (FocusProfile) -> Void
    var cancel: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Profile name", text: $profile.name)
            Text("Use 1–40 characters.").font(.caption).foregroundStyle(AtempoTheme.muted)
            FocusLengthRow(focus: $profile.timer.focus)
            duration("Short break", path: \.shortBreak, range: 1...60)
            duration("Long break", path: \.longBreak, range: 1...120)
            HStack {
                Button("Save profile") { save(profile) }.disabled(!profile.isValid)
                Button("Cancel", action: cancel)
            }
        }.padding(.vertical, 8)
    }
    private func duration(_ label: String, path: WritableKeyPath<TimerConfiguration, TimeInterval>, range: ClosedRange<Int>) -> some View {
        Stepper("\(label): \(profile.timer[keyPath: path].minutes) minutes", value: Binding(
            get: { profile.timer[keyPath: path].minutes }, set: { profile.timer[keyPath: path] = Double($0 * 60) }), in: range)
    }
}
