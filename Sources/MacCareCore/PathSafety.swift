import Foundation

enum PathSafety {
    static func resolvedPath(_ path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
    }

    static func resolvedPath(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    static func isEqualOrInside(_ path: String, root: String) -> Bool {
        let resolved = resolvedPath(path)
        let resolvedRoot = resolvedPath(root)
        return resolved == resolvedRoot || resolved.hasPrefix(resolvedRoot + "/")
    }

    static func containsForbiddenScriptCharacters(_ value: String) -> Bool {
        value.unicodeScalars.contains { scalar in
            CharacterSet.newlines.contains(scalar) || scalar == "\0"
        }
    }

    static func appleScriptEscaped(_ value: String) throws -> String {
        guard !containsForbiddenScriptCharacters(value) else {
            throw TrashError.protectedPath(value)
        }
        return value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
