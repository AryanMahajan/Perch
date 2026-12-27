import AVFoundation
import Observation

/// Shows how loud the microphone hears you. Only the level is read; no sound is kept.
///
/// Like the camera, it only starts from a click and stops when the tab goes away.
@Observable
final class MicCheck {
    enum Status { case off, starting, on, denied, unavailable }

    private(set) var status = Status.off
    /// From 0 to 1.
    private(set) var level = 0.0
    private(set) var name = ""

    @ObservationIgnored private lazy var capture = MicCapture()
    /// Goes up with every start and stop, so a slow start can tell that it's no longer wanted.
    @ObservationIgnored private var attempt = 0

    func start() async {
        attempt += 1
        let current = attempt
        status = .starting
        let isAllowed = await AVCaptureDevice.requestAccess(for: .audio)
        guard current == attempt else { return }
        guard isAllowed else {
            status = .denied
            return
        }
        // The one chosen in System Settings, which call apps use too unless told otherwise.
        guard let device = AVCaptureDevice.default(for: .audio) else {
            status = .unavailable
            return
        }
        name = device.localizedName
        let didStart = await capture.start(deviceID: device.uniqueID) { [weak self] decibels in
            Task { @MainActor in self?.received(decibels, attempt: current) }
        }
        guard current == attempt else { return }
        status = didStart ? .on : .unavailable
    }

    func stop() {
        attempt += 1
        if status == .starting || status == .on { capture.stop() }
        status = .off
        level = 0
    }

    private func received(_ decibels: Float, attempt: Int) {
        guard attempt == self.attempt else { return }
        let new = Self.level(decibels: decibels)
        // Up at once, down gently, so the bar is easy to read.
        level = max(new, level * 0.85)
    }

    /// Quiet rooms sit around -50 dB and speech between -30 and -10.
    static func level(decibels: Float) -> Double {
        guard decibels.isFinite else { return 0 }
        return min(max((Double(decibels) + 50) / 45, 0), 1)
    }
}

private nonisolated final class MicCapture: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let session = AVCaptureSession()
    private let output = AVCaptureAudioDataOutput()
    // Everything below is only touched on this queue.
    private let queue = DispatchQueue(label: "local.perch.microphone", qos: .userInitiated)
    private var onLevel: (@Sendable (Float) -> Void)?
    private var lastSent = DispatchTime(uptimeNanoseconds: 0)

    func start(deviceID: String, onLevel: @escaping @Sendable (Float) -> Void) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                self.onLevel = onLevel
                continuation.resume(returning: run(deviceID))
            }
        }
    }

    func stop() {
        queue.async { [self] in
            onLevel = nil
            session.stopRunning()
            session.inputs.forEach(session.removeInput)
        }
    }

    private func run(_ deviceID: String) -> Bool {
        guard let device = AVCaptureDevice(uniqueID: deviceID), let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        let canAdd = session.canAddInput(input)
        if canAdd { session.addInput(input) }
        if session.outputs.isEmpty, session.canAddOutput(output) {
            session.addOutput(output)
            output.setSampleBufferDelegate(self, queue: queue)
        }
        session.commitConfiguration()
        guard canAdd, !session.outputs.isEmpty else { return false }
        session.startRunning()
        return session.isRunning
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = DispatchTime.now()
        // About 20 a second is enough for the bar.
        guard now.uptimeNanoseconds - lastSent.uptimeNanoseconds > 50_000_000 else { return }
        lastSent = now
        if let loudest = connection.audioChannels.map(\.averagePowerLevel).max() { onLevel?(loudest) }
    }
}
