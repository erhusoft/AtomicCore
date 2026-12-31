// Symbols for AtomicUI and its apps: on macOS it is the Symbols framework of the system; on Windows, which has none, it
// is ours, with the same names. Another system can bring its own the same way, behind its own condition.
#if canImport(Symbols)
@_exported import Symbols
#endif
