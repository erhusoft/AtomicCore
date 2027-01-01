import Foundation
import AtomicGraph

/// A type that can read and update dynamic graph-backed properties.
public protocol DynamicProperty {
    /// Updates the property's stored values before its body is evaluated.
    mutating func update()
}

extension DynamicProperty {
    /// Default implementation that performs no work.
    public mutating func update() {}
}

/// Internal protocol used to connect `DynamicProperty` fields to a `GraphHost` and `Subgraph`.
protocol _DynamicPropertyBox {
    /// Gives this copy of the property storage of its own. A view value may be put in the hierarchy again, after the
    /// attributes of the place it was in are gone; what a place creates is its own and `_updateProperty` hands it to
    /// the value before each body.
    mutating func _detachStorage()
    mutating func _makeProperty(in subgraph: Subgraph, host: GraphHost)
    /// Takes what the copy the place keeps has.
    mutating func _updateProperty(from kept: Self)
    /// What the property keeps that a row of a lazy stack must not lose.
    var _remembered: (any Remembering)? { get }
    /// Something that is another when what the property gives changes, or `nil` when it is not known.
    var _mark: Any? { get }
    /// Connects the property as `_makeProperty` does, with what one in its place had. Returns whether it can be.
    mutating func _reconnect(_ remembered: any Remembering, in subgraph: Subgraph, host: GraphHost) -> Bool
}

extension _DynamicPropertyBox {
    /// Takes what `kept` has, when it is a property of this type.
    mutating func _updateProperty(fromKept kept: KeptProperty) {
        if let kept = kept as? KeptPropertyOf<Self> { _updateProperty(from: kept.value) }
    }

    fileprivate func kept() -> KeptProperty { KeptPropertyOf(self) }

    var _remembered: (any Remembering)? { nil }
    var _mark: Any? { nil }
    mutating func _reconnect(_ remembered: any Remembering, in subgraph: Subgraph, host: GraphHost) -> Bool { false }
}

/// A property that a place keeps, with its type: handing it to the view before each body asks only which class it is,
/// where a value in an `Any` is looked into as a whole.
class KeptProperty {
    var property: any _DynamicPropertyBox { fatalError("KeptProperty is abstract") }
}

final class KeptPropertyOf<P: _DynamicPropertyBox>: KeptProperty {
    let value: P
    init(_ value: P) { self.value = value }
    override var property: any _DynamicPropertyBox { value }
}

/// Internal protocol for `DynamicProperty` boxes that also bind an environment attribute.
protocol _EnvironmentPropertyBox: _DynamicPropertyBox {
    mutating func _makeEnvironmentProperty(environment: Attribute<EnvironmentValues>?)
}

private protocol _OptionalDynamicProperty {
    static var _wrappedType: Any.Type { get }
    mutating func _updateWrapped(_ body: (UnsafeMutableRawPointer) -> Void)
}

extension Optional: _OptionalDynamicProperty {
    fileprivate static var _wrappedType: Any.Type { Wrapped.self }
    fileprivate mutating func _updateWrapped(_ body: (UnsafeMutableRawPointer) -> Void) {
        guard var wrapped = self else { return }
        withUnsafeMutablePointer(to: &wrapped) { body(UnsafeMutableRawPointer($0)) }
        self = wrapped
    }
}

/// Metadata for a discovered `DynamicProperty` field on a type.
package struct PropertyField {
    package let label: String?
    package let offsetPath: [Int]
}

/// Discovers and caches `DynamicProperty` fields once per type using iterative `Mirror` traversal.
package enum DynamicPropertyCache {
    private static let lock = NSLock()
    private nonisolated(unsafe) static var cache: [ObjectIdentifier: [PropertyField]] = [:]
    private nonisolated(unsafe) static var discoveryCount: Int = 0
    private nonisolated(unsafe) static var discoveryCountsByType: [ObjectIdentifier: Int] = [:]

    package struct Instance {
        private let hasFields: Bool
        private let cachedBoxes: [KeptProperty]
        private let places: [PropertyPlace]
        /// Whether the value is a `DynamicProperty` of its own, whose `update()` is called: known once, as asking at
        /// each body copies the whole view into an existential.
        private let isDynamicProperty: Bool

        fileprivate init(hasFields: Bool, cachedBoxes: [KeptProperty], places: [PropertyPlace], isDynamicProperty: Bool) {
            self.hasFields = hasFields
            self.cachedBoxes = cachedBoxes
            self.places = places
            self.isDynamicProperty = isDynamicProperty
        }

        var isEmpty: Bool { cachedBoxes.isEmpty }

        /// Each property of `value` that has dynamic ones inside, with their marks.
        func marks(of value: Any) -> [(name: String, marks: [Any?])] {
            var boxes = cachedBoxes[...]
            return Mirror(reflecting: value).children.compactMap { child in
                var marks: [Any?] = []
                DynamicPropertyCache.forEachBox(in: child.value, isRoot: false) { _ in
                    if let box = boxes.popFirst() { marks.append(box.property._mark) }
                }
                return marks.isEmpty ? nil : (child.label ?? "", marks)
            }
        }

        package func update<Value>(_ value: inout Value) {
            guard hasFields else { return }
            if !cachedBoxes.isEmpty {
                var boxes = cachedBoxes[...]
                withUnsafeMutablePointer(to: &value) { value in
                    Self.apply(places, at: UnsafeMutableRawPointer(value), boxes: &boxes)
                }
            }
            if isDynamicProperty, var prop = value as? DynamicProperty {
                prop.update()
                if let updated = prop as? Value {
                    value = updated
                }
            }
        }

        private static func apply(
            _ places: [PropertyPlace], at base: UnsafeMutableRawPointer, boxes: inout ArraySlice<KeptProperty>
        ) {
            for place in places {
                let address = base + place.offset
                switch place.content {
                case .property(let update):
                    if let cached = boxes.popFirst() { update(address, cached) }
                case .optional(let update):
                    update(address) { innerBase, innerPlaces in
                        apply(innerPlaces, at: innerBase, boxes: &boxes)
                    }
                case .unknown(let read):
                    DynamicPropertyCache.forEachBox(in: read(UnsafeRawPointer(address)), isRoot: place.isRoot) { box in
                        var box = box
                        if let cached = boxes.popFirst() { box._updateProperty(fromKept: cached) }
                    }
                }
            }
        }
    }

    package static var discoveryCountForTesting: Int {
        lock.lock()
        defer { lock.unlock() }
        return discoveryCount
    }

    package static func discoveryCountForTesting<Value>(of _: Value.Type) -> Int {
        lock.lock()
        defer { lock.unlock() }
        return discoveryCountsByType[ObjectIdentifier(Value.self), default: 0]
    }

    package static func resetForTesting() {
        lock.lock()
        defer { lock.unlock() }
        cache.removeAll()
        discoveryCount = 0
        discoveryCountsByType.removeAll()
    }

    /// Returns cached `DynamicProperty` fields for `Value`, discovering them once via iterative `Mirror`.
    package static func fields<Value>(for value: Value) -> [PropertyField] {
        let key = ObjectIdentifier(Value.self)
        lock.lock()
        if let cached = cache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let discovered = discoverFields(in: value)

        lock.lock()
        defer { lock.unlock() }
        if let existing = cache[key] {
            return existing
        }
        cache[key] = discovered
        discoveryCount += 1
        discoveryCountsByType[key, default: 0] += 1
        return discovered
    }

    /// Discovers `DynamicProperty` fields iteratively and initializes any `_DynamicPropertyBox` instances.
    @_spi(Host) public static func make<Value>(
        for value: Value,
        subgraph: Subgraph,
        host: GraphHost,
        environment: Attribute<EnvironmentValues>? = nil
    ) -> Instance {
        make(for: value, subgraph: subgraph, host: host, environment: environment, place: nil, memory: nil)
    }

    /// - Parameters:
    ///   - place: Where the value is in a row of a lazy stack, when it is always there.
    ///   - memory: That of the row.
    static func make<Value>(
        for value: Value,
        subgraph: Subgraph,
        host: GraphHost,
        environment: Attribute<EnvironmentValues>?,
        place: RowPlace?,
        memory: RowMemory?
    ) -> Instance {
        let discovered = fields(for: value)
        var boxes: [KeptProperty] = []
        var order = 0
        forEachBox(in: value, isRoot: true) { found in
            if var envBox = found as? any _EnvironmentPropertyBox {
                envBox._detachStorage()
                envBox._makeEnvironmentProperty(environment: environment ?? host.data.environment)
                envBox._makeProperty(in: subgraph, host: host)
                boxes.append(envBox.kept())
            } else {
                var box = found
                box._detachStorage()
                if let before = place?.before(order), box._reconnect(before, in: subgraph, host: host) {} else {
                    box._makeProperty(in: subgraph, host: host)
                }
                if let remembered = box._remembered {
                    if let place { place.add(remembered, order: order) } else { memory?.add(remembered) }
                }
                order += 1
                boxes.append(box.kept())
            }
        }
        return Instance(hasFields: !discovered.isEmpty, cachedBoxes: boxes, places: boxes.isEmpty ? [] : places(in: Value.self),
                        isDynamicProperty: value is DynamicProperty)
    }

    /// Calls `body` with the dynamic properties of `root`, in the order they are stored.
    fileprivate static func forEachBox(in root: Any, isRoot: Bool, _ body: (any _DynamicPropertyBox) -> Void) {
        var stack: [Any] = [root]
        var isRoot = isRoot
        while let current = stack.popLast() {
            if let box = current as? any _DynamicPropertyBox {
                body(box)
                continue
            }
            for child in stored(in: current, isRoot: isRoot).reversed() {
                stack.append(child.value)
            }
            isRoot = false
        }
    }

    /// Where the values of a type have a dynamic property, or something that may hold some.
    fileprivate struct PropertyPlace {
        enum Content {
            case property((UnsafeMutableRawPointer, KeptProperty) -> Void)
            case optional((UnsafeMutableRawPointer, (UnsafeMutableRawPointer, [PropertyPlace]) -> Void) -> Void)
            /// What it holds depends on the value, as with an enum: it is looked into each time.
            case unknown((UnsafeRawPointer) -> Any)
        }

        let offset: Int
        let isRoot: Bool
        let content: Content
    }

    private nonisolated(unsafe) static var knownPlaces: [ObjectIdentifier: [PropertyPlace]] = [:]

    /// The places where `forEachBox` finds the properties of a value of `type`, without going through the value.
    private static func places(in type: Any.Type) -> [PropertyPlace] {
        lock.lock()
        defer { lock.unlock() }
        return lockedPlaces(in: type)
    }

    private static func lockedPlaces(in type: Any.Type) -> [PropertyPlace] {
        if let known = knownPlaces[ObjectIdentifier(type)] { return known }
        var places: [PropertyPlace] = []
        var stack: [(type: Any.Type, offset: Int, isRoot: Bool)] = [(type, 0, true)]
        while let (type, offset, isRoot) = stack.popLast() {
            if let property = type as? any _DynamicPropertyBox.Type {
                places.append(PropertyPlace(offset: offset, isRoot: isRoot, content: .property(updater(of: property))))
                continue
            }
            // A property keeps an object of its own, so that a plain value has none.
            guard isRoot || !(type is any View.Type || type is any ViewModifier.Type), !isPlain(type) else { continue }
            if type is any Collection.Type || type is AnyClass { continue }
            if let optional = type as? any _OptionalDynamicProperty.Type {
                let wrapped = optional._wrappedType
                guard !(wrapped is any View.Type || wrapped is any ViewModifier.Type), !isPlain(wrapped) else { continue }
                let inner = lockedPlaces(in: wrapped)
                if !inner.isEmpty {
                    places.append(PropertyPlace(offset: offset, isRoot: isRoot, content: .optional(optionalUpdater(of: optional, inner: inner))))
                }
                continue
            }
            if !(type is any CustomReflectable.Type), let fields = storedFields(of: type) {
                for field in fields.reversed() where field.isStrong {
                    stack.append((field.type, offset + field.offset, false))
                }
            } else {
                places.append(PropertyPlace(offset: offset, isRoot: isRoot, content: .unknown(reader(of: type))))
            }
        }
        knownPlaces[ObjectIdentifier(type)] = places
        return places
    }

    private static func optionalUpdater<O: _OptionalDynamicProperty>(
        of _: O.Type, inner: [PropertyPlace]
    ) -> (UnsafeMutableRawPointer, (UnsafeMutableRawPointer, [PropertyPlace]) -> Void) -> Void {
        { address, apply in
            address.assumingMemoryBound(to: O.self).pointee._updateWrapped { innerBase in
                apply(innerBase, inner)
            }
        }
    }

    private static func updater<P: _DynamicPropertyBox>(of _: P.Type) -> (UnsafeMutableRawPointer, KeptProperty) -> Void {
        { address, kept in
            address.assumingMemoryBound(to: P.self).pointee._updateProperty(fromKept: kept)
        }
    }

    private static func reader(of type: Any.Type) -> (UnsafeRawPointer) -> Any {
        func open<T>(_: T.Type) -> (UnsafeRawPointer) -> Any { { $0.assumingMemoryBound(to: T.self).pointee } }
        return _openExistential(type, do: open)
    }

    private static func isPlain(_ type: Any.Type) -> Bool {
        func open<T>(_: T.Type) -> Bool { _isPOD(T.self) }
        return _openExistential(type, do: open)
    }

    /// The stored properties of `value` that may hold its dynamic properties. A view or modifier kept by the one
    /// being installed is not looked into: its properties belong to the place where it is put, which may have another
    /// environment.
    ///
    /// Objects are not looked into either: a dynamic property is a stored value, never part of an object, and objects
    /// may point at each other, so walking into them could go on for ever.
    fileprivate static func stored(in value: Any, isRoot: Bool) -> [Mirror.Child] {
        guard isRoot || !(value is any View || value is any ViewModifier) else { return [] }
        let mirror = Mirror(reflecting: value)
        if !isRoot {
            switch mirror.displayStyle {
            case .class, .collection, .dictionary, .set:
                return []
            default:
                break
            }
        }
        return Array(mirror.children)
    }

    private static func discoverFields(in root: Any) -> [PropertyField] {
        var fields: [PropertyField] = []
        var stack: [(label: String?, value: Any, path: [Int])] = [(nil, root, [])]

        while let current = stack.popLast() {
            if current.value is any _DynamicPropertyBox {
                fields.append(PropertyField(label: current.label, offsetPath: current.path))
                continue
            }
            let children = stored(in: current.value, isRoot: current.path.isEmpty)
            for index in stride(from: children.count - 1, through: 0, by: -1) {
                let child = children[index]
                stack.append((child.label, child.value, current.path + [index]))
            }
        }

        return fields
    }
}
