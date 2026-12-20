import AppKit

struct SendLimitIssue {
    let service: Limits.Service
    let maximum: Int64
    let items: [ShelfItem]
    var canShrink: Bool { items.count == 1 && (items[0].kind == .video || items[0].kind == .audio) }
    var message: String { service == .whatsapp ? String(localized: "Over WhatsApp limit") : String(localized: "Over email limit") }
}
enum SendLimits {
    static func service(for target: SendTarget) -> Limits.Service? {
        switch target.kind {
        case .openApp(let app): return app.isWhatsApp ? .whatsapp : nil
        case .service(let service): return self.service(for: service)
        default: return nil
        }
    }
    static func service(for service: NSSharingService) -> Limits.Service? {
        if service.title.localizedCaseInsensitiveContains("WhatsApp") { return .whatsapp }
        if service.title == NSSharingService(named: .composeEmail)?.title { return .email }
        return nil
    }
    static func issue(items: [ShelfItem], service: Limits.Service) -> SendLimitIssue? {
        let limit = Limits.send[service]!
        let sizes = items.filter { !$0.isDirectory }.map { $0.size ?? 0 }
        let oversized = service == .email ? sizes.reduce(Int64(0), +) > limit : sizes.contains { $0 > limit }
        return oversized ? SendLimitIssue(service: service, maximum: limit, items: items) : nil
    }
}
