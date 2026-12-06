import AppKit
import CoreImage.CIFilterBuiltins
import EzpodCore

/// The Mac's IPv4 addresses, by interface.
func ipv4Addresses() -> [(iface: String, ip: String)] {
    var out: [(iface: String, ip: String)] = []
    var head: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&head) == 0, let first = head else { return out }
    defer { freeifaddrs(head) }
    for p in sequence(first: first, next: { $0.pointee.ifa_next }) {
        guard let sa = p.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET) else { continue }
        var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &buf, socklen_t(buf.count), nil, 0, NI_NUMERICHOST) == 0 {
            out.append((iface: String(cString: p.pointee.ifa_name), ip: String(cString: buf)))
        }
    }
    return out
}

/// A small window with the pairing QR code. The phone's camera opens the link in the pod app.
final class PairWindow {
    private var window: NSWindow?

    func show(_ pairing: Pairing) {
        let size: CGFloat = 260
        let image = qr(pairing.url, size: size)
        let view = NSStackView()
        view.orientation = .vertical
        view.alignment = .centerX
        view.spacing = 12
        view.edgeInsets = NSEdgeInsets(top: 24, left: 28, bottom: 24, right: 28)

        let title = NSTextField(labelWithString: "Pair your pod over Wi-Fi")
        title.font = .systemFont(ofSize: 17, weight: .semibold)
        let body = NSTextField(wrappingLabelWithString:
            "Point the phone's camera at this code and open the link in ezpod. The pod then uses Wi-Fi whenever the USB cable isn't connected.")
        body.alignment = .center
        body.font = .systemFont(ofSize: 12)
        body.textColor = .secondaryLabelColor
        body.preferredMaxLayoutWidth = size + 40
        let img = NSImageView(image: image ?? NSImage())
        img.widthAnchor.constraint(equalToConstant: size).isActive = true
        img.heightAnchor.constraint(equalToConstant: size).isActive = true
        let addr = NSTextField(labelWithString: "\(pairing.host):\(pairing.port)")
        addr.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        addr.textColor = .tertiaryLabelColor
        [title, img, body, addr].forEach(view.addArrangedSubview)

        let w = window ?? NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.title = "ezpod"
        w.contentView = view
        w.isReleasedWhenClosed = false
        w.center()
        window = w
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    private func qr(_ text: String, size: CGFloat) -> NSImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage else { return nil }
        let scaled = out.transformed(by: .init(scaleX: size / out.extent.width, y: size / out.extent.height))
        let rep = NSCIImageRep(ciImage: scaled)
        let img = NSImage(size: rep.size)
        img.addRepresentation(rep)
        return img
    }
}
