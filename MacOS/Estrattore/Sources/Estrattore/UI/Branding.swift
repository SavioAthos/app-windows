import SwiftUI
import AppKit

enum Branding {
    static let author = "Created by Savio™"
    static let paypalEmail = "saviopatruno@gmail.com"
    static let donateURL = URL(string: "https://www.paypal.com/donate/?business=saviopatruno%40gmail.com&currency_code=EUR&item_name=Estrattore")!

    static func openDonation() { NSWorkspace.shared.open(donateURL) }
}

/// Pulsante "Dona con PayPal".
struct DonateButton: View {
    var prominent = false

    var body: some View {
        Button { Branding.openDonation() } label: {
            Label("Dona con PayPal", systemImage: "heart.fill")
        }
        .buttonStyle(GlassButtonStyle(prominent: prominent))
        .help("Sostieni Estrattore con una donazione PayPal a \(Branding.paypalEmail)")
    }
}

/// Barra in fondo alla finestra: firma dell'autore e donazione.
struct FooterBar: View {
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").foregroundStyle(.tint)
            Text(Branding.author).font(.system(size: 12, weight: .semibold, design: .rounded))
            Spacer()
            Text("Ti piace Estrattore?").font(.caption).foregroundStyle(.secondary)
            DonateButton()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassPanel(cornerRadius: 18)
    }
}
