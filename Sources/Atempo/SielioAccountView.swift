import SwiftUI

private struct SielioAvatar: View {
    var person: SielioPerson?
    var body: some View {
        Group {
            if let initial = person?.name.first { Text(String(initial).uppercased()).font(.system(size: 12, weight: .medium)) }
            else { Image(systemName: "person").font(.system(size: 12)) }
        }
        .frame(width: 26, height: 26).foregroundStyle(AtempoTheme.accent)
        .background(AtempoTheme.accent.opacity(0.14), in: Circle()).accessibilityHidden(true)
    }
}

/// At the foot of the sidebar, in the same place as in Calendar.
struct SielioRow: View {
    @ObservedObject var session: SielioSession
    var open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack(spacing: 9) {
                SielioAvatar(person: session.person)
                Text(session.person?.name ?? rhythmText("Crear cuenta", "Create account"))
                    .font(.system(size: 13)).foregroundStyle(AtempoTheme.ink).lineLimit(1)
                Spacer(minLength: 0)
            }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(session.person?.email ?? rhythmText("Cuenta de Sielio", "Sielio account"))
        .accessibilityLabel(session.person.map { rhythmText("Cuenta de Sielio, \($0.name)", "Sielio account, \($0.name)") }
            ?? rhythmText("Crear una cuenta de Sielio", "Create a Sielio account"))
    }
}

struct SielioSection: View {
    @ObservedObject var session: SielioSession
    @Environment(\.openURL) private var openURL

    var body: some View {
        Section(rhythmText("Cuenta de Sielio", "Sielio account")) {
            if let person = session.person { signedIn(person) } else { signedOut }
            if let message = session.message {
                Label(message, systemImage: "exclamationmark.triangle").font(.callout)
            }
        }.task { await session.check() }
    }

    @ViewBuilder private var signedOut: some View {
        Text(rhythmText("Una sola cuenta para Calendar, Focus e Inbox. Es opcional: Sielio recibe tu nombre y tu correo, nunca tu tiempo.",
                        "One account for Calendar, Focus and Inbox. It’s optional: Sielio receives your name and email, never your time."))
            .font(.callout).foregroundStyle(.secondary)
        HStack(spacing: 18) {
            Button(session.waiting ? rhythmText("Abrir otra vez", "Open again") : rhythmText("Crear cuenta o entrar", "Create account or sign in")) {
                session.signIn { openURL($0) }
            }
            if session.waiting {
                Button(rhythmText("Cancelar", "Cancel")) { session.cancel() }
                Text(rhythmText("Termina en el navegador.", "Finish in your browser.")).font(.callout).foregroundStyle(.secondary)
            } else {
                Text(rhythmText("Por ahora, con tu cuenta de Google.", "For now, with your Google account.")).font(.callout).foregroundStyle(.secondary)
            }
        }.buttonStyle(.bordered)
    }

    @ViewBuilder private func signedIn(_ person: SielioPerson) -> some View {
        HStack(spacing: 10) {
            SielioAvatar(person: person)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name)
                Text(person.email).font(.callout).foregroundStyle(.secondary)
            }.accessibilityElement(children: .combine)
            Spacer()
            Button(rhythmText("Gestionar…", "Manage…")) { openURL(session.service.address) }
                .help(rhythmText("Nombre, apps conectadas y eliminar la cuenta", "Name, connected apps and deleting the account"))
            Button(rhythmText("Salir", "Sign out")) { Task { await session.signOut() } }.disabled(session.busy)
        }.buttonStyle(.bordered)
    }
}
