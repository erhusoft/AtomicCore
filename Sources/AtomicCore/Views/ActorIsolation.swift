/// Calls a function of the main actor where the compiler does not see it. The host draws there; a body only builds a value.
@_spi(Host) @inlinable @inline(__always)
public func onMain<Input, Output>(_ body: @MainActor (Input) -> Output, _ input: Input) -> Output {
    withoutActuallyEscaping(body) { unsafeBitCast($0, to: ((Input) -> Output).self)(input) }
}
