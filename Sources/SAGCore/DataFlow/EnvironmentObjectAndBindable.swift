import Foundation

/// A property wrapper that reads an observable object supplied by a parent or ancestor view (`SwiftUI.EnvironmentObject`).
@propertyWrapper
public struct EnvironmentObject<ObjectType: AnyObject>: DynamicProperty {
    public init() {}

    public var wrappedValue: ObjectType {
        let env = EnvironmentValues()
        guard let object = env.environmentObject(for: ObjectType.self) else {
            fatalError("No ObservableObject of type \(ObjectType.self) found in environment. A View.environmentObject(_:) modifier is missing on an ancestor.")
        }
        return object
    }

    public var projectedValue: Binding<ObjectType> {
        Binding(
            get: { self.wrappedValue },
            set: { _ in }
        )
    }
}

/// A property wrapper that supports creating bindings to mutable properties of an observable object (`SwiftUI.Bindable`).
@dynamicMemberLookup
@propertyWrapper
public struct Bindable<Value: AnyObject>: @unchecked Sendable {
    public var wrappedValue: Value

    public init(wrappedValue: Value) {
        self.wrappedValue = wrappedValue
    }

    public init(_ wrappedValue: Value) {
        self.wrappedValue = wrappedValue
    }

    public var projectedValue: Bindable<Value> {
        self
    }

    public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<Value, Subject>) -> Binding<Subject> {
        Binding(
            get: { self.wrappedValue[keyPath: keyPath] },
            set: { self.wrappedValue[keyPath: keyPath] = $0 }
        )
    }
}

/// A container for values passed from child views to custom containers (`SwiftUI.ContainerValues`).
public struct ContainerValues: Sendable {
    private var values: [ObjectIdentifier: any Sendable] = [:]

    public init() {}

    public subscript<K: ContainerValueKey>(key: K.Type) -> K.Value {
        get {
            if let value = values[ObjectIdentifier(key)] as? K.Value {
                return value
            }
            return K.defaultValue
        }
        set {
            values[ObjectIdentifier(key)] = newValue
        }
    }
}

/// A key for custom container values.
public protocol ContainerValueKey: Sendable {
    associatedtype Value: Sendable
    static var defaultValue: Value { get }
}

private struct EnvironmentObjectBox: @unchecked Sendable {
    var objects: [ObjectIdentifier: AnyObject] = [:]
}

private struct EnvironmentObjectsContainerKey: EnvironmentKey {
    static let defaultValue = EnvironmentObjectBox()
}

extension EnvironmentValues {
    private var box: EnvironmentObjectBox {
        get { self[EnvironmentObjectsContainerKey.self] }
        set { self[EnvironmentObjectsContainerKey.self] = newValue }
    }

    func environmentObject<T: AnyObject>(for type: T.Type) -> T? {
        box.objects[ObjectIdentifier(type)] as? T
    }

    mutating func setEnvironmentObject<T: AnyObject>(_ object: T) {
        box.objects[ObjectIdentifier(T.self)] = object
    }
}

extension View {
    /// Supplies an observable object to this view and its descendants.
    public func environmentObject<T: AnyObject>(_ object: T) -> some View {
        modifier(_EnvironmentObjectModifier(object: object))
    }
}

private struct _EnvironmentObjectModifier<T: AnyObject>: ViewModifier {
    let object: T

    func body(content: Content) -> some View {
        content
    }
}
