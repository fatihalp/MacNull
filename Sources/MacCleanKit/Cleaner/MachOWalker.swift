import Foundation
import MachO

public enum MachOWalker {

    public static func fatBinaries(in bundleURL: URL) -> [URL] {
        let contents = bundleURL.appending(path: "Contents")
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey]
        let keySet = Set(keys)
        guard let enumerator = fm.enumerator(
            at: contents,
            includingPropertiesForKeys: keys,
            options: []
        ) else { return [] }

        var seen: Set<InodeKey> = []
        var results: [URL] = []

        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: keySet),
                  values.isSymbolicLink != true,
                  values.isRegularFile == true,
                  (values.fileSize ?? 0) >= 28
            else { continue }

            guard isFatMachO(url: url) else { continue }
            guard let key = InodeKey(url: url), seen.insert(key).inserted else { continue }
            results.append(url)
        }

        return results
    }

    public static func architectures(at url: URL) -> Set<BinaryArch> {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return [] }
        defer { try? handle.close() }
        guard let headerData = try? handle.read(upToCount: 4096), headerData.count >= 12 else {
            return []
        }

        let magic = headerData.readUInt32(at: 0)
        switch magic {
        case FAT_MAGIC, FAT_CIGAM:
            return parseFatArchitectures(headerData, is64Bit: false)
        case FAT_MAGIC_64, FAT_CIGAM_64:
            return parseFatArchitectures(headerData, is64Bit: true)
        case MH_MAGIC, MH_MAGIC_64:
            let cpuType = cpu_type_t(bitPattern: headerData.readUInt32(at: 4))
            let cpuSubtype = cpu_subtype_t(bitPattern: headerData.readUInt32(at: 8))
            return binaryArch(cpuType: cpuType, cpuSubtype: cpuSubtype).map { [$0] } ?? []
        case MH_CIGAM, MH_CIGAM_64:
            let cpuType = cpu_type_t(bitPattern: headerData.readUInt32(at: 4).byteSwapped)
            let cpuSubtype = cpu_subtype_t(bitPattern: headerData.readUInt32(at: 8).byteSwapped)
            return binaryArch(cpuType: cpuType, cpuSubtype: cpuSubtype).map { [$0] } ?? []
        default:
            return []
        }
    }

    static func isFatMachO(url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 4), data.count == 4 else { return false }
        let magic = data.readUInt32(at: 0)
        return magic == FAT_MAGIC || magic == FAT_CIGAM || magic == FAT_MAGIC_64 || magic == FAT_CIGAM_64
    }

    private static func parseFatArchitectures(_ data: Data, is64Bit: Bool) -> Set<BinaryArch> {
        let count = Int(UInt32(bigEndian: data.readUInt32(at: 4)))
        let stride = is64Bit ? 32 : 20
        let maxReadable = min(count, (data.count - 8) / stride)
        guard maxReadable > 0 else { return [] }

        var archs: Set<BinaryArch> = []
        for index in 0..<maxReadable {
            let offset = 8 + index * stride
            let cpuType = cpu_type_t(bitPattern: UInt32(bigEndian: data.readUInt32(at: offset)))
            let cpuSubtype = cpu_subtype_t(bitPattern: UInt32(bigEndian: data.readUInt32(at: offset + 4)))
            if let arch = binaryArch(cpuType: cpuType, cpuSubtype: cpuSubtype) {
                archs.insert(arch)
            }
        }
        return archs
    }

    private static func binaryArch(cpuType: cpu_type_t, cpuSubtype: cpu_subtype_t) -> BinaryArch? {
        switch cpuType {
        case CPU_TYPE_X86_64:
            return .x86_64
        case CPU_TYPE_X86:
            return .i386
        case CPU_TYPE_ARM64:
            let subtype = cpuSubtype & ~Int32(bitPattern: CPU_SUBTYPE_MASK)
            return subtype == CPU_SUBTYPE_ARM64E ? .arm64e : .arm64
        default:
            return nil
        }
    }
}

private extension Data {
    func readUInt32(at offset: Int) -> UInt32 {
        withUnsafeBytes { buffer in
            buffer.loadUnaligned(fromByteOffset: offset, as: UInt32.self)
        }
    }
}

struct InodeKey: Hashable {
    let device: dev_t
    let inode: ino_t

    init?(url: URL) {
        var st = stat()
        let path = url.path(percentEncoded: false)
        guard lstat(path, &st) == 0 else { return nil }
        self.device = st.st_dev
        self.inode = st.st_ino
    }
}
