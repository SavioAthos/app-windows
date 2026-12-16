import SwiftUI
import AppKit

struct AppTheme: Identifiable, Hashable {
    let id: String
    let name: String
    let colors: [Color]
    let accent: Color

    static let all: [AppTheme] = [
        AppTheme(id: "aurora", name: "Aurora",
                 colors: [Color(red: 0.33, green: 0.20, blue: 0.85), Color(red: 0.10, green: 0.62, blue: 0.90), Color(red: 0.20, green: 0.88, blue: 0.62)],
                 accent: Color(red: 0.42, green: 0.40, blue: 1.0)),
        AppTheme(id: "oceano", name: "Oceano",
                 colors: [Color(red: 0.02, green: 0.20, blue: 0.45), Color(red: 0.00, green: 0.48, blue: 0.75), Color(red: 0.30, green: 0.85, blue: 0.95)],
                 accent: Color(red: 0.0, green: 0.60, blue: 0.95)),
        AppTheme(id: "tramonto", name: "Tramonto",
                 colors: [Color(red: 0.95, green: 0.35, blue: 0.35), Color(red: 0.98, green: 0.58, blue: 0.25), Color(red: 0.80, green: 0.25, blue: 0.62)],
                 accent: Color(red: 0.98, green: 0.45, blue: 0.30)),
        AppTheme(id: "foresta", name: "Foresta",
                 colors: [Color(red: 0.05, green: 0.30, blue: 0.20), Color(red: 0.20, green: 0.58, blue: 0.35), Color(red: 0.70, green: 0.85, blue: 0.40)],
                 accent: Color(red: 0.22, green: 0.70, blue: 0.40)),
        AppTheme(id: "lavanda", name: "Lavanda",
                 colors: [Color(red: 0.75, green: 0.68, blue: 0.98), Color(red: 0.95, green: 0.75, blue: 0.90), Color(red: 0.62, green: 0.82, blue: 0.98)],
                 accent: Color(red: 0.55, green: 0.42, blue: 0.95)),
        AppTheme(id: "grafite", name: "Grafite",
                 colors: [Color(red: 0.12, green: 0.12, blue: 0.14), Color(red: 0.28, green: 0.29, blue: 0.33), Color(red: 0.45, green: 0.47, blue: 0.52)],
                 accent: Color(red: 0.62, green: 0.66, blue: 0.75)),
        AppTheme(id: "vetro", name: "Vetro puro",
                 colors: [Color.clear, Color.clear, Color.clear],
                 accent: .accentColor)
    ]

    static func byID(_ id: String) -> AppTheme { all.first { $0.id == id } ?? all[0] }
    var isPureGlass: Bool { id == "vetro" }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case sistema, chiaro, scuro
    var id: String { rawValue }
    var label: String {
        switch self {
        case .sistema: return "Come il sistema"
        case .chiaro: return "Chiaro"
        case .scuro: return "Scuro"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .sistema: return nil
        case .chiaro: return .light
        case .scuro: return .dark
        }
    }
}

/// Sfondo: vetro "dietro la finestra" di macOS + sfumatura animata del tema.
struct ThemeBackground: View {
    let theme: AppTheme
    @State private var drift = false

    var body: some View {
        ZStack {
            VisualEffectBackground(material: .underWindowBackground, blending: .behindWindow)
            if !theme.isPureGlass {
                LinearGradient(colors: theme.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .opacity(0.55)
                GeometryReader { geo in
                    ZStack {
                        Circle().fill(theme.colors[0]).frame(width: geo.size.width * 0.55)
                            .offset(x: drift ? -geo.size.width * 0.25 : -geo.size.width * 0.10,
                                    y: drift ? -geo.size.height * 0.20 : -geo.size.height * 0.05)
                        Circle().fill(theme.colors[2]).frame(width: geo.size.width * 0.45)
                            .offset(x: drift ? geo.size.width * 0.28 : geo.size.width * 0.12,
                                    y: drift ? geo.size.height * 0.25 : geo.size.height * 0.10)
                        Circle().fill(theme.colors[1]).frame(width: geo.size.width * 0.35)
                            .offset(x: drift ? geo.size.width * 0.05 : -geo.size.width * 0.08,
                                    y: drift ? geo.size.height * 0.05 : geo.size.height * 0.22)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                    .blur(radius: 90)
                    .opacity(0.65)
                }
            }
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) { drift.toggle() }
        }
    }
}

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blending: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blending
        v.state = .active
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material
        v.blendingMode = blending
    }
}

/// Pannello in vetro: Liquid Glass su macOS 26 (Tahoe), materiale traslucido sulle versioni precedenti.
struct GlassPanel: ViewModifier {
    var cornerRadius: CGFloat = 20
    var tint: Color? = nil

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content.glassEffect(tint.map { Glass.regular.tint($0.opacity(0.25)) } ?? .regular, in: shape)
        } else {
            fallback(content, shape)
        }
        #else
        fallback(content, shape)
        #endif
    }

    @ViewBuilder
    private func fallback(_ content: Content, _ shape: RoundedRectangle) -> some View {
        content
            .background(.ultraThinMaterial, in: shape)
            .background((tint ?? .clear).opacity(0.10), in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.08)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.18), radius: 16, x: 0, y: 8)
    }
}

extension View {
    func glassPanel(cornerRadius: CGFloat = 20, tint: Color? = nil) -> some View {
        modifier(GlassPanel(cornerRadius: cornerRadius, tint: tint))
    }
}

/// Pulsante in vetro.
struct GlassButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .background {
                if prominent {
                    Capsule().fill(.tint)
                } else {
                    Capsule().fill(.ultraThinMaterial)
                }
            }
            .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}
