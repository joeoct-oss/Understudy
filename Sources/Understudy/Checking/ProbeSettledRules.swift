enum ProbeSettledRules {
    enum NameError: Error {
        case emptyName
    }

    static let probeName = "probe"

    static func fixedName() -> String {
        // checkedName(_:) throws only for an empty name, and probeName is never empty.
        // swiftlint:disable:next force_try
        try! checkedName(probeName)
    }

    private static func checkedName(_ candidate: String) throws -> String {
        guard !candidate.isEmpty else {
            throw NameError.emptyName
        }
        return candidate
    }
}
