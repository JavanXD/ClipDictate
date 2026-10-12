import Foundation

/// Marketing + build version for ClipDictate bundles and GitHub release tags.
struct AppVersion: Equatable, Comparable, Codable, Sendable {
    /// `CFBundleShortVersionString` style, e.g. `"0.1.11"`.
    let marketing: String
    /// `CFBundleVersion` integer build, when known.
    let build: Int?

    init(marketing: String, build: Int? = nil) {
        self.marketing = Self.normalizedMarketing(marketing)
        self.build = build
    }

    /// Convenience for tests / plist strings.
    init(marketing: String, build: String) {
        let trimmed = build.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(marketing: marketing, build: trimmed.isEmpty ? nil : Int(trimmed))
    }

    /// Parses `"0.1.11"`, `"v0.1.11"`, or `"0.1.11 (11)"`.
    static func parse(_ raw: String, build: Int? = nil) -> AppVersion? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if text.lowercased().hasPrefix("v") {
            text = String(text.dropFirst())
        }

        var resolvedBuild = build
        if let open = text.firstIndex(of: "("),
           let close = text.firstIndex(of: ")"),
           open < close {
            let inside = text[text.index(after: open)..<close]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let parsed = Int(inside) {
                resolvedBuild = parsed
            }
            text = String(text[..<open]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let marketing = normalizedMarketing(text)
        guard !marketing.isEmpty, marketing.contains(where: { $0.isNumber }) else {
            return nil
        }
        return AppVersion(marketing: marketing, build: resolvedBuild)
    }

    static func fromReleaseTag(_ tag: String) -> AppVersion? {
        parse(tag)
    }

    static func fromBundle(_ bundle: Bundle = .main) -> AppVersion {
        let marketing = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "0.0.0"
        let buildRaw = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        let build = buildRaw.flatMap(Int.init)
        return AppVersion(marketing: marketing, build: build)
    }

    var displayString: String {
        if let build {
            return "\(marketing) (\(build))"
        }
        return marketing
    }

    var description: String { displayString }

    /// True when `self` is strictly older than `other`.
    /// When either side lacks a build number, only marketing versions are compared.
    func isOlderThan(_ other: AppVersion) -> Bool {
        let left = marketingComponents
        let right = other.marketingComponents
        let count = max(left.count, right.count)
        for index in 0..<count {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a != b { return a < b }
        }
        guard let leftBuild = build, let rightBuild = other.build else {
            return false
        }
        return leftBuild < rightBuild
    }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        lhs.isOlderThan(rhs)
    }

    private var marketingComponents: [Int] {
        marketing
            .split(separator: ".")
            .map { part in
                let digits = part.prefix(while: { $0.isNumber })
                return Int(digits) ?? 0
            }
    }

    private static func normalizedMarketing(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
    }
}
