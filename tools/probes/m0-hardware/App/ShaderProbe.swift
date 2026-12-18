import MetalKit
import SwiftUI

// Probe 3: what a full-screen moving backdrop costs. Each run draws one shader
// full screen through Metal, so every frame's command buffer reports its own GPU
// start and end times.
enum BGTheme: String, CaseIterable, Codable {
    case terminal, neon
    var title: String { self == .terminal ? "Terminal" : "Neon" }
    var function: String { self == .terminal ? "terminalBG" : "neonBG" }
    // The plan's ambient rates (themes-and-design.md section 8).
    var themeFPS: Int { self == .terminal ? 15 : 20 }
}

struct ShaderResult: Codable {
    var theme: BGTheme
    var targetFPS: Int
    var seconds: Double
    var frames: Int
    var gpuAvgMs: Double
    var gpuMaxMs: Double
    var pixels: String
    var thermalStart: String
    var thermalWorst: String
    var thermalEnd: String
    var lowPower: Bool

    var fps: Double { Double(frames) / max(seconds, 0.001) }
    var gpuBusy: Double { gpuAvgMs * fps / 10 }       // percent of wall time
    // Pass: the rate held, the GPU averaged under a quarter of a 60 Hz frame,
    // and the phone never got hotter than "fair".
    var passed: Bool {
        fps >= Double(targetFPS) * 0.95 && gpuAvgMs < 4.17 && thermalWorst != "serious" && thermalWorst != "critical"
    }
}

func thermalName(_ s: ProcessInfo.ThermalState) -> String {
    switch s {
    case .nominal: "nominal"
    case .fair: "fair"
    case .serious: "serious"
    case .critical: "critical"
    @unknown default: "unknown"
    }
}

struct Uniforms { var size: SIMD2<Float>; var scale: Float; var t: Float }

final class BGRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    let queue: MTLCommandQueue
    let pipeline: MTLRenderPipelineState
    let theme: BGTheme
    let targetFPS: Int
    let duration: Double
    let onDone: (ShaderResult) -> Void

    private let lock = NSLock()
    private var gpuSum = 0.0, gpuMax = 0.0, frames = 0
    private var start: CFTimeInterval?
    private var lastThermal: CFTimeInterval = 0
    private var thermalStart = ProcessInfo.processInfo.thermalState
    private var thermalWorst = ProcessInfo.processInfo.thermalState
    private var finished = false
    private var pixels = ""

    init?(theme: BGTheme, fps: Int, duration: Double, onDone: @escaping (ShaderResult) -> Void) {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let lib = device.makeDefaultLibrary() else { return nil }
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = lib.makeFunction(name: "fullscreen")
        desc.fragmentFunction = lib.makeFunction(name: theme.function)
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let p = try? device.makeRenderPipelineState(descriptor: desc) else { return nil }
        self.device = device; self.queue = queue; self.pipeline = p
        self.theme = theme; self.targetFPS = fps; self.duration = duration; self.onDone = onDone
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        if start == nil { start = now; thermalStart = ProcessInfo.processInfo.thermalState }
        let t = now - start!
        if now - lastThermal > 1 {
            lastThermal = now
            let s = ProcessInfo.processInfo.thermalState
            if s.rawValue > thermalWorst.rawValue { thermalWorst = s }
        }
        if t >= duration { finish(view, elapsed: t); return }

        guard let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable,
              let cb = queue.makeCommandBuffer(),
              let enc = cb.makeRenderCommandEncoder(descriptor: pass) else { return }
        let size = view.drawableSize
        pixels = "\(Int(size.width))x\(Int(size.height))"
        var u = Uniforms(size: SIMD2(Float(size.width), Float(size.height)),
                         scale: Float(view.contentScaleFactor), t: Float(t))
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        cb.addCompletedHandler { [weak self] cb in
            let ms = (cb.gpuEndTime - cb.gpuStartTime) * 1000
            guard let self, ms > 0 else { return }
            self.lock.lock()
            self.gpuSum += ms; self.gpuMax = max(self.gpuMax, ms); self.frames += 1
            self.lock.unlock()
        }
        cb.present(drawable)
        cb.commit()
    }

    private func finish(_ view: MTKView, elapsed: Double) {
        guard !finished else { return }
        finished = true
        view.isPaused = true
        queue.makeCommandBuffer().map { $0.commit(); $0.waitUntilCompleted() }
        lock.lock()
        let r = ShaderResult(theme: theme, targetFPS: targetFPS, seconds: elapsed, frames: frames,
                             gpuAvgMs: frames > 0 ? gpuSum / Double(frames) : 0, gpuMaxMs: gpuMax,
                             pixels: pixels, thermalStart: thermalName(thermalStart),
                             thermalWorst: thermalName(thermalWorst),
                             thermalEnd: thermalName(ProcessInfo.processInfo.thermalState),
                             lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
        lock.unlock()
        DispatchQueue.main.async { self.onDone(r) }
    }
}

struct MetalBackground: UIViewRepresentable {
    let renderer: BGRenderer
    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: renderer.device)
        v.colorPixelFormat = .bgra8Unorm
        v.preferredFramesPerSecond = renderer.targetFPS
        v.framebufferOnly = true
        v.delegate = renderer
        return v
    }
    func updateUIView(_ uiView: MTKView, context: Context) {}
}

struct ShaderRunView: View {
    let renderer: BGRenderer
    let started = Date()
    let duration: Double
    let cancel: () -> Void

    var body: some View {
        MetalBackground(renderer: renderer)
            .ignoresSafeArea()
            .overlay(alignment: .bottom) {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    let left = max(0, Int(duration - ctx.date.timeIntervalSince(started)))
                    Text("\(left / 60):\(String(format: "%02d", left % 60))  tap to stop")
                        .font(.caption.monospaced()).foregroundStyle(.white.opacity(0.6))
                        .padding(.bottom, 30)
                }
            }
            .onTapGesture(perform: cancel)
            .statusBarHidden()
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

struct ShaderProbeView: View {
    @AppStorage("shaderResults") private var stored = "{}"
    @State private var at60 = false
    @State private var running: BGRenderer?
    private let duration = Args.double("runSeconds") ?? 180

    private var results: [String: ShaderResult] {
        (try? JSONDecoder().decode([String: ShaderResult].self, from: Data(stored.utf8))) ?? [:]
    }

    private func key(_ t: BGTheme, _ fps: Int) -> String { "\(t.rawValue)@\(fps)" }

    var body: some View {
        List {
            Section {
                Picker("Rate", selection: $at60) {
                    Text("Theme rate (15 / 20 fps)").tag(false)
                    Text("60 fps").tag(true)
                }
                .pickerStyle(.segmented)
                ForEach(BGTheme.allCases, id: \.self) { t in
                    Button("Run \(t.title), \(duration >= 60 ? "\(Int(duration / 60)) min" : "\(Int(duration)) s")") { start(t) }
                }
            } footer: {
                Text("Plug nothing in. Leave the phone face up and do not touch it during a run. YES means the rate held, the GPU averaged under 4.17 ms a frame (a quarter of a 60 Hz frame) and the phone stayed nominal or fair.")
            }
            ForEach(results.keys.sorted(), id: \.self) { k in
                if let r = results[k] {
                    Section("\(r.theme.title) at \(r.targetFPS) fps") {
                        Verdict(title: "Cheap enough", value: r.passed)
                        row("GPU per frame", String(format: "%.2f ms avg, %.2f max", r.gpuAvgMs, r.gpuMaxMs))
                        row("GPU busy", String(format: "%.1f%%", r.gpuBusy))
                        row("Frames per second", String(format: "%.1f of %d", r.fps, r.targetFPS))
                        row("Thermal", "\(r.thermalStart) → worst \(r.thermalWorst) → \(r.thermalEnd)")
                        row("Low Power Mode", r.lowPower ? "on" : "off")
                        row("Drawn", "\(r.pixels) px, \(Int(r.seconds)) s")
                    }
                }
            }
        }
        .navigationTitle("Shader cost")
        .fullScreenCover(isPresented: Binding(get: { running != nil }, set: { if !$0 { running = nil } })) {
            if let r = running {
                ShaderRunView(renderer: r, duration: duration) { running = nil }
            }
        }
    }

    private func start(_ t: BGTheme) {
        let fps = at60 ? 60 : t.themeFPS
        running = BGRenderer(theme: t, fps: fps, duration: duration) { r in
            var all = results
            all[key(r.theme, r.targetFPS)] = r
            stored = String(data: try! JSONEncoder().encode(all), encoding: .utf8)!
            running = nil
        }
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).foregroundStyle(.secondary).monospaced() }
    }
}
