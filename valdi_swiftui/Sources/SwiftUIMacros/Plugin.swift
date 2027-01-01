import Foundation

/// The macros of SwiftUI and SwiftData, as the compiler runs them: a program that is asked in JSON for the source text a macro
/// stands for, each message behind its length in eight bytes. It works on that text itself, so that the package
/// does not have every app compile a whole parser of Swift for a few small macros.
@main enum Plugin {
    static func main() throws {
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
        guard let request = (message["expandAttachedMacro"] ?? message["expandFreestandingMacro"]) as? [String: Any],
              let name = (request["macro"] as? [String: Any])?["typeName"] as? String else { return ["expandMacroResult": ["diagnostics": []]] }
        func source(_ key: String) -> String { (request[key] as? [String: Any])?["source"] as? String ?? "" }
        do {
            let text = switch name {
            case "EntryMacro":
                try expandEntry(source("declSyntax"), role: request["macroRole"] as? String ?? "", around: (request["lexicalContext"] as? [[String: Any]] ?? []).first?["source"] as? String ?? "")
            case "ModelMacro":
                request["macroRole"] as? String == "extension" ? expandModelConformance(source("extendedTypeSyntax"))
                    : try expandModel(source(request["macroRole"] as? String == "memberAttribute" ? "parentDeclSyntax" : "declSyntax"), member: source("declSyntax"), role: request["macroRole"] as? String ?? "")
            case "PersistedPropertyMacro": try expandPersistedProperty(source("declSyntax"), role: request["macroRole"] as? String ?? "")
            case "QueryMacro": try expandQuery(source("declSyntax"), attribute: source("attributeSyntax"), role: request["macroRole"] as? String ?? "")
            case "ModelActorMacro": try expandModelActor(source("declSyntax"), role: request["macroRole"] as? String ?? "", type: source("extendedTypeSyntax"))
            // A preview shows in an editor only, and in the app there is nothing of it. The compiler has checked it by now.
            default: ""
            }
            return ["expandMacroResult": ["expandedSource": text, "diagnostics": [Any]()] as [String: Any]]
        } catch {
            let place = (request["attributeSyntax"] as? [String: Any])?["location"] as? [String: Any]
            return ["expandMacroResult": ["diagnostics": [[
                "message": "\(error)", "severity": "error", "position": ["fileName": place?["fileName"] ?? "", "offset": place?["offset"] ?? 0],
                "highlights": [Any](), "notes": [Any](), "fixIts": [Any](),
            ] as [String: Any]]] as [String: Any]]
        }
    }
}

struct MacroError: Error, CustomStringConvertible { let description: String }
