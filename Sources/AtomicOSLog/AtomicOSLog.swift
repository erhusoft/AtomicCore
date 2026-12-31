// The log for AtomicCore, AtomicUI and their apps: on macOS it is the OSLog of the system; on Windows, which has no
// unified log, it is the part of it that they use, written here with the same names.
#if canImport(OSLog)
@_exported import OSLog
#endif
