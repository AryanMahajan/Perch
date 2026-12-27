import AVFoundation
import SwiftUI

extension PerchModule {
    static func mirror(_ mirror: Mirror, mic: MicCheck) -> PerchModule {
        PerchModule(id: "mirror", title: "Mirror", symbol: "camera.fill", size: CGSize(width: 540, height: 310)) {
            AnyView(MirrorView(mirror: mirror, mic: mic))
        }
    }
}

private struct MirrorView: View {
    let mirror: Mirror
    let mic: MicCheck

    var body: some View {
        ZStack {
            if mirror.status == .on {
                CameraPreview(session: mirror.session)
                    // A new camera needs a new connection to flip.
                    .id(mirror.selectedID)
                    .clipShape(.rect(cornerRadius: 16))
                    .overlay(alignment: .bottom) { controls }
                    .accessibilityLabel("Camera preview")
                    .transition(.opacity)
            } else {
                intro.transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 10)
        .animation(.smooth(duration: 0.25), value: mirror.status)
        .animation(.smooth(duration: 0.25), value: mic.status)
        .task(id: mirror.status == .on || mic.status == .on) {
            guard mirror.status == .on || mic.status == .on else { return }
            try? await Task.sleep(for: Mirror.timeLimit)
            if !Task.isCancelled { stop() }
        }
        .onDisappear { stop() }
    }

    private func stop() {
        mirror.stop()
        mic.stop()
    }

    private var intro: some View {
        VStack(spacing: 10) {
            Text("Check how you look before a call").font(.system(size: 14, weight: .semibold))
            message
                .font(.system(size: 11)).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button { Task { await mirror.start() } } label: {
                    Text(mirror.status == .starting ? "Starting…" : "Turn on camera")
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 18)
                        .frame(height: 30)
                        .background(.white.opacity(0.18), in: .capsule)
                }
                .buttonStyle(.pressable)
                .disabled(mirror.status == .starting)
                micButton(height: 30, background: .white.opacity(0.18))
            }
            if mic.status == .on {
                Text(mic.name).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            if let micProblem {
                Text(micProblem).font(.system(size: 11)).foregroundStyle(.orange).multilineTextAlignment(.center)
            }
        }
    }

    private var micProblem: String? {
        switch mic.status {
        case .denied: "Allow Perch in System Settings → Privacy & Security → Microphone"
        case .unavailable: "No microphone is available."
        default: nil
        }
    }

    /// Turns into a level bar while it's on. Click again to stop.
    private func micButton(height: CGFloat, background: Color) -> some View {
        Button {
            if mic.status == .on { mic.stop() } else { Task { await mic.start() } }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "mic.fill").font(.system(size: 11, weight: .medium))
                if mic.status == .on {
                    MicLevelBar(mic: mic).transition(.opacity)
                } else {
                    Text(mic.status == .starting ? "Starting…" : "Check mic").font(.system(size: height > 28 ? 12 : 11, weight: .medium))
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: height)
            .background(background, in: .capsule)
        }
        .buttonStyle(.pressable)
        .disabled(mic.status == .starting)
        .help(mic.status == .on ? "\(mic.name). Click to stop." : "Shows how well your microphone hears you. Nothing is recorded.")
        .accessibilityLabel(mic.status == .on ? "Stop checking the microphone" : "Check microphone")
    }

    private var message: some View {
        switch mirror.status {
        case .denied:
            Text("Allow Perch in System Settings → Privacy & Security → Camera").foregroundStyle(.orange)
        case .unavailable:
            Text("No camera is available. Another app may be using it, or the lid may be closed.").foregroundStyle(.orange)
        default:
            Text("Nothing is recorded or saved.\nThe camera and mic turn off when this closes.").foregroundStyle(.secondary)
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            if mirror.cameras.count > 1 {
                Menu {
                    ForEach(mirror.cameras) { camera in
                        Button { Task { await mirror.start(cameraID: camera.id) } } label: {
                            if camera.id == mirror.selectedID { Label(camera.name, systemImage: "checkmark") } else { Text(camera.name) }
                        }
                    }
                } label: {
                    pill(mirror.cameras.first { $0.id == mirror.selectedID }?.name ?? "Camera")
                }
                .menuStyle(.button)
                .buttonStyle(.pressable)
                .accessibilityLabel("Choose camera")
            }
            Spacer()
            if let micProblem { pill(micProblem) }
            micButton(height: 26, background: .black.opacity(0.55))
            Button { mirror.stop() } label: { pill("Turn off") }.buttonStyle(.pressable)
        }
        .padding(10)
    }

    private func pill(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(height: 26)
            .background(.black.opacity(0.55), in: .capsule)
    }
}

/// Its own view, so that the rest of the tab isn't redrawn with every change in level.
private struct MicLevelBar: View {
    let mic: MicCheck

    var body: some View {
        Capsule()
            .fill(.white.opacity(0.25))
            .overlay(alignment: .leading) {
                Capsule().fill(.green).frame(width: max(6, 90 * mic.level))
            }
            .frame(width: 90, height: 6)
            .animation(.linear(duration: 0.06), value: mic.level)
            .accessibilityHidden(true)
    }
}

private struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> PreviewView { PreviewView(session: session) }
    func updateNSView(_ view: PreviewView, context: Context) {}
}

private final class PreviewView: NSView {
    private let preview: AVCaptureVideoPreviewLayer

    init(session: AVCaptureSession) {
        preview = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        preview.videoGravity = .resizeAspectFill
        preview.backgroundColor = .black
        preview.cornerRadius = 16
        preview.masksToBounds = true
        // Flipped like a mirror, whichever camera it is.
        if let connection = preview.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = true
        }
        layer = preview
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}
