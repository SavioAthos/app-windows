import Foundation
import Metal

/// Calcolo del CRC32 sulla GPU con Metal.
///
/// Cosa fa davvero la GPU: il file viene diviso in blocchi da 16 KB; ogni thread della GPU calcola
/// il CRC32 di un blocco, migliaia di blocchi in parallelo. La CPU poi unisce i CRC parziali
/// (crc32_combine). Serve a verificare che i file estratti corrispondano ai CRC dell'archivio.
/// La decompressione vera e propria (LZMA, RAR, Deflate…) è sequenziale per natura e resta sulla CPU.
final class GPUChecksum {
    static let shared = GPUChecksum()

    let device: MTLDevice?
    private let pipeline: MTLComputePipelineState?
    private let queue: MTLCommandQueue?
    private let tableBuffer: MTLBuffer?
    private let lock = NSLock()

    let chunkSize = 16 * 1024
    let batchSize = 64 * 1024 * 1024

    var isAvailable: Bool { pipeline != nil }
    var deviceName: String { device?.name ?? "nessuna GPU Metal" }

    private static let shaderSource = """
    #include <metal_stdlib>
    using namespace metal;

    kernel void crc32_chunks(device const uchar *data   [[buffer(0)]],
                             constant uint      *table  [[buffer(1)]],
                             device uint        *out    [[buffer(2)]],
                             constant uint      &chunk  [[buffer(3)]],
                             constant uint      &total  [[buffer(4)]],
                             uint gid [[thread_position_in_grid]])
    {
        uint start = gid * chunk;
        if (start >= total) { return; }
        uint end = min(start + chunk, total);
        uint c = 0xFFFFFFFFu;
        for (uint i = start; i < end; i++) {
            c = table[(c ^ (uint)data[i]) & 0xFFu] ^ (c >> 8);
        }
        out[gid] = c ^ 0xFFFFFFFFu;
    }
    """

    private init() {
        let dev = MTLCreateSystemDefaultDevice()
        device = dev
        var pso: MTLComputePipelineState?
        var q: MTLCommandQueue?
        var tb: MTLBuffer?
        if let dev {
            do {
                let lib = try dev.makeLibrary(source: Self.shaderSource, options: nil)
                if let fn = lib.makeFunction(name: "crc32_chunks") {
                    pso = try dev.makeComputePipelineState(function: fn)
                    q = dev.makeCommandQueue()
                    tb = CRC32.table.withUnsafeBytes { raw in
                        dev.makeBuffer(bytes: raw.baseAddress!, length: raw.count, options: .storageModeShared)
                    }
                }
            } catch {
                NSLog("Estrattore: Metal non disponibile: \(error)")
            }
        }
        pipeline = pso
        queue = q
        tableBuffer = tb
    }

    /// CRC32 di un file. Usa la GPU se disponibile, altrimenti la CPU.
    func crc32(of url: URL, progress: (Int64) -> Void) throws -> UInt32 {
        guard let device, let pipeline, let queue, let tableBuffer else {
            return try cpuCRC32(of: url, progress: progress)
        }
        // Un solo calcolo GPU alla volta: i buffer condivisi sono grandi.
        lock.lock(); defer { lock.unlock() }

        guard let dataBuf = device.makeBuffer(length: batchSize, options: .storageModeShared),
              let outBuf = device.makeBuffer(length: (batchSize / chunkSize) * 4, options: .storageModeShared) else {
            return try cpuCRC32(of: url, progress: progress)
        }

        let fd = open(url.path, O_RDONLY)
        guard fd >= 0 else { throw CocoaError(.fileReadNoSuchFile) }
        defer { close(fd) }

        let fullOp = CRC32.combineOperator(length: chunkSize)
        var crc: UInt32 = 0
        let base = dataBuf.contents()

        while true {
            // Riempie il buffer condiviso direttamente dal disco.
            var filled = 0
            while filled < batchSize {
                let n = read(fd, base + filled, batchSize - filled)
                if n < 0 { throw CocoaError(.fileReadUnknown) }
                if n == 0 { break }
                filled += n
            }
            if filled == 0 { break }

            let chunks = (filled + chunkSize - 1) / chunkSize
            var cs = UInt32(chunkSize)
            var total = UInt32(filled)
            guard let cb = queue.makeCommandBuffer(), let enc = cb.makeComputeCommandEncoder() else {
                throw CocoaError(.featureUnsupported)
            }
            enc.setComputePipelineState(pipeline)
            enc.setBuffer(dataBuf, offset: 0, index: 0)
            enc.setBuffer(tableBuffer, offset: 0, index: 1)
            enc.setBuffer(outBuf, offset: 0, index: 2)
            enc.setBytes(&cs, length: 4, index: 3)
            enc.setBytes(&total, length: 4, index: 4)
            let width = max(1, min(pipeline.maxTotalThreadsPerThreadgroup, 256))
            let groups = (chunks + width - 1) / width
            enc.dispatchThreadgroups(MTLSize(width: groups, height: 1, depth: 1),
                                     threadsPerThreadgroup: MTLSize(width: width, height: 1, depth: 1))
            enc.endEncoding()
            cb.commit()
            cb.waitUntilCompleted()
            if let err = cb.error { throw err }

            let partial = outBuf.contents().bindMemory(to: UInt32.self, capacity: chunks)
            for i in 0..<chunks {
                let len = (i == chunks - 1) ? filled - i * chunkSize : chunkSize
                let op = len == chunkSize ? fullOp : CRC32.combineOperator(length: len)
                crc = CRC32.combine(crc, partial[i], op: op)
            }
            progress(Int64(filled))
            if filled < batchSize { break }
        }
        return crc
    }

    func cpuCRC32(of url: URL, progress: (Int64) -> Void) throws -> UInt32 {
        let h = try FileHandle(forReadingFrom: url)
        defer { try? h.close() }
        var crc: UInt32 = 0
        while let data = try h.read(upToCount: 4 * 1024 * 1024), !data.isEmpty {
            crc = data.withUnsafeBytes { CRC32.update(crc, $0) }
            progress(Int64(data.count))
        }
        return crc
    }
}
