import Foundation

public enum VideoMenuTitle {
    public static func title(for url: URL) -> String {
        let name = url.deletingPathExtension().lastPathComponent
        guard !name.isEmpty else {
            return url.lastPathComponent
        }

        if name.allSatisfy(\.isNumber) {
            return "Motion \(String(name.suffix(3)))"
        }

        return name
    }
}
