import AppKit
import CMPV
import OpenGL.GL3
import QuartzCore

private func mpvGetProcAddress(_ ctx: UnsafeMutableRawPointer?, _ name: UnsafePointer<CChar>?) -> UnsafeMutableRawPointer? {
    guard let name else { return nil }
    let symbol = CFStringCreateWithCString(kCFAllocatorDefault, name, CFStringBuiltInEncodings.ASCII.rawValue)
    guard let bundle = CFBundleGetBundleWithIdentifier("com.apple.opengl" as CFString) else { return nil }
    return CFBundleGetFunctionPointerForName(bundle, symbol)
}

/// OpenGL layer that libmpv renders video frames into.
final class VideoLayer: CAOpenGLLayer {
    private(set) var renderContext: OpaquePointer?
    private var cglContext: CGLContextObj?
    private let player = Player.shared

    override init() {
        super.init()
        isAsynchronous = false
        needsDisplayOnBoundsChange = true
        backgroundColor = NSColor.black.cgColor
        autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func copyCGLPixelFormat(forDisplayMask mask: UInt32) -> CGLPixelFormatObj {
        let attributes: [CGLPixelFormatAttribute] = [
            kCGLPFAOpenGLProfile, CGLPixelFormatAttribute(UInt32(kCGLOGLPVersion_3_2_Core.rawValue)),
            kCGLPFAAccelerated,
            kCGLPFADoubleBuffer,
            kCGLPFAAllowOfflineRenderers,
            kCGLPFAColorSize, CGLPixelFormatAttribute(32),
            CGLPixelFormatAttribute(0),
        ]
        var pixelFormat: CGLPixelFormatObj?
        var count: GLint = 0
        CGLChoosePixelFormat(attributes, &pixelFormat, &count)
        if pixelFormat == nil {
            return super.copyCGLPixelFormat(forDisplayMask: mask)
        }
        return pixelFormat!
    }

    override func copyCGLContext(forPixelFormat pf: CGLPixelFormatObj) -> CGLContextObj {
        let ctx = super.copyCGLContext(forPixelFormat: pf)
        var swapInterval: GLint = 1
        CGLSetParameter(ctx, kCGLCPSwapInterval, &swapInterval)
        cglContext = ctx
        CGLSetCurrentContext(ctx)
        createRenderContext()
        return ctx
    }

    private func createRenderContext() {
        guard renderContext == nil, let mpv = player.mpv else { return }
        let apiType = strdup("opengl")
        defer { free(apiType) }

        var initParams = mpv_opengl_init_params()
        initParams.get_proc_address = mpvGetProcAddress
        initParams.get_proc_address_ctx = nil

        withUnsafeMutablePointer(to: &initParams) { initPtr in
            var params = [
                mpv_render_param(type: MPV_RENDER_PARAM_API_TYPE, data: UnsafeMutableRawPointer(apiType)),
                mpv_render_param(type: MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, data: UnsafeMutableRawPointer(initPtr)),
                mpv_render_param(type: MPV_RENDER_PARAM_INVALID, data: nil),
            ]
            var ctx: OpaquePointer?
            if mpv_render_context_create(&ctx, mpv, &params) >= 0 {
                renderContext = ctx
            }
        }

        if let rc = renderContext {
            mpv_render_context_set_update_callback(rc, { ctx in
                guard let ctx else { return }
                let layer = Unmanaged<VideoLayer>.fromOpaque(ctx).takeUnretainedValue()
                DispatchQueue.main.async { layer.display() }
            }, Unmanaged.passUnretained(self).toOpaque())
        }
    }

    override func canDraw(inCGLContext ctx: CGLContextObj, pixelFormat pf: CGLPixelFormatObj,
                          forLayerTime t: CFTimeInterval, displayTime ts: UnsafePointer<CVTimeStamp>?) -> Bool {
        true
    }

    override func draw(inCGLContext ctx: CGLContextObj, pixelFormat pf: CGLPixelFormatObj,
                       forLayerTime t: CFTimeInterval, displayTime ts: UnsafePointer<CVTimeStamp>?) {
        CGLSetCurrentContext(ctx)
        guard let rc = renderContext, !player.idle else {
            glClearColor(0, 0, 0, 1)
            glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
            glFlush()
            return
        }

        var fbo: GLint = 0
        glGetIntegerv(GLenum(GL_DRAW_FRAMEBUFFER_BINDING), &fbo)
        var viewport = [GLint](repeating: 0, count: 4)
        glGetIntegerv(GLenum(GL_VIEWPORT), &viewport)

        var fboData = mpv_opengl_fbo()
        fboData.fbo = Int32(fbo)
        fboData.w = Int32(viewport[2])
        fboData.h = Int32(viewport[3])
        fboData.internal_format = 0
        var flipY: Int32 = 1

        withUnsafeMutablePointer(to: &fboData) { fboPtr in
            withUnsafeMutablePointer(to: &flipY) { flipPtr in
                var params = [
                    mpv_render_param(type: MPV_RENDER_PARAM_OPENGL_FBO, data: UnsafeMutableRawPointer(fboPtr)),
                    mpv_render_param(type: MPV_RENDER_PARAM_FLIP_Y, data: UnsafeMutableRawPointer(flipPtr)),
                    mpv_render_param(type: MPV_RENDER_PARAM_INVALID, data: nil),
                ]
                _ = mpv_render_context_render(rc, &params)
            }
        }
        glFlush()
    }

    override func display() {
        super.display()
        CATransaction.flush()
    }

    /// Must run before the mpv handle is destroyed.
    func uninit() {
        guard let rc = renderContext else { return }
        if let ctx = cglContext { CGLSetCurrentContext(ctx) }
        mpv_render_context_set_update_callback(rc, nil, nil)
        mpv_render_context_free(rc)
        renderContext = nil
    }
}

/// Hosts the video layer.
final class VideoView: NSView {
    let videoLayer = VideoLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        layer = videoLayer
        wantsLayer = true
        layerContentsRedrawPolicy = .duringViewResize
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        videoLayer.contentsScale = window?.backingScaleFactor ?? 2
    }

    override var mouseDownCanMoveWindow: Bool { true }
}
