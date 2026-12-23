/// Makes a value of the environment, a transaction, a container or the focus out of a property, with its key
/// (`SwiftUI.Entry()`).
///
///     extension EnvironmentValues {
///         @Entry var accent: Color = .blue
///     }
@attached(accessor) @attached(peer, names: prefixed(__Key_))
public macro Entry() = #externalMacro(module: "AtomicMacros", type: "EntryMacro")

/// Makes the default value of a key again each time it is read, as `Entry()` writes it.
@attached(accessor)
public macro __EntryDefaultValue() = #externalMacro(module: "AtomicMacros", type: "EntryDefaultValueMacro")
