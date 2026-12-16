import SwiftUI
import Metal

struct AboutView: View {
    @AppStorage(PrefKey.theme) private var themeID = "aurora"

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "Versione \(v) (\(b))"
    }

    private var architecture: String {
        #if arch(arm64)
        return "Apple Silicon (arm64) · binario universale"
        #else
        var translated: Int32 = 0
        var size = MemoryLayout<Int32>.size
        let rosetta = sysctlbyname("sysctl.proc_translated", &translated, &size, nil, 0) == 0 && translated == 1
        return rosetta ? "Intel (x86_64) tramite Rosetta" : "Intel (x86_64) · binario universale"
        #endif
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(AppTheme.byID(themeID).accent.gradient)
                        .frame(width: 84, height: 84)
                    Image(systemName: "archivebox.fill").font(.system(size: 40)).foregroundStyle(.white)
                }
                Text("Estrattore").font(.largeTitle.bold())
                Text(version).foregroundStyle(.secondary)
                Text(Branding.author).font(.headline)
                DonateButton(prominent: true)

                VStack(alignment: .leading, spacing: 8) {
                    row("Architettura", architecture)
                    row("Sistema", ProcessInfo.processInfo.operatingSystemVersionString)
                    row("GPU", GPUChecksum.shared.deviceName)
                    row("Metal", GPUChecksum.shared.isAvailable ? "attivo (verifica CRC32)" : "non disponibile: verifica su CPU")
                    row("Formati", "ZIP, RAR (v4/v5, multivolume), 7Z, TAR, TAR.GZ/BZ2/XZ/ZST, GZ, BZ2, XZ, ZST, LZ, ISO, CAB, archivi divisi .001, e altri tramite 7-Zip")
                    row("Recupero", "volumi .rev (rar rc), recovery record (rar r), PAR2 (par2 r)")
                }
                .padding(14)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 6) {
                    Text("Cosa fa la GPU").font(.headline)
                    Text("Decomprimere LZMA, RAR o Deflate richiede di elaborare i dati in ordine, byte dopo byte: per questo nessun estrattore reale usa la GPU per decomprimere. Estrattore usa la GPU (Metal) dove aiuta davvero: divide i file estratti in blocchi da 16 KB e ne calcola i CRC32 in parallelo su migliaia di thread, per confermare che ogni file corrisponda all'originale.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 4) {
                    Text("\(Branding.author) · Donazioni PayPal: \(Branding.paypalEmail)")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("Componenti di terze parti").font(.headline)
                    Text("7-Zip © Igor Pavlov (GNU LGPL + restrizione unRAR) · UnRAR e RAR © Alexander Roshal (licenza UnRAR freeware / RAR shareware) · par2cmdline (GPL) · libarchive bsdtar (BSD).")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(24)
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(k).foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
            Text(v).textSelection(.enabled)
            Spacer(minLength: 0)
        }
        .font(.callout)
    }
}
