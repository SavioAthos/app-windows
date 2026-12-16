import SwiftUI

/// Monitor in tempo reale di CPU, GPU e RAM.
struct MonitorPanel: View {
    @EnvironmentObject private var monitor: SystemMonitor
    @EnvironmentObject private var store: AppStore

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("Monitor di sistema", systemImage: "waveform.path.ecg")
                    .font(.headline)
                Spacer()
                Circle().fill(store.runningCount > 0 ? Color.green : Color.secondary)
                    .frame(width: 8, height: 8)
                Text(store.runningCount > 0 ? "\(store.runningCount) in corso" : "inattivo")
                    .font(.caption).foregroundStyle(.secondary)
            }

            GaugeCard(title: "CPU", symbol: "cpu", value: monitor.cpu,
                      detail: "\(monitor.perCore.count) core", history: monitor.cpuHistory, color: .blue) {
                CoreBars(values: monitor.perCore)
            }

            GaugeCard(title: "GPU", symbol: "display", value: monitor.gpu ?? 0,
                      detail: monitor.gpu == nil ? "n.d." : monitor.gpuName,
                      history: monitor.gpuHistory, color: .purple) {
                HStack(spacing: 6) {
                    Circle().fill(monitor.appGPUJobs > 0 ? Color.purple : Color.secondary.opacity(0.5))
                        .frame(width: 7, height: 7)
                    Text(monitor.appGPUJobs > 0 ? "Metal attivo: verifica CRC32 in corso" : "Metal in attesa (usato per la verifica CRC32)")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }

            GaugeCard(title: "RAM", symbol: "memorychip", value: monitor.ramFraction,
                      detail: "\(monitor.ramUsed.gigabytes) di \(monitor.ramTotal.gigabytes)",
                      history: monitor.ramHistory, color: .green) { EmptyView() }

            Spacer(minLength: 0)

            Text("La decompressione usa la CPU (algoritmi sequenziali). La GPU calcola in parallelo i CRC32 per verificare i file estratti.")
                .font(.caption2).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .glassPanel(cornerRadius: 24)
    }
}

struct GaugeCard<Extra: View>: View {
    let title: String
    let symbol: String
    let value: Double
    let detail: String
    let history: [Double]
    let color: Color
    @ViewBuilder var extra: () -> Extra

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(color.opacity(0.18), lineWidth: 7)
                    Circle().trim(from: 0, to: max(0.001, min(1, value)))
                        .stroke(color.gradient, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(.easeOut(duration: 0.6), value: value)
                    Text("\(Int((value * 100).rounded()))%")
                        .font(.system(size: 12, weight: .bold, design: .rounded)).monospacedDigit()
                }
                .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Label(title, systemImage: symbol).font(.subheadline.bold())
                    Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
            }
            Sparkline(values: history, color: color).frame(height: 34)
            extra()
        }
        .padding(12)
        .background(.thinMaterial.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.15)))
    }
}

struct Sparkline: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let n = max(values.count, 2)
            let step = geo.size.width / CGFloat(SystemMonitor.historyLength - 1)
            let offset = geo.size.width - step * CGFloat(n - 1)
            let points: [CGPoint] = values.enumerated().map { i, v in
                CGPoint(x: offset + CGFloat(i) * step,
                        y: geo.size.height * (1 - CGFloat(max(0, min(1, v)))))
            }
            ZStack {
                if points.count > 1 {
                    Path { p in
                        p.move(to: CGPoint(x: points[0].x, y: geo.size.height))
                        points.forEach { p.addLine(to: $0) }
                        p.addLine(to: CGPoint(x: points[points.count - 1].x, y: geo.size.height))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [color.opacity(0.35), color.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    Path { p in
                        p.addLines(points)
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineJoin: .round))
                }
            }
        }
    }
}

struct CoreBars: View {
    let values: [Double]
    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, v in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.blue.opacity(0.35 + 0.65 * v))
                    .frame(height: max(2, 18 * v))
                    .frame(maxWidth: .infinity, maxHeight: 18, alignment: .bottom)
            }
        }
        .frame(height: 18)
    }
}
