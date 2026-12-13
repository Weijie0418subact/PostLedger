import SwiftUI

/// Pure Swift Code 39 encoder & renderer for Taiwan Mobile Carrier Barcodes (手機條碼 `/XXXXXXX`).
enum Code39Encoder {
    private static let patterns: [Character: String] = [
        "0": "nnnwwnwnn", "1": "wnnwnnnnw", "2": "nnwwnnnnw", "3": "wnwwnnnnn",
        "4": "nnnwwnnnw", "5": "wnnwwnnnn", "6": "nnwwwnnnn", "7": "nnnwnnwnw",
        "8": "wnnwnnwnn", "9": "nnwwnnwnn",
        "A": "wnnnnwnnw", "B": "nnwnnwnnw", "C": "wnwnnwnnn", "D": "nnnnwwnnw",
        "E": "wnnnwwnnn", "F": "nnwnwwnnn", "G": "nnnnnwwnw", "H": "wnnnnwwnn",
        "I": "nnwnnwwnn", "J": "nnnnwwwnn", "K": "wnnnnnnww", "L": "nnwnnnnww",
        "M": "wnwnnnnwn", "N": "nnnnwnnww", "O": "wnnnwnnwn", "P": "nnwnwnnwn",
        "Q": "nnnnnnwww", "R": "wnnnnnwwn", "S": "nnwnnnwwn", "T": "nnnnwnwwn",
        "U": "wwnnnnnnw", "V": "nwwnnnnnw", "W": "wwwnnnnnn", "X": "nwnnwnnnw",
        "Y": "wwnnwnnnn", "Z": "nwwnwnnnn",
        "-": "nwnnnnwnw", ".": "wwnnnnwnn", " ": "nwwnnnwnn", "$": "nwnwnwnnn",
        "/": "nwnwnnnwn", "+": "nwnnnwnwn", "%": "nnnwnwnwn", "*": "nwnnwnwnn"
    ]

    /// Validates Taiwan e-invoice mobile barcode format (`/` followed by 7 characters from `0-9A-Z.+-`).
    static func isValidMobileCarrier(_ code: String) -> Bool {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard trimmed.count == 8, trimmed.first == "/" else { return false }
        let allowed = CharacterSet(charactersIn: "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ.+-")
        return trimmed.dropFirst().unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    struct BarSegment: Sendable {
        let isBlack: Bool
        let units: CGFloat
    }

    static func encode(_ value: String) -> [BarSegment]? {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !normalized.isEmpty else { return nil }
        let wrapped = "*\(normalized)*"

        var segments: [BarSegment] = []
        for (idx, char) in wrapped.enumerated() {
            guard let pattern = patterns[char] else { return nil }
            for (elemIdx, widthChar) in pattern.enumerated() {
                let isBar = elemIdx.isMultiple(of: 2)
                let units: CGFloat = (widthChar == "w") ? 2.5 : 1.0
                segments.append(BarSegment(isBlack: isBar, units: units))
            }
            if idx < wrapped.count - 1 {
                // Inter-character narrow white space
                segments.append(BarSegment(isBlack: false, units: 1.0))
            }
        }
        return segments
    }
}

struct Code39BarcodeView: View {
    let code: String

    var body: some View {
        if let segments = Code39Encoder.encode(code) {
            let totalUnits = segments.reduce(0.0) { $0 + $1.units }
            Canvas { context, size in
                let quietZone: CGFloat = 12
                let drawableWidth = max(1, size.width - quietZone * 2)
                let unitWidth = drawableWidth / totalUnits
                var x = quietZone

                for segment in segments {
                    let w = segment.units * unitWidth
                    if segment.isBlack {
                        let rect = CGRect(x: x, y: 0, width: w, height: size.height)
                        context.fill(Path(rect), with: .color(.black))
                    }
                    x += w
                }
            }
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        } else {
            ContentUnavailableView(
                "條碼格式不支援",
                systemImage: "barcode.viewfinder",
                description: Text("手機條碼須為 / 開頭加上 7 碼英數字或 . + -")
            )
        }
    }
}
