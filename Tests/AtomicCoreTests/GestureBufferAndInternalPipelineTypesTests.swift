import Testing
import Foundation
@testable import AtomicCore

@Suite("Gesture Buffer and Internal Pipeline Types Tests")
@MainActor
struct GestureBufferAndInternalPipelineTypesTests {

    @Test("_GestureInputs and _GestureOutputs properties")
    func gestureInputsAndOutputsBasics() {
        let inputs = _GestureInputs(time: 1.25)
        #expect(inputs.time == 1.25)

        var outputs = _GestureOutputs()
        #expect(outputs.cancelled == false)
        outputs.cancelled = true
        #expect(outputs.cancelled == true)
    }

    @Test("_DynamicPropertyBuffer creation and count")
    func dynamicPropertyBufferBasics() {
        var buffer = _DynamicPropertyBuffer()
        #expect(buffer.count == 0)
        buffer.append(offset: 8)
        #expect(buffer.count == 1)
        #expect(buffer.offsets.first == 8)
    }

    @Test("_CALayerView creation")
    func caLayerViewBasics() {
        let layerView = _CALayerView()
        let view = Text("Layer").modifier(layerView)
        #expect(type(of: view.modifier) == _CALayerView.self)
    }

    @Test("_VisualEffectTransformOutputs properties")
    func visualEffectTransformOutputsBasics() {
        var outputs = _VisualEffectTransformOutputs()
        #expect(outputs.scale == CGSize(width: 1.0, height: 1.0))
        outputs.scale = CGSize(width: 1.5, height: 2.0)
        #expect(outputs.scale == CGSize(width: 1.5, height: 2.0))
    }

    @Test("_ViewListCountInputs properties")
    func viewListCountInputsBasics() {
        let countInputs = _ViewListCountInputs(maxCount: 10)
        #expect(countInputs.maxCount == 10)
    }

    @Test("_TestApp execution marker")
    func testAppBasics() {
        let app = _TestApp(name: "SAGSampleApp")
        #expect(app.name == "SAGSampleApp")
    }
}
