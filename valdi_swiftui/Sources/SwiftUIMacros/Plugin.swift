import MacroSupport

/// The macros of SwiftUI and SwiftData.
@main enum Plugin: MacroPlugin {
    static func expand(_ request: MacroRequest) throws -> String {
        switch request.name {
        case "EntryMacro": try expandEntry(request.source("declSyntax"), role: request.role, around: request.around)
        case "ModelMacro":
            request.role == "extension" ? expandModelConformance(request.source("extendedTypeSyntax"))
                : try expandModel(request.source(request.role == "memberAttribute" ? "parentDeclSyntax" : "declSyntax"), member: request.source("declSyntax"), role: request.role)
        case "PersistedPropertyMacro": try expandPersistedProperty(request.source("declSyntax"), role: request.role)
        case "QueryMacro": try expandQuery(request.source("declSyntax"), attribute: request.source("attributeSyntax"), role: request.role)
        case "ModelActorMacro": try expandModelActor(request.source("declSyntax"), role: request.role, type: request.source("extendedTypeSyntax"))
        // A preview shows in an editor only, and in the app there is nothing of it. The compiler has checked it by now.
        default: ""
        }
    }
}
