import Foundation
import PiRoamTsnet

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
            let result: Result<String, Error> = await Task.detached {
                do {
                    let proxy = try Tsbridge.start(
                        stateDir: dir, hostname: deviceName, upstream: upstream, port: port
                    )
                    return .success(proxy)
                } catch {
                    return .failure(error)
                }
            }.value
            guard let self, self.generation == gen else { return }
            switch result {
            case .success(let proxy):
                self.proxyUrl = proxy
                self.poll(gen)
            case .failure(let err):
                self.state = "Error"
                self.error = err.localizedDescription
            }
        }
    }

    private func poll(_ gen: Int) {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, self.generation == gen else { return }
                let st = await Task.detached { Tsbridge.state() }.value
                let login = await Task.detached { Tsbridge.loginURL() }.value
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
        Tsbridge.stop()
        state = "NotStarted"
        authUrl = ""
        proxyUrl = ""
        error = ""
    }

    func forget() {
        stop()
        Tsbridge.signOut(stateDir: stateDir)
    }
}
