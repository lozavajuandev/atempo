#if ATEMPO_DEV
import SwiftUI
import UIKit

private struct RestartKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var restartDevelopment: () -> Void {
        get { self[RestartKey.self] }
        set { self[RestartKey.self] = newValue }
    }
}

struct DevelopmentPhone: View {
    @ObservedObject var account: AccountSession
    @State private var run = UUID()
    @State private var previewHome = CommandLine.arguments.contains("--focus-home")

    var body: some View {
        FocusView(account: account, previewHome: previewHome)
            .id(run)
            .environment(\.restartDevelopment, { previewHome = false; run = UUID() })
            #if targetEnvironment(macCatalyst)
            .environment(\.horizontalSizeClass, .compact)
            .background(PhoneWindow())
            #endif
    }
}

#if targetEnvironment(macCatalyst)
private struct PhoneWindow: UIViewRepresentable {
    final class Host: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let scene = window?.windowScene else { return }
            scene.titlebar?.toolbar = nil
            scene.title = "Sielio Focus · iPhone Dev"
            scene.sizeRestrictions?.minimumSize = CGSize(width: 360, height: 620)
            scene.sizeRestrictions?.maximumSize = CGSize(width: 440, height: 940)
        }
    }
    func makeUIView(context: Context) -> Host { Host() }
    func updateUIView(_ view: Host, context: Context) {}
}
#endif

/// A local stand-in for the system picker. No Family Controls entitlements or tokens.
struct DevelopmentPicker: View {
    @Binding var selection: Set<String>
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    RhythmBrand(font: .title2)
                    Spacer()
                    Button(rhythmText("Listo", "Done")) { dismiss() }
                        .font(.body.weight(.semibold)).foregroundStyle(AtempoTheme.accent)
                        .frame(minWidth: 44, minHeight: 44).buttonStyle(.plain)
                }.padding(.bottom, 18)
                Text(rhythmText("Pausar apps", "Pause apps"))
                    .font(.system(.title, design: .serif))
                Text(rhythmText("Dev · Apps de ejemplo", "Dev · Sample apps"))
                    .font(.subheadline).foregroundStyle(AtempoTheme.muted)
                ForEach(["Instagram", "TikTok", "YouTube", "WhatsApp"], id: \.self) { app in
                    Divider()
                    Toggle(app, isOn: Binding(get: { selection.contains(app) }, set: { selected in
                        if selected { selection.insert(app) } else { selection.remove(app) }
                    }))
                }
                Divider()
                Text(rhythmText("Solo una simulación. Tus apps seguirán disponibles.",
                                "Only a simulation. Your apps will stay available."))
                    .font(.footnote).foregroundStyle(AtempoTheme.muted)
            }.padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(AtempoTheme.paper.ignoresSafeArea())
        .foregroundStyle(AtempoTheme.ink)
    }
}
#endif
