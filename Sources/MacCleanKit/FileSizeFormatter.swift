import Foundation

public enum FileSizeFormatter {
    private static let style = ByteCountFormatStyle(style: .file, allowedUnits: .all, spellsOutZero: false)
        .locale(Locale(identifier: EnglishLocale.identifier))

    public static func format(_ bytes: some BinaryInteger) -> String {
        style.format(Int64(bytes))
    }
}
