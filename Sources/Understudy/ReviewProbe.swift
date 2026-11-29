import Foundation

public struct ReviewProbe {
    public var v: Int

    public init(v: Int) {
        self.v = v
    }

    public func load(path: String) -> String {
        do {
            return try String(contentsOfFile: path, encoding: .utf8)
        } catch {}
        return ""
    }

    public func reset() {}
}
