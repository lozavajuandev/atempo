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

    var body: some View {
        FocusView(account: account)
            .id(run)
            .environment(\.restartDevelopment, { run = UUID() })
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
        NavigationStack {
            List {
                Section(rhythmText("Dev · Apps de ejemplo", "Dev · Sample apps")) {
                    ForEach(["Instagram", "TikTok", "YouTube", "WhatsApp"], id: \.self) { app in
                        Toggle(app, isOn: Binding(get: { selection.contains(app) }, set: { selected in
                            if selected { selection.insert(app) } else { selection.remove(app) }
                        }))
                    }
                }
                Text(rhythmText("Solo una simulación. Tus apps seguirán disponibles.",
                                "Only a simulation. Your apps will stay available.")).font(.footnote)
            }
            .navigationTitle(rhythmText("Pausar apps", "Pause apps"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(rhythmText("Listo", "Done")) { dismiss() }
                }
            }
        }
    }
}
#endif
