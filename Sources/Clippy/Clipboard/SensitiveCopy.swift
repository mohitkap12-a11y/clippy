import Foundation

/// Copies that shouldn't stay in history for long: one-time codes, card
/// numbers and secret keys. Clippy clears them after a few minutes unless
/// you pin them or add them to a collection.
enum SensitiveCopy: String, CaseIterable {
    case oneTimeCode, cardNumber, secretKey

    var title: String {
        switch self {
        case .oneTimeCode: return "One-time code"
        case .cardNumber: return "Card number"
        case .secretKey: return "Secret key"
        }
    }

    /// Apps that one-time codes usually come from; short codes copied
    /// there count too.
    static let codeSources: Set<String> = ["com.apple.MobileSMS", "com.apple.mail", "com.apple.Passwords"]

    /// What kind of sensitive copy `text` is, if any.
    static func detect(_ raw: String, sourceBundleID: String? = nil) -> SensitiveCopy? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 8_000 else { return nil }
        let minDigits = codeSources.contains(sourceBundleID ?? "") ? 4 : 6
        if isOneTimeCode(text, minDigits: minDigits) { return .oneTimeCode }
        if isCardNumber(text) { return .cardNumber }
        if isSecretKey(text) { return .secretKey }
        return nil
    }

    /// 6 to 8 digits on their own, like "482913", "482 913" or "482-913".
    /// Shorter codes (4 or 5 digits) only count from Messages and Mail, so
    /// years and short numbers copied elsewhere stay.
    static func isOneTimeCode(_ text: String, minDigits: Int = 6) -> Bool {
        guard text.count <= 10, text.range(of: #"^\d{2,4}[ -]?\d{2,4}$"#, options: .regularExpression) != nil else { return false }
        let digits = text.filter(\.isNumber).count
        return (minDigits...8).contains(digits)
    }

    /// 13 to 19 digits, spaces or dashes allowed, that pass the Luhn check
    /// every card number passes.
    static func isCardNumber(_ text: String) -> Bool {
        guard text.count <= 23, text.allSatisfy({ $0.isNumber || $0 == " " || $0 == "-" }) else { return false }
        let digits = text.compactMap(\.wholeNumberValue)
        guard (13...19).contains(digits.count) else { return false }
        var sum = 0
        for (i, d) in digits.reversed().enumerated() {
            if i % 2 == 1 {
                let x = d * 2
                sum += x > 9 ? x - 9 : x
            } else {
                sum += d
            }
        }
        return sum % 10 == 0
    }

    /// Well-known API key and token formats, private keys and JWTs.
    static func isSecretKey(_ text: String) -> Bool {
        if text.contains("-----BEGIN") && text.contains("PRIVATE KEY-----") { return true }
        guard !text.contains(where: \.isWhitespace) else { return false }
        return secretPatterns.contains { text.range(of: $0, options: .regularExpression) != nil }
    }

    private static let secretPatterns: [String] = [
        #"^sk-[A-Za-z0-9_\-]{20,}$"#,                   // OpenAI-style, Anthropic (sk-ant-…)
        #"^(sk|rk|pk)_(live|test)_[A-Za-z0-9]{16,}$"#,  // Stripe
        #"^gh[pousr]_[A-Za-z0-9]{30,}$"#,               // GitHub tokens
        #"^github_pat_[A-Za-z0-9_]{40,}$"#,
        #"^glpat-[A-Za-z0-9_\-]{20,}$"#,                // GitLab
        #"^xox[abpors]-[A-Za-z0-9\-]{10,}$"#,           // Slack
        #"^(AKIA|ASIA)[0-9A-Z]{16}$"#,                  // AWS access key ID
        #"^AIza[0-9A-Za-z_\-]{35}$"#,                   // Google API key
        #"^SG\.[A-Za-z0-9_\-]{16,}\.[A-Za-z0-9_\-]{16,}$"#, // SendGrid
        #"^eyJ[A-Za-z0-9_\-]{8,}\.eyJ[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,}$"#, // JWT
    ]
}
