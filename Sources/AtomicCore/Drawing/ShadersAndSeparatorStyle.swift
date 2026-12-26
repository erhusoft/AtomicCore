import AtomicGraph
import AtomicRender
import Foundation
import struct AtomicGraphics.CGPoint
import struct AtomicGraphics.CGSize
import struct AtomicGraphics.CGVector

/// A shape style that represents a separator or divider line.
public struct SeparatorShapeStyle: ShapeStyle, Sendable, Equatable {
    /// Creates a default separator shape style.
    public init() {}

    /// Evaluates the shape style in the given layout context.
    public func _resolve(in environment: EnvironmentValues) -> Color {
        Color.separator.resolved(in: environment)
    }

    public static func == (lhs: SeparatorShapeStyle, rhs: SeparatorShapeStyle) -> Bool {
        true
    }
}

extension ShapeStyle where Self == SeparatorShapeStyle {
    /// A separator shape style.
    public static var separator: SeparatorShapeStyle {
        SeparatorShapeStyle()
    }
}

/// A reference to a Metal shader library.
@dynamicMemberLookup
public struct ShaderLibrary: Equatable, @unchecked Sendable {
    /// The source or location of the shader library.
    public enum Source: Equatable {
        case defaultLibrary
        case bundle(Bundle)
        case data(Data)
        case url(URL)
    }

    /// The origin of this shader library.
    public var source: Source

    /// The default shader library for the current process.
    public static let `default`: ShaderLibrary = ShaderLibrary(source: .defaultLibrary)

    /// Creates a shader library from a bundle.
    public static func bundle(_ bundle: Bundle) -> ShaderLibrary {
        ShaderLibrary(source: .bundle(bundle))
    }

    /// Creates a shader library from raw data.
    public init(data: Data) {
        self.source = .data(data)
    }

    /// Creates a shader library from a file URL.
    public init(url: URL) {
        self.source = .url(url)
    }

    internal init(source: Source) {
        self.source = source
    }

    /// Accesses a shader function by name dynamically on the default library.
    public static subscript(dynamicMember name: String) -> ShaderFunction {
        ShaderLibrary.default[dynamicMember: name]
    }

    /// Accesses a shader function by name dynamically.
    public subscript(dynamicMember name: String) -> ShaderFunction {
        ShaderFunction(library: self, name: name)
    }

    public static func == (lhs: ShaderLibrary, rhs: ShaderLibrary) -> Bool {
        lhs.source == rhs.source
    }
}

/// A specific GPU shader function from a library.
@dynamicCallable
public struct ShaderFunction: Equatable, Sendable {
    /// The library containing the function.
    public var library: ShaderLibrary

    /// The symbol name of the shader function.
    public var name: String

    /// Creates a shader function with the specified library and symbol name.
    public init(library: ShaderLibrary, name: String) {
        self.library = library
        self.name = name
    }

    /// Dynamically calls the shader function to construct a `Shader` instance.
    public func dynamicallyCall(withArguments args: [Shader.Argument]) -> Shader {
        Shader(function: self, arguments: args)
    }

    public static func == (lhs: ShaderFunction, rhs: ShaderFunction) -> Bool {
        lhs.library == rhs.library && lhs.name == rhs.name
    }
}

/// A custom GPU shader definition with function and typed arguments.
public struct Shader: Equatable, Sendable {
    /// An argument passed to a GPU shader function.
    public struct Argument: Equatable, Sendable {
        internal enum Storage: Equatable, Sendable {
            case float(Float)
            case float2(Float, Float)
            case float3(Float, Float, Float)
            case float4(Float, Float, Float, Float)
            case floatArray([Float])
            case boundingRect
            case color(Color)
            case colorArray([Color])
            case image(Image)
            case data(Data)
        }

        internal var storage: Storage

        @usableFromInline
        internal static func _float(_ x: Float) -> Shader.Argument {
            Shader.Argument(storage: .float(x))
        }

        @usableFromInline
        internal static func _float2(_ x: Float, _ y: Float) -> Shader.Argument {
            Shader.Argument(storage: .float2(x, y))
        }

        @usableFromInline
        internal static func _float3(_ x: Float, _ y: Float, _ z: Float) -> Shader.Argument {
            Shader.Argument(storage: .float3(x, y, z))
        }

        @usableFromInline
        internal static func _float4(_ x: Float, _ y: Float, _ z: Float, _ w: Float) -> Shader.Argument {
            Shader.Argument(storage: .float4(x, y, z, w))
        }

        public static func float<T: BinaryFloatingPoint>(_ x: T) -> Shader.Argument {
            _float(Float(x))
        }

        public static func float2<T: BinaryFloatingPoint>(_ x: T, _ y: T) -> Shader.Argument {
            _float2(Float(x), Float(y))
        }

        public static func float3<T: BinaryFloatingPoint>(_ x: T, _ y: T, _ z: T) -> Shader.Argument {
            _float3(Float(x), Float(y), Float(z))
        }

        public static func float4<T: BinaryFloatingPoint>(_ x: T, _ y: T, _ z: T, _ w: T) -> Shader.Argument {
            _float4(Float(x), Float(y), Float(z), Float(w))
        }

        public static func float2(_ point: AtomicGraphics.CGPoint.PlatformValue) -> Shader.Argument {
            let geometry = AtomicGraphics.CGPoint(platformValue: point)
            return float2(geometry.x, geometry.y)
        }

        public static func float2(_ size: AtomicGraphics.CGSize.PlatformValue) -> Shader.Argument {
            let geometry = AtomicGraphics.CGSize(platformValue: size)
            return float2(geometry.width, geometry.height)
        }

        public static func float2(_ vector: AtomicGraphics.CGVector.PlatformValue) -> Shader.Argument {
            let geometry = AtomicGraphics.CGVector(platformValue: vector)
            return float2(geometry.dx, geometry.dy)
        }

        public static func floatArray(_ array: [Float]) -> Shader.Argument {
            Shader.Argument(storage: .floatArray(array))
        }

        public static var boundingRect: Shader.Argument {
            Shader.Argument(storage: .boundingRect)
        }

        public static func color(_ color: Color) -> Shader.Argument {
            Shader.Argument(storage: .color(color))
        }

        public static func colorArray(_ array: [Color]) -> Shader.Argument {
            Shader.Argument(storage: .colorArray(array))
        }

        public static func image(_ image: Image) -> Shader.Argument {
            Shader.Argument(storage: .image(image))
        }

        public static func data(_ data: Data) -> Shader.Argument {
            Shader.Argument(storage: .data(data))
        }

        public static func == (lhs: Shader.Argument, rhs: Shader.Argument) -> Bool {
            lhs.storage == rhs.storage
        }
    }

    /// The target shader function to execute.
    public var function: ShaderFunction

    /// The arguments passed to the shader.
    public var arguments: [Shader.Argument]

    /// Whether color values are dithered during output rasterization.
    public var dithersColor: Bool = false

    /// Creates a shader with the given function and arguments.
    public init(function: ShaderFunction, arguments: [Shader.Argument] = []) {
        self.function = function
        self.arguments = arguments
    }

    public static func == (lhs: Shader, rhs: Shader) -> Bool {
        lhs.function == rhs.function &&
        lhs.arguments == rhs.arguments &&
        lhs.dithersColor == rhs.dithersColor
    }

    /// Pre-compiles the shader for a particular pipeline usage.
    public func compile(as type: Shader.UsageType) async throws {
        #if os(macOS)
        _ = function.name
        #endif
    }

    /// Types of pipeline usages for shader compilation.
    public struct UsageType: Hashable, Sendable {
        private let rawValue: String

        private init(_ rawValue: String) {
            self.rawValue = rawValue
        }

        public static let shapeStyle: Shader.UsageType = Shader.UsageType("shapeStyle")
        public static let colorEffect: Shader.UsageType = Shader.UsageType("colorEffect")
        public static let distortionEffect: Shader.UsageType = Shader.UsageType("distortionEffect")
        public static let layerEffect: Shader.UsageType = Shader.UsageType("layerEffect")
    }
}

extension Shader: ShapeStyle {}

extension Shader {
    public func _resolve(in environment: EnvironmentValues) -> Color {
        Color.clear
    }
}

/// A view modifier that applies a shader filter effect.
public struct _ShaderFilterEffect: _RemoveGlobalActorIsolation, ViewModifier, Sendable, Equatable {
    public enum EffectKind: Equatable, Sendable {
        case colorEffect(Shader, isEnabled: Bool)
        case distortionEffect(Shader, maxSampleOffset: AtomicGraphics.CGSize.PlatformValue, isEnabled: Bool)
        case layerEffect(Shader, maxSampleOffset: AtomicGraphics.CGSize.PlatformValue, isEnabled: Bool)
    }

    private enum Filter: Equatable, Sendable {
        case color(Shader, isEnabled: Bool)
        case distortion(Shader, maxSampleOffset: AtomicGraphics.CGSize, isEnabled: Bool)
        case layer(Shader, maxSampleOffset: AtomicGraphics.CGSize, isEnabled: Bool)

        init(_ effect: EffectKind) {
            switch effect {
            case let .colorEffect(shader, isEnabled):
                self = .color(shader, isEnabled: isEnabled)
            case let .distortionEffect(shader, offset, isEnabled):
                self = .distortion(shader, maxSampleOffset: .init(platformValue: offset), isEnabled: isEnabled)
            case let .layerEffect(shader, offset, isEnabled):
                self = .layer(shader, maxSampleOffset: .init(platformValue: offset), isEnabled: isEnabled)
            }
        }

        var effect: EffectKind {
            switch self {
            case let .color(shader, isEnabled):
                .colorEffect(shader, isEnabled: isEnabled)
            case let .distortion(shader, offset, isEnabled):
                .distortionEffect(shader, maxSampleOffset: offset.platformValue, isEnabled: isEnabled)
            case let .layer(shader, offset, isEnabled):
                .layerEffect(shader, maxSampleOffset: offset.platformValue, isEnabled: isEnabled)
            }
        }
    }

    private var filter: Filter

    public var effect: EffectKind {
        get { filter.effect }
        set { filter = Filter(newValue) }
    }

    public init(effect: EffectKind) {
        filter = Filter(effect)
    }

    public func body(content: Content) -> some View {
        content
    }

    /// What it does to a view, in `environment`; `nil` when it leaves the view as it is.
    fileprivate func content(in environment: EnvironmentValues) -> DisplayListContent? {
        func point(_ size: AtomicGraphics.CGSize) -> RenderPoint { RenderPoint(x: size.width, y: size.height) }
        let rendered: RenderFilter
        switch filter {
        case .color(_, false), .distortion(_, _, false), .layer(_, _, false): return nil
        case let .color(shader, _): rendered = .color(shader.rendered(in: environment))
        case let .distortion(shader, offset, _): rendered = .distortion(shader.rendered(in: environment), reach: point(offset))
        case let .layer(shader, offset, _): rendered = .layer(shader.rendered(in: environment), reach: point(offset))
        }
        return .beginFilter(rendered, isPlaced: false)
    }

    nonisolated public static func _makeView(
        modifier: _GraphValue<Self>,
        inputs: _ViewInputs,
        body: @escaping (_Graph, _ViewInputs) -> _ViewOutputs
    ) -> _ViewOutputs {
        var outputs = body(_Graph(), inputs)
        let value = modifier.value, environment = inputs.base.environment
        wrapNode(&outputs, in: inputs) { child in
            guard let content = value.value.content(in: environment.value) else { return child }
            return child.surrounded(identity: displayIdentity(value.id)) { area in (content, area) }
        }
        return outputs
    }
}

extension Shader {
    /// The shader as the renderer runs it, with the colors and the images that `environment` gives to its arguments.
    func rendered(in environment: EnvironmentValues) -> RenderShader {
        func rendered(_ color: Color) -> RenderColor {
            let color = color.resolved(in: environment)
            return RenderColor(red: color.red, green: color.green, blue: color.blue, alpha: color.opacity)
        }
        let library: RenderShader.Library = switch function.library.source {
        case .defaultLibrary: .main
        case let .bundle(bundle): .bundle(bundle.bundlePath)
        case let .data(data): .data(data)
        case let .url(url): .file(url)
        }
        return RenderShader(library: library, name: function.name, arguments: arguments.map { argument in
            switch argument.storage {
            case let .float(x): .floats([x])
            case let .float2(x, y): .floats([x, y])
            case let .float3(x, y, z): .floats([x, y, z])
            case let .float4(x, y, z, w): .floats([x, y, z, w])
            case let .floatArray(values): .floatArray(values)
            case .boundingRect: .boundingRect
            case let .color(color): .color(rendered(color))
            case let .colorArray(colors): .colorArray(colors.map(rendered))
            case let .data(data): .data(data)
            case let .image(image): Self.rendered(image, in: environment)
            }
        })
    }

    private static func rendered(_ image: Image, in environment: EnvironmentValues) -> RenderShader.Argument {
        var context = GraphicsContext(environment: environment)
        var resolved = context.resolve(image)
        // Of a template only its shape counts.
        if resolved.shading != nil { resolved.shading = .color(Color(red: 0, green: 0, blue: 0)) }
        context.draw(resolved, in: LayoutRect(origin: .zero, size: resolved.size))
        let list = (try? DisplayList(items: context.finish()).renderDisplayList()) ?? RenderDisplayList()
        return .image(list, width: resolved.size.width, height: resolved.size.height, scale: environment.displayScale)
    }
}

nonisolated extension View {
    /// Applies a pixel color shader effect to this view.
    public func colorEffect(_ shader: Shader, isEnabled: Bool = true) -> some View {
        modifier(_ShaderFilterEffect(effect: .colorEffect(shader, isEnabled: isEnabled)))
    }

    /// Applies a geometric distortion shader effect to this view.
    public func distortionEffect(_ shader: Shader, maxSampleOffset: AtomicGraphics.CGSize.PlatformValue, isEnabled: Bool = true) -> some View {
        modifier(_ShaderFilterEffect(effect: .distortionEffect(shader, maxSampleOffset: maxSampleOffset, isEnabled: isEnabled)))
    }

    /// Applies a raster layer shader effect to this view.
    public func layerEffect(_ shader: Shader, maxSampleOffset: AtomicGraphics.CGSize.PlatformValue, isEnabled: Bool = true) -> some View {
        modifier(_ShaderFilterEffect(effect: .layerEffect(shader, maxSampleOffset: maxSampleOffset, isEnabled: isEnabled)))
    }
}

extension VisualEffect {
    /// Gives each pixel the color that `shader` says (`SwiftUI.VisualEffect.colorEffect(_:isEnabled:)`).
    public func colorEffect(_ shader: Shader, isEnabled: Bool = true) -> some VisualEffect {
        adding(.shader(_ShaderFilterEffect(effect: .colorEffect(shader, isEnabled: isEnabled))))
    }

    /// Takes each pixel from where `shader` says (`SwiftUI.VisualEffect.distortionEffect(_:maxSampleOffset:isEnabled:)`).
    public func distortionEffect(_ shader: Shader, maxSampleOffset: AtomicGraphics.CGSize.PlatformValue,
                                 isEnabled: Bool = true) -> some VisualEffect {
        adding(.shader(_ShaderFilterEffect(effect: .distortionEffect(shader, maxSampleOffset: maxSampleOffset, isEnabled: isEnabled))))
    }

    /// Gives each pixel the color that `shader` makes of those around it
    /// (`SwiftUI.VisualEffect.layerEffect(_:maxSampleOffset:isEnabled:)`).
    public func layerEffect(_ shader: Shader, maxSampleOffset: AtomicGraphics.CGSize.PlatformValue,
                            isEnabled: Bool = true) -> some VisualEffect {
        adding(.shader(_ShaderFilterEffect(effect: .layerEffect(shader, maxSampleOffset: maxSampleOffset, isEnabled: isEnabled))))
    }
}

extension _VisualEffectStep {
    /// The effect of the function of the app that this step calls, in `environment`.
    func shaderContent(in environment: EnvironmentValues) -> DisplayListContent? {
        if case let .shader(effect) = self { effect.content(in: environment) } else { nil }
    }
}

/// The state of user controls reflecting window activation or key focus.
public enum ControlActiveState: Equatable, CaseIterable, Sendable {
    case key
    case active
    case inactive

    public static var allCases: [ControlActiveState] {
        [.key, .active, .inactive]
    }
}

private struct ControlActiveStateKey: EnvironmentKey {
    static let defaultValue: ControlActiveState = .key
}

extension EnvironmentValues {
    /// The active state of controls in this environment hierarchy.
    public var controlActiveState: ControlActiveState {
        get { self[ControlActiveStateKey.self] }
        set { self[ControlActiveStateKey.self] = newValue }
    }
}
