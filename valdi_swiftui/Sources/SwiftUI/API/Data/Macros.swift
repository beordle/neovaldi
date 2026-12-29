/// Makes a property of `EnvironmentValues`, `FocusedValues` and the like of a declaration with a default value.
@attached(accessor) @attached(peer, names: prefixed(__Key_))
public macro Entry() = #externalMacro(module: "SwiftUIMacros", type: "EntryMacro")
