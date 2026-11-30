import Foundation

/// A control layout selected from the ROM header and file name.
struct N64ControlProfile: Equatable {
    let gameTitle: String
    let movementLabel: String
    let aLabel: String
    let bLabel: String
    let zLabel: String
    let cameraLabel: String

    static func detect(for romURL: URL) -> N64ControlProfile {
        let headerTitle = readInternalTitle(from: romURL)
        let fileTitle = romURL.deletingPathExtension().lastPathComponent
        let identity = "\(fileTitle) \(headerTitle)"
            .folding(options: [.diacriticInsensitive, .caseInsensitive],
                     locale: Locale(identifier: "en_US_POSIX"))

        if identity.contains("mario kart") || identity.contains("mariokart") {
            return N64ControlProfile(
                gameTitle: "MARIO KART 64",
                movementLabel: "DIREÇÃO",
                aLabel: "ACELERAR",
                bLabel: "FREIO",
                zLabel: "ITEM",
                cameraLabel: "VISÃO"
            )
        }

        if identity.contains("super mario 64") || identity.contains("mario64") || identity.contains("sm64") {
            return N64ControlProfile(
                gameTitle: "SUPER MARIO 64",
                movementLabel: "MOVER",
                aLabel: "PULAR",
                bLabel: "SOCO",
                zLabel: "AGACHAR",
                cameraLabel: "CÂMERA"
            )
        }

        if identity.contains("ocarina") || identity.contains("majora") || identity.contains("zelda") {
            let title = identity.contains("majora") ? "ZELDA: MAJORA'S MASK" : "ZELDA: OCARINA OF TIME"
            return N64ControlProfile(
                gameTitle: title,
                movementLabel: "MOVER",
                aLabel: "AÇÃO",
                bLabel: "ESPADA",
                zLabel: "MIRAR",
                cameraLabel: "ITENS"
            )
        }

        if identity.contains("goldeneye") || identity.contains("perfect dark") {
            return N64ControlProfile(
                gameTitle: identity.contains("perfect dark") ? "PERFECT DARK" : "GOLDENEYE 007",
                movementLabel: "MOVER",
                aLabel: "AÇÃO",
                bLabel: "ALTERNAR",
                zLabel: "MIRAR",
                cameraLabel: "VISÃO"
            )
        }

        let cleanedTitle = headerTitle.isEmpty ? fileTitle : headerTitle
        return N64ControlProfile(
            gameTitle: cleanedTitle.isEmpty ? "NINTENDO 64" : cleanedTitle.uppercased(),
            movementLabel: "MOVER",
            aLabel: "A",
            bLabel: "B",
            zLabel: "Z",
            cameraLabel: "C"
        )
    }

    private static func readInternalTitle(from url: URL) -> String {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
        defer { try? handle.close() }

        guard let data = try? handle.read(upToCount: 0x40), data.count >= 0x34 else {
            return ""
        }

        var bytes = Array(data)
        let magic = Array(bytes.prefix(4))

        // .n64 stores each 32-bit word in little-endian order.
        if magic == [0x40, 0x12, 0x37, 0x80] {
            for offset in stride(from: 0, through: bytes.count - 4, by: 4) {
                bytes.swapAt(offset, offset + 3)
                bytes.swapAt(offset + 1, offset + 2)
            }
        } else if magic == [0x37, 0x80, 0x40, 0x12] {
            // .v64 uses byte-swapped 16-bit words.
            for offset in stride(from: 0, through: bytes.count - 2, by: 2) {
                bytes.swapAt(offset, offset + 1)
            }
        }

        let titleBytes = bytes[0x20..<0x34].map { byte -> UInt8 in
            (byte >= 0x20 && byte <= 0x7E) ? byte : 0x20
        }
        return String(decoding: titleBytes, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
