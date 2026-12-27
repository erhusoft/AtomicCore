import AtomicGraph
#if canImport(Observation)
import Observation
#endif

/// Where a binding reads and writes. Two bindings to the same place are the same, though each was made on its own.
class BindingLocation<Value>: ComparedByContent {
    func get() -> Value { fatalError("BindingLocation.get must be overridden") }
    func set(_ value: Value) { fatalError("BindingLocation.set must be overridden") }
    var comparedContent: Any? { fatalError("BindingLocation.comparedContent must be overridden") }
}

private final class ClosureLocation<Value>: BindingLocation<Value> {
    private let getter: () -> Value
    private let setter: (Value) -> Void

    init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {
        getter = get
        setter = set
    }

    override func get() -> Value { getter() }
    override func set(_ value: Value) { setter(value) }
    override var comparedContent: Any? { (getter, setter) }
}

/// A part of what another binding refers to.
private final class PartLocation<Whole, Value>: BindingLocation<Value> {
    private let whole: Binding<Whole>
    private let keyPath: WritableKeyPath<Whole, Value>

    init(_ whole: Binding<Whole>, _ keyPath: WritableKeyPath<Whole, Value>) {
        self.whole = whole
        self.keyPath = keyPath
    }

    override func get() -> Value { whole.wrappedValue[keyPath: keyPath] }
    override func set(_ value: Value) { whole.wrappedValue[keyPath: keyPath] = value }
    override var comparedContent: Any? { (whole, keyPath) }
}

/// A property of an object.
final class ObjectLocation<Object: AnyObject, Value>: BindingLocation<Value> {
    private let object: Object
    private let keyPath: ReferenceWritableKeyPath<Object, Value>
    /// What it was when the binding was made: a view that gets the binding is another one when the value changes.
    private let given: Value

    init(_ object: Object, _ keyPath: ReferenceWritableKeyPath<Object, Value>) {
        self.object = object
        self.keyPath = keyPath
        given = object[keyPath: keyPath]
    }

    override func get() -> Value { object[keyPath: keyPath] }
    override func set(_ value: Value) { object[keyPath: keyPath] = value }
    override var comparedContent: Any? { (object, keyPath, given) }
}

/// A property of an `@Observable` object: does not read the property when the binding is created, so a parent that only
/// hands down `$model.value` is not invalidated when `value` changes. Views that read `wrappedValue` subscribe via
/// `Observation` tracking directly.
final class ObservableLocation<Object: AnyObject, Value>: BindingLocation<Value> {
    private let object: Object
    private let keyPath: ReferenceWritableKeyPath<Object, Value>

    init(_ object: Object, _ keyPath: ReferenceWritableKeyPath<Object, Value>) {
        self.object = object
        self.keyPath = keyPath
    }

    override func get() -> Value { object[keyPath: keyPath] }
    override func set(_ value: Value) { object[keyPath: keyPath] = value }
    override var comparedContent: Any? { (object, keyPath) }
}

/// Creates the right location for a property of `object`: avoids eager reads on `@Observable` models.
func makeObjectBindingLocation<Object: AnyObject, Value>(
    _ object: Object,
    _ keyPath: ReferenceWritableKeyPath<Object, Value>
) -> BindingLocation<Value> {
    #if canImport(Observation)
    if #available(macOS 14, *), object is any Observable {
        return ObservableLocation(object, keyPath)
    }
    #endif
    return ObjectLocation(object, keyPath)
}

/// A property wrapper type that can read and write a value owned by a source of truth.
@propertyWrapper
@dynamicMemberLookup
public struct Binding<Value> {
    private let location: BindingLocation<Value>

    init(_ location: BindingLocation<Value>) {
        self.location = location
    }

    /// Creates a binding with closures that read and write the underlying value.
    public init(get: @escaping () -> Value, set: @escaping (Value) -> Void) {
        location = ClosureLocation(get: get, set: set)
    }

    /// The same binding (`SwiftUI.Binding.init(projectedValue:)`). It has to be here, and not in an extension, for the
    /// closures that take `$value` to find it.
    public init(projectedValue: Binding<Value>) { self = projectedValue }

    /// The underlying value referenced by the binding variable.
    public var wrappedValue: Value {
        get { location.get() }
        nonmutating set { location.set(newValue) }
    }

    /// A projection of the binding value that returns a binding.
    public var projectedValue: Binding<Value> {
        self
    }

    /// Returns a binding to the resulting value of a given key path (`SwiftUI.Binding.subscript(dynamicMember:)`).
    public subscript<Subject>(dynamicMember keyPath: WritableKeyPath<Value, Subject>) -> Binding<Subject> {
        Binding<Subject>(PartLocation(self, keyPath))
    }
}

extension Binding {
    /// Creates a binding with an immutable value.
    public static func constant(_ value: Value) -> Binding<Value> {
        Binding(get: { value }, set: { _ in })
    }
}

extension Binding where Value: MutableCollection {
    /// Accesses the element at the specified position as a binding.
    public subscript(position: Value.Index) -> Binding<Value.Element> {
        Binding<Value.Element>(
            get: { wrappedValue[position] },
            set: { wrappedValue[position] = $0 }
        )
    }
}
