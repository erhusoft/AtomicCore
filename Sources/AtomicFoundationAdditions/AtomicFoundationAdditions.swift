// What the Foundation of Windows lacks of the Foundation of the Mac, with Apple's names: on macOS this module has
// nothing, since the system's Foundation has it all.
#if canImport(FoundationNetworking)
// On Windows `URLSession` and its kin are in a module of their own; on the Mac they are in Foundation.
@_exported import FoundationNetworking
#endif
