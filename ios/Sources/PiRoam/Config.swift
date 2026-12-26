import Foundation

struct AppConfig: Codable {
    var serverUrl: String = ""
    var useEmbeddedTailnet: Bool = true
    var localPort: Int = 7832
    var deviceName: String = ""

    var configured: Bool { normalizeServerUrl(serverUrl) != nil }
}

enum ConfigStore {
    static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("PiRoam", isDirectory: true).appendingPathComponent("config.json")
    }

    static func load() -> AppConfig {
        guard let data = try? Data(contentsOf: fileURL),
              var cfg = try? JSONDecoder().decode(AppConfig.self, from: data)
        else { return AppConfig() }
        if let normalized = normalizeServerUrl(cfg.serverUrl) {
            cfg.serverUrl = normalized
        } else {
            cfg.serverUrl = ""
        }
        if cfg.localPort < 1024 { cfg.localPort = 7832 }
        return cfg
    }

    static func save(_ config: AppConfig) {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(config) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}

func normalizeServerUrl(_ raw: String) -> String? {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    guard !text.isEmpty else { return nil }
    let withScheme = text.contains("://") ? text : "https://\(text)"
    guard var comps = URLComponents(string: withScheme) else { return nil }
    guard let scheme = comps.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return nil }
    guard let host = comps.host?.lowercased(), !host.isEmpty else { return nil }
    let port = comps.port ?? 48444
    return "\(scheme)://\(host):\(port)"
}

func buildServerUrl(_ address: String, port: String) -> String? {
    let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    guard !text.isEmpty else { return nil }
    let withScheme = text.contains("://") ? text : "https://\(text)"
    guard let comps = URLComponents(string: withScheme),
          let scheme = comps.scheme?.lowercased(), scheme == "https" || scheme == "http",
          let host = comps.host?.lowercased(), !host.isEmpty
    else { return nil }
    let explicit = comps.port
    let p = explicit ?? Int(port.trimmingCharacters(in: .whitespaces)) ?? 48444
    guard p >= 1 && p <= 65535 else { return nil }
    return "\(scheme)://\(host):\(p)"
}

func originOf(_ url: URL) -> String? {
    guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return nil }
    guard let host = url.host?.lowercased(), !host.isEmpty else { return nil }
    let defaultPort = scheme == "https" ? 443 : 80
    let port = url.port ?? defaultPort
    return port == defaultPort ? "\(scheme)://\(host)" : "\(scheme)://\(host):\(port)"
}

func originOfString(_ raw: String) -> String? {
    guard let url = URL(string: raw) else { return nil }
    return originOf(url)
}

func isLoopbackHost(_ host: String) -> Bool {
    let h = host.lowercased()
    return h == "localhost" || h == "127.0.0.1" || h == "::1" || h == "[::1]"
}

func isSignInPath(_ path: String) -> Bool {
    path.hasPrefix("/_pi-roam/sign-in/") || path.hasPrefix("/_pi-roam/invite/") || path.hasPrefix("/_p4/sign-in/")
}

func pathWithQueryFragment(_ url: URL) -> String {
    var out = url.path.isEmpty ? "/" : url.path
    if let q = url.query { out += "?" + q }
    if let f = url.fragment { out += "#" + f }
    return out
}
