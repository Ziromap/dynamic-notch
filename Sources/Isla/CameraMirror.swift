import AVFoundation
import SwiftUI

/// "Espejo": your camera, mirrored, to check how you look without opening FaceTime. The camera runs only
/// while the tab is on screen (the island open on Espejo) and stops the moment it closes.
@MainActor @Observable
final class CameraMirror {
    enum Access { case unknown, granted, denied, noCamera }

    private(set) var access: Access = CameraMirror.currentAccess
    /// Set only by IslandModel.updateCamera: on while Espejo is open and you chose to see yourself.
    var wanted = false { didSet { if wanted != oldValue { wanted ? start() : stop() } } }
    /// Every change to the capture session (inputs, start, stop) happens on one serial queue, one at a
    /// time: AVFoundation aborts the app if the session is changed while it is starting.
    @ObservationIgnored private let capture = Capture()
    /// Made once, at launch, before the session ever runs, and reused by every Espejo view: creating a
    /// preview layer also changes the session, so it must never happen while it's starting.
    @ObservationIgnored let previewLayer: AVCaptureVideoPreviewLayer

    /// The system prompt, the first time, only from the packaged app (without the Info.plist text macOS
    /// would end the process) and only when you choose the tab.
    init() {
        previewLayer = AVCaptureVideoPreviewLayer(session: capture.session)
        previewLayer.videoGravity = .resizeAspectFill
        // The camera went away (iPhone out of range, external camera unplugged, lid closed): forget it
        // and, if you're still looking, pick whichever camera is there now.
        let center = NotificationCenter.default
        center.addObserver(forName: AVCaptureDevice.wasDisconnectedNotification, object: nil, queue: .main) { [weak self] note in
            // Only our camera: unplugging AirPods or a microphone must not blink the picture.
            let id = (note.object as? AVCaptureDevice)?.uniqueID
            MainActor.assumeIsolated { self?.reset(ifUsing: id) }
        }
        center.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.recoverFromError() }
        }
    }

    @ObservationIgnored private var lastRecovery = Date.distantPast

    private func reset(ifUsing deviceID: String?) {
        capture.queue.async { [capture, weak self] in
            guard let deviceID, capture.uses(deviceID) else { return }
            capture.reset()
            Task { @MainActor in if let self, self.wanted { self.start() } }
        }
    }

    /// One retry; a second error within 10 s (camera taken by another app, hardware failure) stops for good
    /// instead of looping and blinking the light.
    private func recoverFromError() {
        capture.queue.async { [capture] in capture.reset() }
        guard Date().timeIntervalSince(lastRecovery) > 10 else { access = .noCamera; return }
        lastRecovery = Date()
        if wanted { start() }
    }

    func requestAccess() {
        guard !Self.demoOnly else { return }
        access = Self.currentAccess
        guard access == .unknown,
              Bundle.main.object(forInfoDictionaryKey: "NSCameraUsageDescription") != nil else { return }
        Task {
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            access = granted ? .granted : .denied
            if granted, wanted { start() } // you may have closed the island while the prompt was up
        }
    }

    /// Promo video, with or without its pictures: the camera never starts.
    private static let demoOnly = QA.env["ISLA_MIRROR"] != nil || QA.env["ISLA_PROMO"] != nil
    /// Promo video: these pictures (ISLA_MIRROR=folder, 24 a second) instead of the camera, which stays off.
    static let demoFrames: [NSImage] = QA.env["ISLA_MIRROR"].map { folder in
        ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).sorted()
            .compactMap { NSImage(contentsOfFile: folder + "/" + $0) }
    } ?? []

    private func start() {
        guard !Self.demoOnly else { return }
        access = Self.currentAccess
        guard wanted, access == .granted else { return }
        capture.queue.async { [capture, weak self] in
            guard capture.start() else {
                Task { @MainActor in self?.access = .noCamera }
                return
            }
        }
    }

    private func stop() {
        capture.queue.async { [capture] in capture.stop() }
    }

    static func openPrivacySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")!)
    }

    private static var currentAccess: Access {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .granted
        case .notDetermined: .unknown
        default: .denied
        }
    }
}

struct MirrorWidget: View {
    let model: IslandModel
    private var mirror: CameraMirror { model.mirror }

    var body: some View {
        Group {
            if !CameraMirror.demoFrames.isEmpty {
                TimelineView(.periodic(from: .now, by: 1 / 24)) { context in
                    let frames = CameraMirror.demoFrames
                    Image(nsImage: frames[Int(context.date.timeIntervalSinceReferenceDate * 24) % frames.count])
                        .resizable().scaledToFill()
                }
                .frame(height: 200)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            } else {
            switch mirror.access {
            case .granted where model.mirrorChosen:
                CameraPreview(layer: mirror.previewLayer)
                    .scaleEffect(x: -1, y: 1) // mirrored, like FaceTime's preview
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityLabel(tr("Vista de tu cámara", "Your camera view"))
            case .granted:
                message("person.crop.square", tr("La cámara está apagada", "The camera is off"), action: (tr("Verme", "Show Me"), { model.showMirror() }))
            case .unknown:
                message("camera", tr("Dynamic Notch necesita acceso a la cámara para que puedas verte", "Dynamic Notch needs camera access so you can see yourself"),
                        action: (tr("Permitir acceso", "Allow Access"), { model.showMirror() }))
            case .denied:
                message("video.slash", tr("Dynamic Notch no tiene acceso a la cámara", "Dynamic Notch doesn’t have access to the camera"),
                        action: (tr("Abrir Ajustes", "Open Settings"), { CameraMirror.openPrivacySettings() }))
            case .noCamera:
                message("video.slash", tr("No hay ninguna cámara disponible", "No camera available"), action: nil)
            }
            }
        }
        .frame(height: 200)
        .frame(maxWidth: .infinity)
    }

    private func message(_ icon: String, _ text: String, action: (String, () -> Void)?) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 24))
            Text(text).font(.system(size: 13, weight: .medium))
            if let action {
                Button(action.0, action: action.1)
                    .buttonStyle(PressScale())
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(.white.opacity(0.16), in: Capsule())
            }
        }
        .foregroundStyle(.white.opacity(0.45))
    }
}

/// The session and its state, touched only on `queue` (hence @unchecked Sendable).
private final class Capture: @unchecked Sendable {
    let session = AVCaptureSession()
    let queue = DispatchQueue(label: "isla.mirror")
    private var configured = false

    /// On `queue`. False when there's no camera to use.
    func start() -> Bool {
        if !configured {
            guard let camera = Self.camera, let input = try? AVCaptureDeviceInput(device: camera) else { return false }
            session.beginConfiguration()
            session.sessionPreset = .high
            let added = session.canAddInput(input)
            if added { session.addInput(input) }
            session.commitConfiguration()
            guard added else { return false }
            configured = true
        }
        if !session.isRunning { session.startRunning() }
        return true
    }

    /// On `queue`: is this device the camera the session is using?
    func uses(_ deviceID: String) -> Bool {
        session.inputs.contains { ($0 as? AVCaptureDeviceInput)?.device.uniqueID == deviceID }
    }

    /// On `queue`.
    func stop() { if session.isRunning { session.stopRunning() } }

    /// On `queue`: the camera went away; the next start picks whichever one is there now.
    func reset() {
        stop()
        session.beginConfiguration()
        for input in session.inputs { session.removeInput(input) }
        session.commitConfiguration()
        configured = false
    }

    /// The Mac's own camera first; an iPhone (Continuity Camera) or external one only if there is none.
    private static var camera: AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera], mediaType: .video, position: .unspecified)
            .devices.first ?? AVCaptureDevice.default(for: .video)
    }
}

/// The live picture (MirrorWidget flips it). Shows the one shared preview layer; a newer view taking it
/// (tab transitions overlap) simply moves it there.
private struct CameraPreview: NSViewRepresentable {
    let layer: AVCaptureVideoPreviewLayer

    func makeNSView(context: Context) -> PreviewHost { PreviewHost(preview: layer) }
    func updateNSView(_ view: PreviewHost, context: Context) {}

    final class PreviewHost: NSView {
        let preview: AVCaptureVideoPreviewLayer
        init(preview: AVCaptureVideoPreviewLayer) {
            self.preview = preview
            super.init(frame: .zero)
            wantsLayer = true
        }
        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { layer?.addSublayer(preview); needsLayout = true }
        }

        override func layout() {
            super.layout()
            guard preview.superlayer === layer else { return }
            CATransaction.begin(); CATransaction.setDisableActions(true)
            preview.frame = bounds
            CATransaction.commit()
        }
    }
}
