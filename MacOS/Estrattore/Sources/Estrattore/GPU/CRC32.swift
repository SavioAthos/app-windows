import Foundation

/// CRC32 (IEEE 802.3, polinomio riflesso 0xEDB88320), lo stesso usato da ZIP, 7z e RAR.
enum CRC32 {
    static let poly: UInt32 = 0xEDB88320

    static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? (c >> 1) ^ poly : c >> 1 }
        return c
    }

    static func update(_ crc: UInt32, _ buffer: UnsafeRawBufferPointer) -> UInt32 {
        var c = ~crc
        table.withUnsafeBufferPointer { t in
            for b in buffer { c = t[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        }
        return ~c
    }

    // MARK: Combinazione di CRC (stesso algoritmo di zlib crc32_combine)
    // Permette di calcolare in parallelo il CRC di tanti blocchi sulla GPU e poi unirli.

    private static func multModP(_ a0: UInt32, _ b0: UInt32) -> UInt32 {
        let a = a0
        var b = b0
        var m: UInt32 = 1 << 31
        var p: UInt32 = 0
        while true {
            if (a & m) != 0 {
                p ^= b
                if (a & (m &- 1)) == 0 { break }
            }
            m >>= 1
            if m == 0 { break }
            b = (b & 1) != 0 ? (b >> 1) ^ poly : b >> 1
        }
        return p
    }

    private static let x2nTable: [UInt32] = {
        var t = [UInt32](repeating: 0, count: 32)
        var p: UInt32 = 1 << 30
        t[0] = p
        for n in 1..<32 { p = multModP(p, p); t[n] = p }
        return t
    }()

    /// Operatore per combinare con un blocco di `length` byte.
    static func combineOperator(length: Int) -> UInt32 {
        var n = UInt64(length)
        var k = 3
        var p: UInt32 = 1 << 31
        while n != 0 {
            if (n & 1) != 0 { p = multModP(x2nTable[k & 31], p) }
            n >>= 1
            k += 1
        }
        return p
    }

    /// CRC(A + B) dati CRC(A), CRC(B) e l'operatore per la lunghezza di B.
    static func combine(_ crcA: UInt32, _ crcB: UInt32, op: UInt32) -> UInt32 {
        multModP(op, crcA) ^ crcB
    }
}
