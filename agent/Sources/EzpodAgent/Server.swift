import Foundation
import AppKit
import Hummingbird
import HummingbirdWebSocket
import NIOCore
import EzpodCore

/// HTTP + WebSocket server: serves the built web app, app icons and the /ws socket.
struct PodServer {
    let hub: Hub
    let port: Int
    let webRoot: String
    let lanEnabled: Bool
    let token: String

    static func isLoopback(_ address: SocketAddress?) -> Bool {
        guard let ip = address?.ipAddress else { return false }
        return ip == "127.0.0.1" || ip == "::1" || ip.hasPrefix("::ffff:127.")
    }

    static func token(from uri: String) -> String? {
        URLComponents(string: uri)?.queryItems?.first { $0.name == "token" }?.value
    }

    func run() async throws {
        let hub = self.hub
        let token = self.token
        let router = Router(context: PodContext.self)
        router.add(middleware: TokenGate(token: token))
        router.add(middleware: FileMiddleware(webRoot, cacheControl: .init([(MediaType(type: .any), [.noCache])]), searchForIndexHtml: true))
        router.get("/health") { _, _ in "ok" }
        router.get("/icon/app/:pid") { _, ctx -> Response in
            let raw = ctx.parameters.get("pid") ?? ""
            guard let pid = Int32(raw.replacingOccurrences(of: ".png", with: "")),
                  let png = IconCache.shared.png(pid: pid) else { return Response(status: .notFound) }
            return Self.pngResponse(png)
        }
        router.get("/icon/bundle/:id") { _, ctx -> Response in
            let raw = (ctx.parameters.get("id") ?? "").replacingOccurrences(of: ".png", with: "")
            guard let png = IconCache.shared.png(bundleId: raw) else { return Response(status: .notFound) }
            return Self.pngResponse(png)
        }

        let lan = lanEnabled
        let app = Application(
            router: router,
            server: .http1WebSocketUpgrade(configuration: .init(ws: .init(maxFrameSize: 1 << 20))) { request, channel, _ in
                guard request.path?.hasPrefix("/ws") == true else { return .dontUpgrade }
                let remote = !Self.isLoopback(channel.remoteAddress)
                if remote {
                    guard lan, !token.isEmpty, Self.token(from: request.path ?? "") == token else { return .dontUpgrade }
                }
                return .upgrade([:]) { inbound, outbound, _ in
                    let (id, stream) = hub.connect(remote: remote)
                    defer { hub.disconnect(id) }
                    try await withThrowingTaskGroup(of: Void.self) { group in
                        group.addTask {
                            for await msg in stream { try await outbound.write(.text(msg)) }
                        }
                        group.addTask {
                            for try await message in inbound.messages(maxSize: 1 << 20) {
                                guard case .text(let text) = message else { continue }
                                if let reply = await hub.handle(text) {
                                    try await outbound.write(.text(reply))
                                }
                            }
                        }
                        try await group.next()
                        group.cancelAll()
                    }
                }
            },
            configuration: .init(address: .hostname(lanEnabled ? "0.0.0.0" : "127.0.0.1", port: port), serverName: "ezpod")
        )
        try await app.run()
    }

    static func pngResponse(_ png: Data) -> Response {
        var headers = HTTPFields()
        headers[.contentType] = "image/png"
        headers[.cacheControl] = "max-age=3600"
        return Response(status: .ok, headers: headers, body: .init(byteBuffer: ByteBuffer(bytes: png)))
    }
}

/// Over the LAN, icon requests need the pairing token too (the page itself holds no data).
struct PodContext: RequestContext, RemoteAddressRequestContext {
    var coreContext: CoreRequestContextStorage
    let remoteAddress: SocketAddress?
    init(source: ApplicationRequestContextSource) {
        coreContext = .init(source: source)
        remoteAddress = source.channel.remoteAddress
    }
}

struct TokenGate<Context: RemoteAddressRequestContext>: RouterMiddleware {
    let token: String
    func handle(_ request: Request, context: Context, next: (Request, Context) async throws -> Response) async throws -> Response {
        if request.uri.path.hasPrefix("/icon/"), !PodServer.isLoopback(context.remoteAddress) {
            guard !token.isEmpty, request.uri.queryParameters.get("token") == token else {
                return Response(status: .unauthorized)
            }
        }
        return try await next(request, context)
    }
}

/// Renders app icons to 96 px PNGs and caches them.
final class IconCache: @unchecked Sendable {
    static let shared = IconCache()
    private let lock = NSLock()
    private var cache: [String: Data] = [:]

    func png(pid: Int32) -> Data? {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return nil }
        let key = app.bundleIdentifier ?? "pid:\(pid)"
        if let d = lock.withLock({ cache[key] }) { return d }
        guard let icon = app.icon else { return nil }
        return store(key, icon)
    }

    func png(bundleId: String) -> Data? {
        if let d = lock.withLock({ cache[bundleId] }) { return d }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) else { return nil }
        return store(bundleId, NSWorkspace.shared.icon(forFile: url.path))
    }

    private func store(_ key: String, _ image: NSImage) -> Data? {
        let size = 96
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
        NSGraphicsContext.restoreGraphicsState()
        guard let data = rep.representation(using: .png, properties: [:]) else { return nil }
        lock.withLock { cache[key] = data }
        return data
    }
}
