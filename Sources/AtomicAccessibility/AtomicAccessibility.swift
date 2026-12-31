// Accessibility for AtomicCore, AtomicUI and their apps: on macOS it is the Accessibility framework of the system; on
// Windows, which has none, it is the part of it that they use, written here with the same names.
#if canImport(Accessibility)
@_exported import Accessibility
#endif
