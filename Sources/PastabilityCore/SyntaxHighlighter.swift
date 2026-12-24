import Foundation

public enum SyntaxTokenKind: Sendable, Equatable {
    case plain
    case keyword
    case string
    case comment
    case number
    case typeName
}

public struct SyntaxToken: Sendable, Equatable {
    public let text: String
    public let kind: SyntaxTokenKind

    public init(_ text: String, kind: SyntaxTokenKind) {
        self.text = text
        self.kind = kind
    }
}

public enum SyntaxHighlighter {
    private static let keywords: Set<String> = [
        "func", "let", "var", "struct", "class", "enum", "actor", "protocol", "extension",
        "import", "return", "if", "else", "guard", "switch", "case", "default", "for", "in",
        "while", "async", "await", "throws", "throw", "try", "catch", "public", "private",
        "internal", "static", "final", "nonisolated", "def", "from", "as", "with", "yield",
        "lambda", "const", "function", "export", "interface", "type", "new", "true", "false",
        "nil", "null", "None", "SELECT", "FROM", "WHERE", "JOIN", "ORDER", "GROUP", "BY",
        "INSERT", "INTO", "UPDATE", "DELETE", "CREATE", "TABLE", "fn", "mut", "pub", "impl"
    ]

    public static func tokenize(_ source: String) -> [SyntaxToken] {
        var tokens: [SyntaxToken] = []
        let chars = Array(source)
        let n = chars.count
        var i = 0

        func flushPlain(_ start: Int, _ end: Int) {
            if end > start {
                tokens.append(SyntaxToken(String(chars[start..<end]), kind: .plain))
            }
        }

        var plainStart = 0
        while i < n {
            let c = chars[i]

            // Line comments // or #
            if (c == "/" && i + 1 < n && chars[i + 1] == "/") || (c == "#" && (i == 0 || chars[i - 1] == "\n" || chars[i - 1] == " ")) {
                flushPlain(plainStart, i)
                let start = i
                while i < n && chars[i] != "\n" { i += 1 }
                tokens.append(SyntaxToken(String(chars[start..<i]), kind: .comment))
                plainStart = i
                continue
            }

            // Quoted strings
            if c == "\"" || c == "'" {
                flushPlain(plainStart, i)
                let quote = c
                let start = i
                i += 1
                while i < n {
                    if chars[i] == "\\" && i + 1 < n {
                        i += 2
                        continue
                    }
                    if chars[i] == quote {
                        i += 1
                        break
                    }
                    if chars[i] == "\n" { break }
                    i += 1
                }
                tokens.append(SyntaxToken(String(chars[start..<i]), kind: .string))
                plainStart = i
                continue
            }

            // Numbers
            if c.isNumber && (i == 0 || (!chars[i - 1].isLetter && chars[i - 1] != "_")) {
                flushPlain(plainStart, i)
                let start = i
                while i < n && (chars[i].isNumber || chars[i] == "." || chars[i] == "_" || chars[i] == "x" || chars[i].isHexDigit) {
                    i += 1
                }
                tokens.append(SyntaxToken(String(chars[start..<i]), kind: .number))
                plainStart = i
                continue
            }

            // Identifiers / Keywords / Types
            if c.isLetter || c == "_" || c == "@" {
                flushPlain(plainStart, i)
                let start = i
                i += 1
                while i < n && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_") {
                    i += 1
                }
                let word = String(chars[start..<i])
                if word.hasPrefix("@") || keywords.contains(word) || keywords.contains(word.uppercased()) {
                    tokens.append(SyntaxToken(word, kind: .keyword))
                } else if let first = word.first, first.isUppercase, word.count > 1 {
                    tokens.append(SyntaxToken(word, kind: .typeName))
                } else {
                    tokens.append(SyntaxToken(word, kind: .plain))
                }
                plainStart = i
                continue
            }

            i += 1
        }
        flushPlain(plainStart, n)
        return tokens
    }
}
