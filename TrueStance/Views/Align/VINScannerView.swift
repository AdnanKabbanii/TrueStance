import SwiftUI
import VisionKit

struct VINScannerSheet: View {
    let onFound: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                if VINScanner.isAvailable {
                    VINScanner { vin in
                        Feedback.shared.success()
                        onFound(vin)
                        dismiss()
                    }
                    .ignoresSafeArea()
                    Text("Point at the VIN on the windscreen corner or the driver's door frame. The barcode works too.")
                        .font(.callout)
                        .multilineTextAlignment(.center)
                        .padding(14)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                        .padding(20)
                } else {
                    ContentUnavailableView("Scanner unavailable",
                                           systemImage: "camera.badge.ellipsis",
                                           description: Text("Allow camera access in Settings, or type the VIN instead."))
                }
            }
            .navigationTitle("Scan VIN")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct VINScanner: UIViewControllerRepresentable {
    let onFound: (String) -> Void

    static var isAvailable: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(
            recognizedDataTypes: [
                .barcode(symbologies: [.code39, .code128, .dataMatrix, .qr]),
                .text(),
            ],
            qualityLevel: .accurate,
            recognizesMultipleItems: true,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}

    static func dismantleUIViewController(_ vc: DataScannerViewController, coordinator: Coordinator) {
        vc.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onFound: onFound) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onFound: (String) -> Void
        private var done = false

        init(onFound: @escaping (String) -> Void) { self.onFound = onFound }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            check(allItems)
        }

        func dataScanner(_ scanner: DataScannerViewController, didUpdate items: [RecognizedItem], allItems: [RecognizedItem]) {
            check(allItems)
        }

        private func check(_ items: [RecognizedItem]) {
            guard !done else { return }
            for item in items {
                let raw: String?
                var fromBarcode = false
                switch item {
                case .barcode(let b):
                    raw = b.payloadStringValue
                    fromBarcode = true
                case .text(let t): raw = t.transcript
                @unknown default: raw = nil
                }
                guard let raw, let vin = Self.findVIN(in: raw, trustWithoutCheckDigit: fromBarcode) else { continue }
                done = true
                onFound(vin)
                return
            }
        }

        static func findVIN(in text: String, trustWithoutCheckDigit: Bool) -> String? {
            let cleaned = text.uppercased().replacingOccurrences(of: " ", with: "")
            guard let regex = try? NSRegularExpression(pattern: "[A-HJ-NPR-Z0-9]{17}") else { return nil }
            let range = NSRange(cleaned.startIndex..., in: cleaned)
            for m in regex.matches(in: cleaned, range: range) {
                guard let r = Range(m.range, in: cleaned) else { continue }
                let candidate = String(cleaned[r])
                if trustWithoutCheckDigit || VINDecoder.checkDigitMatches(candidate) { return candidate }
            }
            return nil
        }
    }
}
