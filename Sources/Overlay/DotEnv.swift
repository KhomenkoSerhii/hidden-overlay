import Foundation

/// Minimal .env loader. Reads KEY=VALUE lines and injects them into the
/// process environment so ProcessInfo.environment can see them.
enum DotEnv {
    static func load() {
        // Look for .env next to the current working directory (where `swift run` starts).
        let path = FileManager.default.currentDirectoryPath + "/.env"
        guard let contents = try? String(contentsOfFile: path, encoding: .utf8) else { return }

        for rawLine in contents.split(separator: "\n", omittingEmptySubsequences: true) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard let eq = line.firstIndex(of: "=") else { continue }

            let key = String(line[..<eq]).trimmingCharacters(in: .whitespaces)
            var value = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            // Strip optional surrounding quotes.
            if value.count >= 2, (value.hasPrefix("\"") && value.hasSuffix("\"")) || (value.hasPrefix("'") && value.hasSuffix("'")) {
                value = String(value.dropFirst().dropLast())
            }
            if key.isEmpty { continue }
            setenv(key, value, 1)
        }
    }
}
