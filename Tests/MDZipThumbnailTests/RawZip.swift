// A ZIP file with exactly these entries, stored. MDZipBuilder always writes a valid manifest.
import Foundation

enum RawZip {
    static func build(_ files: [(name: String, data: Data)]) -> Data {
        var body = Data(), directory = Data()
        for (name, data) in files {
            let offset = body.count
            var common = Data()
            common.append(le16: 20, 0x800, 0, 0, 0x21)
            common.append(le32: crc32(data), UInt32(data.count), UInt32(data.count))
            common.append(le16: UInt16(name.utf8.count), 0)
            body.append(le32: 0x0403_4B50)
            body.append(common + Data(name.utf8) + data)
            directory.append(le32: 0x0201_4B50)
            directory.append(le16: 20)
            directory.append(common)
            directory.append(le16: 0, 0, 0)
            directory.append(le32: 0, UInt32(offset))
            directory.append(Data(name.utf8))
        }
        var end = Data()
        end.append(le32: 0x0605_4B50)
        end.append(le16: 0, 0, UInt16(files.count), UInt16(files.count))
        end.append(le32: UInt32(directory.count), UInt32(body.count))
        end.append(le16: 0)
        return body + directory + end
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 { crc = crc & 1 == 1 ? crc >> 1 ^ 0xEDB8_8320 : crc >> 1 }
        }
        return ~crc
    }
}

private extension Data {
    mutating func append(le16 values: UInt16...) {
        for value in values { Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) } }
    }
    mutating func append(le32 values: UInt32...) {
        for value in values { Swift.withUnsafeBytes(of: value.littleEndian) { append(contentsOf: $0) } }
    }
}
