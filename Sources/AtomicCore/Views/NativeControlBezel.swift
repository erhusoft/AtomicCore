import AtomicGraph
import AtomicRender

/// A native control filling the view's frame, as the platform draws its own controls. It takes any size it is offered,
/// and follows the color scheme and the state of the window around it.
@_spi(Host) public struct _NativeControlBezel: View {
    public typealias Body = Never

    @_spi(Host) public var control: RenderControl

    @_spi(Host) public init(_ control: RenderControl) {
        self.control = control
    }

    public var body: Never {
        fatalError("_NativeControlBezel is a primitive view")
    }

    nonisolated public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        let bezel = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            var control = bezel.value.control
            control.isDark = environment.value.colorScheme == .dark
            // Controls show the accent color only in the key window.
            control.isActive = environment.value.controlActiveState == .key
            if let tint = environment.value._tint {
                control.tint = RenderColor(red: tint.red, green: tint.green, blue: tint.blue, alpha: tint.opacity)
            }
            if !environment.value.isEnabled { control.isEnabled = false }
            let identity = displayIdentity(bezel.id)
            return LayoutEngineBox(
                measure: { proposal in LayoutSize(width: proposal.width ?? 0, height: proposal.height ?? 0) },
                draw: { frame in
                    [DisplayListItem(frame: frame.origin, size: frame.size, version: DisplayVersion(value: 1),
                                     identity: identity, payload: 2, content: .control(control))]
                })
        }
    }

    nonisolated public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}
