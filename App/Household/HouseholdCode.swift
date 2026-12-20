import CoreImage.CIFilterBuiltins
import Kit
import Store
import SwiftUI

#if os(iOS)
    import VisionKit
#endif

/// Start, pair, join and leave for this account; nil where households cannot be changed.
extension EnvironmentValues {
    @Entry var householdDoor: (any HouseholdDoor)? = nil
}

/// The invite as a QR: dark modules on the lighter of the theme's ground and ink, since a scanner may not read a
/// code drawn light on dark.
struct HouseholdQR: View {
    let payload: String
    @Environment(\.look) private var look

    var body: some View {
        let p = look.palette
        let (ink, ground) = Self.lightness(p.text) < Self.lightness(p.bg) ? (p.text, p.bg) : (p.bg, p.text)
        if let image = Self.image(payload) {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .resizable()
                .renderingMode(.template)
                .foregroundStyle(ink.color)
                .scaledToFit()
                .padding(Space.l)
                .background(ground.color, in: RoundedRectangle(cornerRadius: Radius.card))
                .frame(maxWidth: 300)
                .accessibilityLabel("The code as a QR code")
        }
    }

    static func lightness(_ c: RGBA) -> Int { 299 * Int(c.r) + 587 * Int(c.g) + 114 * Int(c.b) }

    /// The modules opaque, everything else clear, so the view can tint them.
    static func image(_ payload: String) -> CGImage? {
        let qr = CIFilter.qrCodeGenerator()
        qr.message = Data(payload.utf8)
        qr.correctionLevel = "M"
        guard let modules = qr.outputImage else { return nil }
        let mask = CIFilter.maskToAlpha()
        mask.inputImage = modules.applyingFilter("CIColorInvert")
        guard let out = mask.outputImage else { return nil }
        return CIContext().createCGImage(out, from: out.extent)
    }
}

/// VisionKit's camera reading QR codes; `found` gets each payload it reads.
struct HouseholdScanner {
    let found: @MainActor (String) -> Void

    @MainActor static var available: Bool {
        #if os(iOS)
            DataScannerViewController.isSupported && DataScannerViewController.isAvailable
        #else
            false
        #endif
    }
}

#if os(iOS)
    extension HouseholdScanner: UIViewControllerRepresentable {
        typealias Found = @MainActor (String) -> Void

        final class Coordinator: NSObject, DataScannerViewControllerDelegate {
            let found: Found
            init(found: @escaping Found) { self.found = found }

            func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
                for case .barcode(let code) in addedItems {
                    if let payload = code.payloadStringValue { found(payload) }
                }
            }
        }

        func makeCoordinator() -> Coordinator { Coordinator(found: found) }

        func makeUIViewController(context: Context) -> DataScannerViewController {
            let scanner = DataScannerViewController(
                recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced, isHighlightingEnabled: true)
            scanner.delegate = context.coordinator
            try? scanner.startScanning()
            return scanner
        }

        func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}

        static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
            scanner.stopScanning()
        }
    }
#endif
