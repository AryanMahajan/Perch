import AVFoundation
import Observation

/// Live camera picture for checking yourself before a call. Nothing is recorded or saved.
///
/// The camera only starts from a click, never from the panel opening, and stops when the tab goes away.
@Observable
final class Mirror {
    enum Status { case off, starting, on, denied, unavailable }
    struct Camera: Identifiable, Equatable {
        let id: String
        let name: String
    }

    /// In case the pointer is left resting on the open panel.
    static let timeLimit = Duration.seconds(5 * 60)

    private(set) var status = Status.off
    private(set) var cameras: [Camera] = []
    private(set) var selectedID: String?

    @ObservationIgnored private lazy var capture = CameraCapture()
    /// Goes up with every start and stop, so a slow start can tell that it's no longer wanted.
    @ObservationIgnored private var attempt = 0

    var session: AVCaptureSession { capture.session }

    func start(cameraID: String? = nil) async {
        attempt += 1
        let current = attempt
        status = .starting

        // The first time, this waits for the person to answer. The panel has usually closed by then.
        let isAllowed = await AVCaptureDevice.requestAccess(for: .video)
        guard current == attempt else { return }
        guard isAllowed else {
            status = .denied
            return
        }

        cameras = Self.findCameras()
        let wanted = cameraID ?? selectedID
        guard let camera = cameras.first(where: { $0.id == wanted }) ?? cameras.first else {
            status = .unavailable
            return
        }
        selectedID = camera.id
        let didStart = await capture.start(cameraID: camera.id)
        guard current == attempt else { return }
        status = didStart ? .on : .unavailable
    }

    func stop() {
        attempt += 1
        if status == .starting || status == .on { capture.stop() }
        status = .off
    }

    /// The Mac's own camera comes first, so an iPhone nearby isn't switched on unless it's chosen.
    private static func findCameras() -> [Camera] {
        [AVCaptureDevice.DeviceType.builtInWideAngleCamera, .external, .continuityCamera].flatMap { type in
            AVCaptureDevice.DiscoverySession(deviceTypes: [type], mediaType: .video, position: .unspecified).devices
        }
        .map { Camera(id: $0.uniqueID, name: $0.localizedName) }
    }
}

/// Starting and stopping a camera blocks, so it happens on its own queue, in order.
private nonisolated final class CameraCapture: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "local.perch.camera", qos: .userInitiated)

    func start(cameraID: String) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { [self] in continuation.resume(returning: run(cameraID)) }
        }
    }

    func stop() {
        queue.async { [self] in
            session.stopRunning()
            session.inputs.forEach(session.removeInput)
        }
    }

    private func run(_ cameraID: String) -> Bool {
        guard let device = AVCaptureDevice(uniqueID: cameraID), let input = try? AVCaptureDeviceInput(device: device) else {
            session.stopRunning()
            return false
        }
        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        let canAdd = session.canAddInput(input)
        if canAdd { session.addInput(input) }
        session.commitConfiguration()
        guard canAdd else {
            session.stopRunning()
            return false
        }
        if !session.isRunning { session.startRunning() }
        return session.isRunning
    }
}
