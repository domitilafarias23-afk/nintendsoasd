import Foundation
import ZIPFoundation

enum ROMImportError: LocalizedError {
    case unsupportedFormat, noROMFound, tooLarge

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat: return "Escolha um arquivo .z64, .n64 ou .zip."
        case .noROMFound: return "O ZIP não contém uma ROM .z64 ou .n64."
        case .tooLarge: return "A ROM excede o limite de segurança de 128 MiB."
        }
    }
}

enum ROMImporter {
    static let maxROMSize: Int64 = 128 * 1024 * 1024

    static func importFile(from source: URL) throws -> URL {
        let didAccess = source.startAccessingSecurityScopedResource()
        defer {
            if didAccess { source.stopAccessingSecurityScopedResource() }
        }

        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("ROMs", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        switch source.pathExtension.lowercased() {
        case "z64", "n64":
            let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard Int64(size) <= maxROMSize else { throw ROMImportError.tooLarge }
            let target = folder.appendingPathComponent(UUID().uuidString)
                .appendingPathExtension(source.pathExtension.lowercased())
            try FileManager.default.copyItem(at: source, to: target)
            return target

        case "zip":
            let archive = try Archive(url: source, accessMode: .read)
            for entry in archive {
                let components = entry.path.split(separator: "/")
                guard entry.type == .file,
                      !entry.path.hasPrefix("/"),
                      !components.contains(".."),
                      entry.uncompressedSize > 0,
                      entry.uncompressedSize <= UInt(maxROMSize),
                      ["z64", "n64"].contains(URL(fileURLWithPath: entry.path).pathExtension.lowercased())
                else { continue }

                let ext = URL(fileURLWithPath: entry.path).pathExtension.lowercased()
                let target = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
                _ = try archive.extract(entry, to: target)
                return target
            }
            throw ROMImportError.noROMFound

        default:
            throw ROMImportError.unsupportedFormat
        }
    }
}
