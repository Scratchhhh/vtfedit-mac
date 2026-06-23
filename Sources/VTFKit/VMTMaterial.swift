import Foundation

public struct VMTField: Sendable {
    public let key: String
    public let value: String
    public let depth: Int
}

public struct VMTMaterial: Sendable {
    public let shader: String
    public let fields: [VMTField]

    public init(text: String) throws {
        let tokens = VMTMaterial.tokenize(text)
        var index = 0

        func next() -> String? {
            guard index < tokens.count else { return nil }
            defer { index += 1 }
            return tokens[index]
        }
        func peek() -> String? {
            index < tokens.count ? tokens[index] : nil
        }

        guard let shaderName = next(), shaderName != "{", shaderName != "}" else {
            throw VTFError.decodeFailed("VMT: missing shader name")
        }
        self.shader = shaderName.trimmingCharacters(in: CharacterSet(charactersIn: "\""))

        var collected: [VMTField] = []

        func clean(_ token: String) -> String {
            token.trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        }

        func parseBlock(depth: Int) {
            while let token = peek() {
                if token == "}" { _ = next(); return }
                guard let key = next() else { return }
                if key == "{" { continue }
                if peek() == "{" {
                    _ = next()
                    collected.append(VMTField(key: clean(key), value: "{ … }", depth: depth))
                    parseBlock(depth: depth + 1)
                } else if let value = next() {
                    collected.append(VMTField(key: clean(key), value: clean(value), depth: depth))
                }
            }
        }

        if peek() == "{" {
            _ = next()
            parseBlock(depth: 0)
        }

        self.fields = collected
    }

    public func value(for key: String) -> String? {
        let wanted = key.lowercased()
        return fields.first { $0.key.lowercased() == wanted }?.value
    }

    public var baseTexture: String? {
        value(for: "$basetexture") ?? value(for: "$baseTexture2")
    }

    private static func tokenize(_ text: String) -> [String] {
        var tokens: [String] = []
        let scalars = Array(text.unicodeScalars)
        var i = 0
        let n = scalars.count

        func isSpace(_ c: UnicodeScalar) -> Bool {
            c == " " || c == "\t" || c == "\n" || c == "\r"
        }

        while i < n {
            let c = scalars[i]
            if isSpace(c) { i += 1; continue }
            if c == "/" && i + 1 < n && scalars[i + 1] == "/" {
                while i < n && scalars[i] != "\n" { i += 1 }
                continue
            }
            if c == "{" { tokens.append("{"); i += 1; continue }
            if c == "}" { tokens.append("}"); i += 1; continue }
            if c == "\"" {
                i += 1
                var s = String.UnicodeScalarView()
                while i < n && scalars[i] != "\"" { s.append(scalars[i]); i += 1 }
                i += 1
                tokens.append(String(s))
                continue
            }
            var s = String.UnicodeScalarView()
            while i < n {
                let d = scalars[i]
                if isSpace(d) || d == "{" || d == "}" || d == "\"" { break }
                s.append(d)
                i += 1
            }
            tokens.append(String(s))
        }
        return tokens
    }
}
