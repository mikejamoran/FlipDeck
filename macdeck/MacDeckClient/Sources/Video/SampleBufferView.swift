import SwiftUI
import AVFoundation

/// UIView whose backing layer is an AVSampleBufferDisplayLayer.
final class SampleBufferUIView: UIView {
    override class var layerClass: AnyClass {
        AVSampleBufferDisplayLayer.self
    }

    var displayLayer: AVSampleBufferDisplayLayer {
        layer as! AVSampleBufferDisplayLayer
    }
}

/// SwiftUI wrapper that hands the display layer to the renderer.
struct SampleBufferView: UIViewRepresentable {
    let renderer: VideoStreamRenderer

    func makeUIView(context: Context) -> SampleBufferUIView {
        let view = SampleBufferUIView()
        view.backgroundColor = .black
        view.displayLayer.videoGravity = .resizeAspect
        renderer.attach(layer: view.displayLayer)
        return view
    }

    func updateUIView(_ uiView: SampleBufferUIView, context: Context) {}

    static func dismantleUIView(_ uiView: SampleBufferUIView, coordinator: ()) {
        // Renderer detach happens via session teardown; nothing to do here.
    }
}
