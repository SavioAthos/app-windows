import Foundation
import Darwin
import IOKit
import Metal

/// Campiona ogni secondo l'uso di CPU (totale e per core), GPU e RAM.
@MainActor
final class SystemMonitor: ObservableObject {
    static let shared = SystemMonitor()
    static let historyLength = 90

    @Published var cpu: Double = 0
    @Published var perCore: [Double] = []
    @Published var gpu: Double?
    @Published var ramUsed: UInt64 = 0
    @Published var ramTotal: UInt64 = ProcessInfo.processInfo.physicalMemory
    @Published var cpuHistory: [Double] = []
    @Published var gpuHistory: [Double] = []
    @Published var ramHistory: [Double] = []
    /// Numero di lavori Metal avviati da Estrattore in questo momento.
    @Published var appGPUJobs = 0
    let gpuName: String
    let gpuNames: [String]

    private var timer: Timer?
    private var previousTicks: [[UInt64]] = []

    var ramFraction: Double { ramTotal == 0 ? 0 : Double(ramUsed) / Double(ramTotal) }

    private init() {
        gpuName = MTLCreateSystemDefaultDevice()?.name ?? "GPU"
        gpuNames = MTLCopyAllDevices().map { $0.name }
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sample() }
        }
    }

    func sample() {
        sampleCPU()
        sampleRAM()
        gpu = Self.readGPUUtilization()
        push(&cpuHistory, cpu)
        push(&ramHistory, ramFraction)
        push(&gpuHistory, gpu ?? 0)
    }

    private func push(_ arr: inout [Double], _ v: Double) {
        arr.append(v)
        if arr.count > Self.historyLength { arr.removeFirst(arr.count - Self.historyLength) }
    }

    // MARK: CPU

    private func sampleCPU() {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard kr == KERN_SUCCESS, let info else { return }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        var ticks: [[UInt64]] = []
        for i in 0..<Int(cpuCount) {
            let base = Int(CPU_STATE_MAX) * i
            let user = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            let sys = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            let nice = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
            let idle = UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            ticks.append([user, sys, nice, idle])
        }
        if previousTicks.count == ticks.count {
            var cores: [Double] = []
            var busyAll: UInt64 = 0, totalAll: UInt64 = 0
            for (now, old) in zip(ticks, previousTicks) {
                let d = zip(now, old).map { $0 >= $1 ? $0 - $1 : 0 }
                let busy = d[0] + d[1] + d[2]
                let total = busy + d[3]
                busyAll += busy; totalAll += total
                cores.append(total == 0 ? 0 : Double(busy) / Double(total))
            }
            perCore = cores
            cpu = totalAll == 0 ? 0 : Double(busyAll) / Double(totalAll)
        }
        previousTicks = ticks
    }

    // MARK: RAM (come "Memoria usata" di Monitoraggio Attività)

    private func sampleRAM() {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return }
        let page = UInt64(vm_kernel_page_size)
        let appMemory = UInt64(stats.internal_page_count) - min(UInt64(stats.purgeable_count), UInt64(stats.internal_page_count))
        let used = (appMemory + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
        ramUsed = min(used, ramTotal)
    }

    // MARK: GPU (IOKit → IOAccelerator → PerformanceStatistics)

    nonisolated static func readGPUUtilization() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }
        var best: Double?
        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            var props: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(entry, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = props?.takeRetainedValue() as? [String: Any],
               let perf = dict["PerformanceStatistics"] as? [String: Any] {
                for key in ["Device Utilization %", "GPU Activity(%)", "Renderer Utilization %"] {
                    if let n = perf[key] as? NSNumber {
                        best = max(best ?? 0, min(1, n.doubleValue / 100))
                        break
                    }
                }
            }
            IOObjectRelease(entry)
            entry = IOIteratorNext(iterator)
        }
        return best
    }
}

extension UInt64 {
    var gigabytes: String { String(format: "%.1f GB", Double(self) / 1_073_741_824) }
}
