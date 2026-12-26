import Foundation
import PiRoamTsnet

private func takeCString(_ p: UnsafeMutablePointer<CChar>?) -> String {
    guard let p else { return "" }
    defer { PiRoamFree(p) }
    return String(cString: p)
}

private func startBridge(stateDir: String, hostname: String, upstream: String, port: Int) -> (proxy: String, error: String) {
    var proxy = ""
    stateDir.withCString { dir in
        hostname.withCString { host in
            upstream.withCString { up in
                let out = PiRoamStart(
                    UnsafeMutablePointer(mutating: dir),
                    UnsafeMutablePointer(mutating: host),
                    UnsafeMutablePointer(mutating: up),
                    Int32(port)
                )
                proxy = takeCString(out)
            }
        }
    }
    if proxy.isEmpty {
        return ("", takeCString(PiRoamLastError()))
    }
    return (proxy, "")
}

@MainActor
final class TunnelModel: ObservableObject {
    @Published var state = "NotStarted"
    @Published var authUrl = ""
    @Published var proxyUrl = ""
    @Published var error = ""

    private var generation = 0
    private var pollTask: Task<Void, Never>?

    var stateDir: String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("PiRoam/tsnet", isDirectory: true).path
    }

    func start(_ config: AppConfig, deviceName: String) {
        stop()
        generation += 1
        let gen = generation
        state = "Starting"
        authUrl = ""
        proxyUrl = ""
        error = ""
        let dir = stateDir
        let upstream = config.serverUrl
        let port = config.localPort
        Task { [weak self] in
            let result = await Task.detached {
                startBridge(stateDir: dir, hostname: deviceName, upstream: upstream, port: port)
            }.value
            guard let self, self.generation == gen else { return }
            if result.proxy.isEmpty {
                self.state = "Error"
                self.error = result.error.isEmpty ? "The tunnel helper failed" : result.error
                return
            }
            self.proxyUrl = result.proxy
            self.poll(gen)
        }
    }

    private func poll(_ gen: Int) {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, self.generation == gen else { return }
                let st = await Task.detached { takeCString(PiRoamState()) }.value
                let login = await Task.detached { takeCString(PiRoamLoginURL()) }.value
                guard self.generation == gen else { return }
                if st.hasPrefix("StatusError:") {
                    self.state = "Error"
                    self.error = st
                } else {
                    self.state = st
                }
                self.authUrl = login
                if st == "Running" || st == "Stopped" {
                    return
                }
            }
        }
    }

    func stop() {
        generation += 1
        pollTask?.cancel()
        pollTask = nil
        PiRoamStop()
        state = "NotStarted"
        authUrl = ""
        proxyUrl = ""
        error = ""
    }

    func forget() {
        stop()
        stateDir.withCString { dir in
            PiRoamSignOut(UnsafeMutablePointer(mutating: dir))
        }
    }
}
