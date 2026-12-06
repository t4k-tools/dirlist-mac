import Foundation

enum AppLanguage: String, CaseIterable {
    case it, en

    var strings: AppStrings {
        switch self {
        case .it: Self.italian
        case .en: Self.english
        }
    }

    private static let italian = AppStrings(language: .it)
    private static let english = AppStrings(language: .en)
}

struct AppStrings {
    let language: AppLanguage
    let locale: Locale
    private let entries: [String: String]

    init(language: AppLanguage, bundle: Bundle = .main) {
        self.language = language
        locale = Locale(identifier: language.rawValue)
        let url = bundle.url(forResource: language.rawValue, withExtension: "ext")
        let data = url.flatMap { try? Data(contentsOf: $0) }
        entries = data.flatMap { try? PropertyListDecoder().decode([String: String].self, from: $0) } ?? [:]
    }

    subscript(_ key: String) -> String {
        entries[key] ?? (language == .en ? AppLanguage.it.strings[key] : key)
    }

    func format(_ key: String, _ arguments: String...) -> String {
        String(format: self[key], locale: locale, arguments: arguments)
    }

    func number(_ count: Int) -> String {
        count.formatted(.number.locale(locale))
    }

    func items(_ count: Int) -> String {
        count == 1 ? self["oneItem"] : format("items", number(count))
    }
}
