import Foundation

/// A program that the compiler asks in JSON for the source text a macro stands for, each message behind its length in eight bytes. It works on
/// that text itself, so that the package does not have every app compile a whole parser of Swift for a few small macros.
public protocol MacroPlugin {
    /// Fails for what cannot stand in such a macro.
    static func expand(_ request: MacroRequest) throws -> String
}
/// What the compiler wants to have expanded.
public struct MacroRequest {
    fileprivate let said: [String: Any]
    /// The type that stands for the macro in its declaration.
    public var name: String { (said["macro"] as? [String: Any])?["typeName"] as? String ?? "" }
    public var role: String { said["macroRole"] as? String ?? "" }
    /// The source text of a part: `declSyntax`, `attributeSyntax`, `syntax` and the like.
    public func source(_ key: String) -> String { (said[key] as? [String: Any])?["source"] as? String ?? "" }
    /// That of what is right around it.
    public var around: String { (said["lexicalContext"] as? [[String: Any]] ?? []).first?["source"] as? String ?? "" }
}
public struct MacroError: Error, CustomStringConvertible {
    public let description: String
    public init(description: String) { self.description = description }
}

extension MacroPlugin {
    public static func main() throws {
        while let head = read(8) {
            let size = head.reversed().reduce(0) { $0 << 8 | UInt64($1) }
            // The compiler says with an empty message that it wants no more.
            guard size > 0, let body = read(Int(size)), let message = try JSONSerialization.jsonObject(with: Data(body)) as? [String: Any] else { return }
            let answer = try JSONSerialization.data(withJSONObject: answer(message))
            var length = UInt64(answer.count).littleEndian
            FileHandle.standardOutput.write(Data(bytes: &length, count: 8) + answer)
        }
    }

    private static func read(_ count: Int) -> [UInt8]? {
        var bytes: [UInt8] = []
        while bytes.count < count {
            let more = FileHandle.standardInput.readData(ofLength: count - bytes.count)
            if more.isEmpty { return nil }
            bytes += more
        }
        return bytes
    }

    private static func answer(_ message: [String: Any]) -> [String: Any] {
        if message["getCapability"] != nil { return ["getCapabilityResult": ["capability": ["protocolVersion": 7, "features": [String]()] as [String: Any]]] }
        guard let request = (message["expandAttachedMacro"] ?? message["expandFreestandingMacro"]) as? [String: Any] else { return ["expandMacroResult": ["diagnostics": []]] }
        do {
            return ["expandMacroResult": ["expandedSource": try expand(MacroRequest(said: request)), "diagnostics": [Any]()] as [String: Any]]
        } catch {
            let place = ((request["attributeSyntax"] ?? request["syntax"]) as? [String: Any])?["location"] as? [String: Any]
            return ["expandMacroResult": ["diagnostics": [[
                "message": "\(error)", "severity": "error", "position": ["fileName": place?["fileName"] ?? "", "offset": place?["offset"] ?? 0],
                "highlights": [Any](), "notes": [Any](), "fixIts": [Any](),
            ] as [String: Any]]] as [String: Any]]
        }
    }
}
