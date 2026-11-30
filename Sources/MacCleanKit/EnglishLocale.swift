import Foundation

public enum EnglishLocale {
    public static let identifier = "en_US"

    public static func enforce() {
        UserDefaults.standard.setVolatileDomain(
            ["AppleLocale": identifier, "AppleLanguages": ["en"]],
            forName: UserDefaults.argumentDomain
        )
    }
}
