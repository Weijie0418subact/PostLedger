@preconcurrency import AVFoundation
import SwiftUI

/// Camera QR Code scanner for Taiwan e-invoice left QR Code.
/// Provides a paste fallback when running on the iOS Simulator.
struct InvoiceQRScannerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager

    @AppStorage("postledger.developerModeEnabled")
    private var developerModeEnabled: Bool = false

    let onScanned: (String) -> Void

    @State private var manualQRText = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                #if targetEnvironment(simulator)
                simulatorFallbackView
                #else
                if AVCaptureDevice.default(for: .video) != nil {
                    ZStack(alignment: .bottom) {
                        CameraPreviewContainer { code in
                            onScanned(code)
                            dismiss()
                        }
                        .ignoresSafeArea(edges: .bottom)

                        Text("請將鏡頭對準電子發票證明聯「左側」QR Code")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                            .padding(.bottom, 28)
                    }
                } else {
                    simulatorFallbackView
                }
                #endif
            }
            .navigationTitle("掃描電子發票 QR")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") { dismiss() }
                }
            }
        }
    }

    private var simulatorFallbackView: some View {
        Form {
            Section("模擬器／手動貼上 QR 內容") {
                TextEditor(text: $manualQRText)
                    .frame(minHeight: 110)
                    .font(.caption.monospaced())
                Button("解析並匯入") {
                    onScanned(manualQRText)
                    dismiss()
                }
                .tint(themeManager.buttonColor)
                .disabled(manualQRText.trimmingCharacters(in: .whitespacesAndNewlines).count < 77)
            }
            if developerModeEnabled {
                Section("開發者測試") {
                    Button("填入測試發票 QR 字串") {
                        manualQRText = "AB1234567811512119999000001000000010a0000000012345678abcd1234efgh5678ijkl9012**:1:1:95無鉛汽油:1:266"
                    }
                    .tint(themeManager.buttonColor)
                }
            }
        }
    }
}

#if !targetEnvironment(simulator)
private struct CameraPreviewContainer: UIViewControllerRepresentable {
    let onCodeDetected: (String) -> Void

    func makeUIViewController(context: Context) -> QRScannerViewController {
        let vc = QRScannerViewController()
        vc.onCodeDetected = onCodeDetected
        return vc
    }

    func updateUIViewController(_ uiViewController: QRScannerViewController, context: Context) {}
}

private final class QRScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCodeDetected: ((String) -> Void)?

    private let session = AVCaptureSession()
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var hasEmitted = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        configureSession()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer?.frame = view.bounds
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let captureSession = session
        DispatchQueue.global(qos: .userInitiated).async {
            if !captureSession.isRunning {
                captureSession.startRunning()
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        let captureSession = session
        DispatchQueue.global(qos: .userInitiated).async {
            if captureSession.isRunning {
                captureSession.stopRunning()
            }
        }
    }

    private func configureSession() {
        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            return
        }
        session.addInput(input)

        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]

        let preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
        previewLayer = preview
    }

    nonisolated func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        guard let object = metadataObjects.first as? AVMetadataMachineReadableCodeObject,
              let value = object.stringValue else {
            return
        }
        Task { @MainActor [weak self] in
            guard let self, !self.hasEmitted else { return }
            self.hasEmitted = true
            self.onCodeDetected?(value)
        }
    }
}
#endif
