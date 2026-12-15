//
//  QRScannerView.swift
//  Guardian
//
//  Scans the pairing QR code shown under Settings → Devices in the web UI.
//  VisionKit's live scanner; falls back to a message where it is unavailable
//  (simulator, devices without the Neural Engine, camera access denied).
//

import SwiftUI
import Vision
import VisionKit

struct QRScannerView: View {
    /// Called once with the first `guardian://pair` link seen.
    var onScan: (PairingLink) -> Void

    @State private var rejected: String?

    var body: some View {
        Group {
            if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                ZStack(alignment: .bottom) {
                    ScannerRepresentable { payload in
                        if let link = PairingLink(string: payload) {
                            Haptics.success()
                            onScan(link)
                        } else {
                            rejected = "That QR code isn't a Guardian pairing code."
                        }
                    }
                    .ignoresSafeArea()

                    Text(rejected ?? "Point the camera at the QR code under Settings → Devices → Pair iPhone in Guardian's web UI.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .padding(Spacing.m)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                        .padding(Spacing.l)
                }
            } else {
                ContentUnavailableView {
                    Label("Camera scanning unavailable", systemImage: "qrcode.viewfinder")
                } description: {
                    Text("Allow camera access in Settings, or type the six-digit code instead.")
                }
            }
        }
    }
}

private struct ScannerRepresentable: UIViewControllerRepresentable {
    var onPayload: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        try? scanner.startScanning()
        return scanner
    }

    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onPayload: onPayload) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onPayload: (String) -> Void
        private var lastPayload: String?

        init(onPayload: @escaping (String) -> Void) {
            self.onPayload = onPayload
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                guard case .barcode(let barcode) = item, let payload = barcode.payloadStringValue,
                      payload != lastPayload
                else { continue }
                lastPayload = payload
                onPayload(payload)
                return
            }
        }
    }
}
