import AtomicGraph
import AtomicRender

/// A native control filling the view's frame, as the platform draws its own controls. It takes any size it is offered,
/// and follows the color scheme and the state of the window around it.
@_spi(Host) public struct _NativeControlBezel: _RemoveGlobalActorIsolation, View {
    public typealias Body = Never

    @_spi(Host) public var control: RenderControl

    /// Changes the control when it is drawn, with what was found while placing the views over it.
    var adjust: ((inout RenderControl) -> Void)?

    @_spi(Host) public init(_ control: RenderControl, adjust: ((inout RenderControl) -> Void)? = nil) {
        self.control = control
        self.adjust = adjust
    }

    public var body: Never {
        fatalError("_NativeControlBezel is a primitive view")
    }

    nonisolated public static func _makeView(view: _GraphValue<Self>, inputs: _ViewInputs) -> _ViewOutputs {
        let bezel = view.value
        let environment = inputs.base.environment
        return makeNodeOutputs(in: inputs.owner) {
            let control = bezel.value.control.resolved(in: environment.value)
            let adjust = bezel.value.adjust
            let identity = displayIdentity(bezel.id)
            return LayoutEngineBox(
                measure: { proposal in LayoutSize(width: proposal.width ?? 0, height: proposal.height ?? 0) },
                draw: { frame in
                    var control = control
                    adjust?(&control)
                    return [DisplayListItem(frame: frame.origin, size: frame.size, version: DisplayVersion(value: 1),
                                     identity: identity, payload: 2, content: .control(control))]
                })
        }
    }

    nonisolated public static func _makeViewList(view: _GraphValue<Self>, inputs: _ViewListInputs) -> _ViewListOutputs {
        _ViewListOutputs()
    }
}

extension RenderControl {
    /// The control as its surroundings draw it: in their color scheme and tint, and active only in the key window.
    func resolved(in environment: EnvironmentValues) -> RenderControl {
        var control = self
        control.isDark = environment.colorScheme == .dark
        // Controls show the accent color only in the key window.
        control.isActive = environment.controlActiveState == .key
        if let tint = environment._tint {
            control.tint = RenderColor(red: tint.red, green: tint.green, blue: tint.blue, alpha: tint.opacity)
        }
        if !environment.isEnabled { control.isEnabled = false }
        return control
    }
}
