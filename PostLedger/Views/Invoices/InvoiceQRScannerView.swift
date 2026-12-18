@preconcurrency import AVFoundation
import SwiftUI
import UIKit

/// Camera QR Code scanner for Taiwan e-invoice left QR Code.
/// Automatically filters out the adjacent right-hand `**` continuation QR code so dual-QR receipts scan reliably,
/// handles denied camera permissions gracefully, and provides a manual paste mode on all devices.
struct InvoiceQRScannerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ThemeManager.self) private var themeManager

    @AppStorage("postledger.developerModeEnabled")
    private var developerModeEnabled: Bool = false

    let onScanned: (String) -> Void

    @State private var manualQRText = ""
    @State private var useManualInput = false
    @State private var cameraAuthStatus: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .video)
    @State private var scannerHint: String = "請將鏡頭對準電子發票證明聯「左側」QR Code"
    @State private var isRightQRWarning = false

    var body: some View {
        NavigationStack {
            Group {
                #if targetEnvironment(simulator)
                manualInputForm(showCameraPermissionBanner: false)
                #else
                if useManualInput || AVCaptureDevice.default(for: .video) == nil {
                    manualInputForm(showCameraPermissionBanner: false)
                } else {
                    switch cameraAuthStatus {
                    case .authorized:
                        ZStack(alignment: .bottom) {
                            CameraPreviewContainer(
                                onCodeDetected: { code in
                                    dismiss()
                                    onScanned(code)
                                },
                                onRightQRDetected: {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        isRightQRWarning = true
                                        scannerHint = "偵測到右側明細碼，請稍微往左移對準「左側」主 QR Code"
                                    }
                                }
                            )
                            .ignoresSafeArea(edges: .bottom)

                            HStack(spacing: 6) {
                                Image(systemName: isRightQRWarning ? "arrow.left.circle.fill" : "qrcode.viewfinder")
                                    .foregroundStyle(isRightQRWarning ? .orange : .primary)
                                Text(scannerHint)
                                    .font(.caption.weight(.semibold))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                            .padding(.bottom, 28)
                        }

                    case .notDetermined:
                        ProgressView("正在請求相機權限…")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                    case .denied, .restricted:
                        manualInputForm(showCameraPermissionBanner: true)

                    @unknown default:
                        manualInputForm(showCameraPermissionBanner: false)
                    }
                }
                #endif
            }
            .navigationTitle("掃描電子發票 QR")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("關閉") { dismiss() }
                }
                #if !targetEnvironment(simulator)
                if AVCaptureDevice.default(for: .video) != nil && cameraAuthStatus == .authorized {
                    ToolbarItem(placement: .primaryAction) {
                        Button(useManualInput ? "切換相機" : "手動貼上") {
                            useManualInput.toggle()
                        }
                        .tint(themeManager.buttonColor)
                    }
                }
                #endif
            }
            .task {
                #if !targetEnvironment(simulator)
                let current = AVCaptureDevice.authorizationStatus(for: .video)
                cameraAuthStatus = current
                if current == .notDetermined {
                    let granted = await AVCaptureDevice.requestAccess(for: .video)
                    cameraAuthStatus = granted ? .authorized : .denied
                }
                #endif
            }
        }
    }

    private func manualInputForm(showCameraPermissionBanner: Bool) -> some View {
        Form {
            if showCameraPermissionBanner {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("尚未允許相機權限", systemImage: "camera.metering.unknown")
                            .font(.subheadline.bold())
                            .foregroundStyle(.orange)
                        Text("請至 iOS 系統設定開啟「郵袋記帳」的相機權限以掃描紙本發票，或直接在下方貼上 QR Code 原始字串。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            Label("前往系統設定開啟相機", systemImage: "gear")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(themeManager.buttonColor)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("手動貼上左方 QR Code 內容") {
                TextEditor(text: $manualQRText)
                    .frame(minHeight: 110)
                    .font(.caption.monospaced())
                Button("解析並匯入") {
                    let payload = manualQRText
                    dismiss()
                    onScanned(payload)
                }
                .tint(themeManager.buttonColor)
                .disabled(manualQRText.trimmingCharacters(in: .whitespacesAndNewlines).count < 77)
            }

            if developerModeEnabled {
                Section("開發者測試") {
                    Button("填入財政部標準規格測試發票 QR 字串") {
                        manualQRText = "AB1234567811512119999000001000000010a0000000012345678abcd1234efgh5678ijkl9012:**********:1:1:1:95無鉛汽油:1:266"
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
    let onRightQRDetected: () -> Void

    func makeUIViewController(context: Context) -> QRScannerViewController {
        let vc = QRScannerViewController()
        vc.onCodeDetected = onCodeDetected
        vc.onRightQRDetected = onRightQRDetected
        return vc
    }

    func updateUIViewController(_ uiViewController: QRScannerViewController, context: Context) {
        uiViewController.onCodeDetected = onCodeDetected
        uiViewController.onRightQRDetected = onRightQRDetected
    }
}

private final class QRScannerViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCodeDetected: ((String) -> Void)?
    var onRightQRDetected: (() -> Void)?

    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.postledger.qrscanner.session", qos: .userInitiated)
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
        sessionQueue.async {
            if !captureSession.isRunning {
                captureSession.startRunning()
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        let captureSession = session
        sessionQueue.async {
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
        let payloads: [String] = metadataObjects.compactMap {
            ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue
        }
        guard !payloads.isEmpty else { return }

        Task { @MainActor [weak self] in
            self?.processDetectedPayloads(payloads)
        }
    }

    @MainActor
    private func processDetectedPayloads(_ payloads: [String]) {
        guard !hasEmitted else { return }

        // Prefer any valid Taiwan e-invoice left QR Code in the frame, ignoring adjacent right QR (`**...`).
        if let validLeftQR = payloads.first(where: { EInvoiceParser.parseQRCode($0) != nil }) {
            hasEmitted = true
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            onCodeDetected?(validLeftQR)
            return
        }

        if payloads.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("**") }) {
            onRightQRDetected?()
        }
    }
}
#endif
