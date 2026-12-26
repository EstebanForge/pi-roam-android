import SwiftUI
import UIKit

@MainActor
final class AppModel: ObservableObject {
    @Published var config: AppConfig
    @Published var tunnel = TunnelModel()
    @Published var webURL: URL?
    @Published var pendingPath: String?
    @Published var errorMessage = ""
    @Published var showingSettings = false

    private var watchTask: Task<Void, Never>?

    init() {
        config = ConfigStore.load()
        if config.configured { start() }
    }

    var loopbackOrigin: String { "http://127.0.0.1:\(config.localPort)" }
    var serverOrigin: String? { originOfString(config.serverUrl) }

    func start() {
        watchTask?.cancel()
        webURL = nil
        guard config.configured else { return }
        if !config.useEmbeddedTailnet {
            openWeb(base: config.serverUrl)
            return
        }
        let device = config.deviceName.isEmpty ? defaultDeviceName() : config.deviceName
        tunnel.start(config, deviceName: device)
        watchTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 700_000_000)
                guard let self else { return }
                if self.tunnel.state == "Running", !self.tunnel.proxyUrl.isEmpty {
                    self.openWeb(base: self.tunnel.proxyUrl)
                    return
                }
                if self.tunnel.state == "Error" { return }
            }
        }
    }

    func stop() {
        watchTask?.cancel()
        tunnel.stop()
        webURL = nil
    }

    func openWeb(base: String) {
        let trimmed = base.hasSuffix("/") ? String(base.dropLast()) : base
        let path = pendingPath ?? "/"
        pendingPath = nil
        webURL = URL(string: trimmed + (path.hasPrefix("/") ? path : "/" + path))
    }

    func submitSignInLink(_ raw: String) -> String? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host, !host.isEmpty,
              isSignInPath(url.path)
        else {
            return "That is not a Pi Roam sign-in link"
        }
        let defaultPort = scheme == "https" ? 443 : 80
        let port = url.port ?? defaultPort
        let server = "\(scheme)://\(host.lowercased()):\(port)"
        let path = pathWithQueryFragment(url)
        let loopback = isLoopbackHost(host)
        if loopback && config.configured {
            pendingPath = path
        } else if normalizeServerUrl(config.serverUrl) != server {
            config.serverUrl = server
            if loopback { config.useEmbeddedTailnet = false }
            ConfigStore.save(config)
            pendingPath = path
            start()
            return nil
        } else {
            pendingPath = path
        }
        if config.useEmbeddedTailnet {
            if tunnel.state == "Running", !tunnel.proxyUrl.isEmpty {
                openWeb(base: tunnel.proxyUrl)
            } else if tunnel.state == "Error" || tunnel.state == "NotStarted" {
                start()
            }
        } else {
            openWeb(base: config.serverUrl)
        }
        return nil
    }

    func saveAndReconnect(address: String, port: String, embedded: Bool, localPort: String, deviceName: String) {
        guard let server = buildServerUrl(address, port: port) else {
            errorMessage = "Enter a valid Pi Roam server address"
            return
        }
        errorMessage = ""
        var next = AppConfig()
        next.serverUrl = server
        next.useEmbeddedTailnet = embedded
        next.localPort = Int(localPort).flatMap { $0 >= 1024 && $0 <= 65535 ? $0 : nil } ?? 7832
        next.deviceName = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        config = next
        ConfigStore.save(next)
        start()
    }

    func forgetTunnel() {
        watchTask?.cancel()
        tunnel.forget()
        webURL = nil
        start()
    }

    private func defaultDeviceName() -> String {
        let raw = UIDevice.current.name.lowercased()
        let safe = String(raw.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : "-" })
        return "pi-roam-" + (safe.isEmpty ? "ios" : String(safe.prefix(24)))
    }
}

struct ContentView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Group {
            if let url = model.webURL {
                WebView(
                    url: url,
                    serverOrigin: model.serverOrigin,
                    embedded: model.config.useEmbeddedTailnet,
                    loopbackOrigin: model.loopbackOrigin
                )
                .ignoresSafeArea(edges: .bottom)
            } else if model.config.configured {
                StatusView(model: model)
            } else {
                SetupView(model: model)
            }
        }
        .sheet(isPresented: $model.showingSettings) {
            SettingsView(model: model)
        }
    }
}

struct SetupView: View {
    @ObservedObject var model: AppModel
    @State private var address = ""
    @State private var port = "48444"
    @State private var embedded = true
    @State private var deviceName = ""
    @State private var localPort = "7832"
    @State private var signInLink = ""
    @State private var linkError = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Enter the Tailscale address of the machine that runs Pi Roam. The app joins your tailnet itself, so no VPN app is needed.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    TextField("Tailscale address", text: $address)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Port", text: $port)
                        .keyboardType(.numberPad)
                } header: {
                    Text("Connect to Pi Roam")
                }
                Section {
                    Toggle("Use embedded Tailscale node", isOn: $embedded)
                    TextField("Device name", text: $deviceName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Local tunnel port", text: $localPort)
                        .keyboardType(.numberPad)
                } header: {
                    Text("Advanced")
                }
                Section {
                    Button("Connect") {
                        model.saveAndReconnect(address: address, port: port, embedded: embedded, localPort: localPort, deviceName: deviceName)
                    }
                    if !model.errorMessage.isEmpty {
                        Text(model.errorMessage).foregroundStyle(.red)
                    }
                }
                Section {
                    TextField("https://…/_pi-roam/sign-in/link/…", text: $signInLink)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Use sign-in link") {
                        linkError = model.submitSignInLink(signInLink) ?? ""
                    }
                    if !linkError.isEmpty {
                        Text(linkError).foregroundStyle(.red)
                    }
                } header: {
                    Text("Have a sign-in link?")
                } footer: {
                    Text("Paste the link from Pi Roam (Your settings, Sign-ins and security, Sign in another device). It also fills in the server address.")
                }
            }
            .navigationTitle("Pi Roam")
        }
    }
}

struct StatusView: View {
    @ObservedObject var model: AppModel
    @State private var signInLink = ""
    @State private var linkError = ""

    private var title: String {
        switch model.tunnel.state {
        case "Starting": return "Connecting…"
        case "NeedsLogin": return "Approve this device in Tailscale"
        case "Running": return "Connected"
        case "Error": return "Tunnel error"
        default: return "Not connected"
        }
    }

    private var text: String {
        switch model.tunnel.state {
        case "Starting": return "Starting the embedded Tailscale tunnel."
        case "NeedsLogin": return "Open the Tailscale sign-in page and approve this device. The app connects automatically after approval."
        case "Running": return "Opening Pi Roam…"
        case "Error": return model.tunnel.error.isEmpty ? "The embedded tunnel could not connect." : model.tunnel.error
        default: return "The tunnel is not running."
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(title).font(.headline)
                    Text(text).foregroundStyle(.secondary)
                    if !model.tunnel.authUrl.isEmpty, let url = URL(string: model.tunnel.authUrl) {
                        Button("Open Tailscale sign-in page") {
                            UIApplication.shared.open(url)
                        }
                        Text(model.tunnel.authUrl).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
                    }
                    Button("Retry") { model.start() }
                    Button("Settings") { model.showingSettings = true }
                }
                Section {
                    TextField("https://…/_pi-roam/sign-in/link/…", text: $signInLink)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Sign in with link") {
                        linkError = model.submitSignInLink(signInLink) ?? ""
                    }
                    if !linkError.isEmpty {
                        Text(linkError).foregroundStyle(.red)
                    }
                } header: {
                    Text("Sign in to Pi Roam")
                } footer: {
                    Text("Paste a sign-in link from Pi Roam (Your settings, Sign-ins and security, Sign in another device).")
                }
            }
            .navigationTitle("Pi Roam")
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var port = "48444"
    @State private var embedded = true
    @State private var deviceName = ""
    @State private var localPort = "7832"

    var body: some View {
        NavigationStack {
            Form {
                Section("Server") {
                    TextField("Tailscale address", text: $address)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Port", text: $port)
                        .keyboardType(.numberPad)
                }
                Section("Tunnel") {
                    Toggle("Use embedded Tailscale node", isOn: $embedded)
                    TextField("Device name", text: $deviceName)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Local tunnel port", text: $localPort)
                        .keyboardType(.numberPad)
                    Text(model.tunnel.state).foregroundStyle(.secondary)
                    if !model.tunnel.authUrl.isEmpty, let url = URL(string: model.tunnel.authUrl) {
                        Button("Open Tailscale sign-in page") {
                            UIApplication.shared.open(url)
                        }
                    }
                    if !model.tunnel.error.isEmpty {
                        Text(model.tunnel.error).foregroundStyle(.red)
                    }
                    Button("Reconnect") { model.start() }
                    Button("Forget tailnet device", role: .destructive) {
                        model.forgetTunnel()
                    }
                }
                Section {
                    Button("Save and reconnect") {
                        model.saveAndReconnect(address: address, port: port, embedded: embedded, localPort: localPort, deviceName: deviceName)
                        dismiss()
                    }
                    if !model.errorMessage.isEmpty {
                        Text(model.errorMessage).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear {
                address = hostOf(model.config.serverUrl)
                port = String(portOf(model.config.serverUrl))
                embedded = model.config.useEmbeddedTailnet
                deviceName = model.config.deviceName
                localPort = String(model.config.localPort)
            }
        }
    }

    private func hostOf(_ serverUrl: String) -> String {
        URL(string: serverUrl)?.host ?? ""
    }

    private func portOf(_ serverUrl: String) -> Int {
        URL(string: serverUrl)?.port ?? 48444
    }
}
