import AVFoundation
import SwiftUI

extension PerchModule {
    static func mirror(_ mirror: Mirror) -> PerchModule {
        PerchModule(id: "mirror", title: "Mirror", symbol: "camera.fill", size: CGSize(width: 540, height: 310)) {
            AnyView(MirrorView(mirror: mirror))
        }
    }
}

private struct MirrorView: View {
    let mirror: Mirror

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
                    .task {
                        try? await Task.sleep(for: Mirror.timeLimit)
                        if !Task.isCancelled { mirror.stop() }
                    }
            } else {
                intro.transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 10)
        .animation(.smooth(duration: 0.25), value: mirror.status)
        .onDisappear { mirror.stop() }
    }

    private var intro: some View {
        VStack(spacing: 10) {
            Text("Check how you look before a call").font(.system(size: 14, weight: .semibold))
            message
                .font(.system(size: 11)).multilineTextAlignment(.center)
            Button(mirror.status == .starting ? "Starting…" : "Turn on camera") {
                Task { await mirror.start() }
            }
            .buttonStyle(.pressable)
            .disabled(mirror.status == .starting)
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 18)
            .frame(height: 30)
            .background(.white.opacity(0.18), in: .capsule)
        }
    }

    private var message: some View {
        switch mirror.status {
        case .denied:
            Text("Allow Perch in System Settings → Privacy & Security → Camera").foregroundStyle(.orange)
        case .unavailable:
            Text("No camera is available. Another app may be using it, or the lid may be closed.").foregroundStyle(.orange)
        default:
            Text("Nothing is recorded or saved.\nThe camera turns off when this closes.").foregroundStyle(.secondary)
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
