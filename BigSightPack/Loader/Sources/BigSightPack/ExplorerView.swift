#if canImport(UIKit)
import MetalKit
import UIKit

// A Metal view that runs a PackSession and reacts to memory warnings.
public final class PackExplorerView: MTKView, MTKViewDelegate {
    public let session: PackSession
    public private(set) var frameTimes = PackFrameTimes()
    public var onFrame: ((PackExplorerView) -> Void)?
    private var last: CFTimeInterval?
    private var observer: NSObjectProtocol?

    public init(pack: Pack, configuration: PackConfiguration = PackConfiguration()) throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw PackError.unsupported("Metal") }
        session = try PackSession(pack: pack, device: device, configuration: configuration)
        super.init(frame: .zero, device: device)
        colorPixelFormat = session.renderer.colorFormat
        preferredFramesPerSecond = 60
        delegate = self
        observer = NotificationCenter.default.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification,
                                                          object: nil, queue: .main) { [weak self] _ in
            self?.session.handleMemoryWarning()
        }
    }

    public required init(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    public func resetFrameTimes() {
        frameTimes.reset()
    }

    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    public func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = last.map { now - $0 } ?? 1.0 / 60
        last = now
        frameTimes.record(dt)
        session.update(dt: Float(dt))
        onFrame?(self)
        guard let drawable = currentDrawable, let buffer = queue.makeCommandBuffer() else { return }
        session.renderer.render(commandBuffer: buffer, target: drawable.texture)
        buffer.present(drawable)
        buffer.commit()
    }

    private lazy var queue: MTLCommandQueue = device!.makeCommandQueue()!
}
#endif
