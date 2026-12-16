import Foundation
import Compression

/// Zero-dependency ZIP extractor & IEEE 802.3 CRC32 helper for Nordic nRF5 DFU (.zip / .bin) watchface packages.
enum NRF5PackageHelper {
    struct ExtractedDFUPackage {
        let initPacket: Data?
        let firmwareOrDialData: Data
        let displayName: String
    }

    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                if (crc & 1) != 0 {
                    crc = (crc >> 1) ^ 0xEDB88320
                } else {
                    crc >>= 1
                }
            }
        }
        return crc ^ 0xFFFFFFFF
    }

    /// Parses either a raw `.bin` file or a `.zip` package (extracting `.dat` init packet and `.bin` payload).
    static func parsePackage(data: Data, fileName: String) -> ExtractedDFUPackage {
        let lower = fileName.lowercased()
        guard lower.hasSuffix(".zip"), data.count > 30, data[0] == 0x50, data[1] == 0x4B else {
            return ExtractedDFUPackage(initPacket: nil, firmwareOrDialData: data, displayName: fileName)
        }

        let entries = extractZipEntries(from: data)
        var datData: Data? = nil
        var binData: Data? = nil
        var binName: String = fileName

        for (name, content) in entries {
            let l = name.lowercased()
            if l.hasSuffix(".dat") && datData == nil {
                datData = content
            } else if l.hasSuffix(".bin") {
                if binData == nil || content.count > (binData?.count ?? 0) {
                    binData = content
                    binName = (name as NSString).lastPathComponent
                }
            }
        }

        if let bin = binData, !bin.isEmpty {
            return ExtractedDFUPackage(initPacket: datData, firmwareOrDialData: bin, displayName: binName)
        }
        return ExtractedDFUPackage(initPacket: nil, firmwareOrDialData: data, displayName: fileName)
    }

    /// Lightweight Local File Header ZIP reader supporting Store (0) and Deflate (8) via Apple Compression framework.
    private static func extractZipEntries(from data: Data) -> [(String, Data)] {
        var results: [(String, Data)] = []
        let bytes = [UInt8](data)
        let count = bytes.count
        var offset = 0

        while offset + 30 <= count {
            // Local file header signature: 0x04034b50
            guard bytes[offset] == 0x50,
                  bytes[offset + 1] == 0x4B,
                  bytes[offset + 2] == 0x03,
                  bytes[offset + 3] == 0x04 else {
                break
            }

            let method = UInt16(bytes[offset + 8]) | (UInt16(bytes[offset + 9]) << 8)
            let compSize = Int(readUInt32LE(bytes, offset + 18))
            let uncompSize = Int(readUInt32LE(bytes, offset + 22))
            let nameLen = Int(UInt16(bytes[offset + 26]) | (UInt16(bytes[offset + 27]) << 8))
            let extraLen = Int(UInt16(bytes[offset + 28]) | (UInt16(bytes[offset + 29]) << 8))

            let nameStart = offset + 30
            let dataStart = nameStart + nameLen + extraLen
            let dataEnd = dataStart + compSize

            guard dataEnd <= count, nameStart + nameLen <= count else { break }

            let nameData = Data(bytes[nameStart..<(nameStart + nameLen)])
            let entryName = String(data: nameData, encoding: .utf8) ?? "entry"
            let rawPayload = Data(bytes[dataStart..<dataEnd])

            if method == 0 {
                results.append((entryName, rawPayload))
            } else if method == 8, uncompSize > 0, let inflated = inflateRawDeflate(rawPayload, expectedSize: uncompSize) {
                results.append((entryName, inflated))
            }

            offset = dataEnd
        }

        return results
    }

    private static func readUInt32LE(_ bytes: [UInt8], _ idx: Int) -> UInt32 {
        let b0 = UInt32(bytes[idx])
        let b1 = UInt32(bytes[idx + 1]) << 8
        let b2 = UInt32(bytes[idx + 2]) << 16
        let b3 = UInt32(bytes[idx + 3]) << 24
        return b0 | b1 | b2 | b3
    }

    private static func inflateRawDeflate(_ compressed: Data, expectedSize: Int) -> Data? {
        let dstCapacity = max(expectedSize + 64, compressed.count * 4)
        var dstBuffer = [UInt8](repeating: 0, count: dstCapacity)
        let decodedCount = compressed.withUnsafeBytes { srcPtr -> Int in
            guard let base = srcPtr.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_decode_buffer(&dstBuffer, dstCapacity, base, compressed.count, nil, COMPRESSION_ZLIB)
        }
        guard decodedCount > 0 else { return nil }
        return Data(dstBuffer.prefix(decodedCount))
    }
}
