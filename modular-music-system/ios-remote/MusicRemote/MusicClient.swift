//
//  MusicClient.swift
//  MusicRemote
//
//  Talks to the Modular Music System server running on the Surface RT.
//  Strategy:
//    * A WebSocket (URLSessionWebSocketTask, iOS 13+) gives instant live state.
//    * On iOS 12 (iPhone 5s), URLSessionWebSocketTask is unavailable, so we
//      transparently fall back to lightweight REST polling. Either way the rest
//      of the app just observes `state`.
//
//  The RT host defaults to the gateway IP of its own Wi-Fi hotspot. It can be
//  changed in-app and is persisted in UserDefaults.
//
import Foundation

struct Track {
    var title = "Nothing playing"
    var artist = "—"
    var album = ""
    var duration: Double = 0
    var artworkURL: String?
}

struct PlaybackState {
    var source = "none"
    var isPlaying = false
    var position: Double = 0
    var volume = 50
    var muted = false
    var online = false
    var track = Track()
}

protocol MusicClientDelegate: AnyObject {
    func clientDidUpdate(state: PlaybackState)
    func clientConnectionChanged(connected: Bool)
}

final class MusicClient {

    weak var delegate: MusicClientDelegate?
    private(set) var state = PlaybackState()
    private(set) var connected = false

    // Persisted RT host (hotspot gateway by default).
    var host: String {
        get { UserDefaults.standard.string(forKey: "rt_host") ?? "172.16.42.1" }
        set { UserDefaults.standard.set(newValue, forKey: "rt_host") }
    }
    var port: Int {
        get {
            let p = UserDefaults.standard.integer(forKey: "rt_port")
            return p == 0 ? 8000 : p
        }
        set { UserDefaults.standard.set(newValue, forKey: "rt_port") }
    }

    private var baseURL: String { "http://\(host):\(port)" }
    private let session = URLSession(configuration: .default)
    private var pollTimer: Timer?
    private var wsTask: URLSessionWebSocketTask?

    // MARK: - Lifecycle

    func start() {
        if #available(iOS 13.0, *) {
            connectWebSocket()
        }
        // Always run a slow poll too: it's the iOS-12 path AND a safety net.
        startPolling()
        fetchStateOnce()
    }

    func stop() {
        pollTimer?.invalidate()
        if #available(iOS 13.0, *) { wsTask?.cancel(with: .goingAway, reason: nil) }
    }

    // MARK: - WebSocket (iOS 13+)

    @available(iOS 13.0, *)
    private func connectWebSocket() {
        guard let url = URL(string: "ws://\(host):\(port)/ws") else { return }
        wsTask = session.webSocketTask(with: url)
        wsTask?.resume()
        receiveLoop()
    }

    @available(iOS 13.0, *)
    private func receiveLoop() {
        wsTask?.receive { [weak self] result in
            guard let self = self else { return }
            switch result {
            case .failure:
                self.setConnected(false)
                // fall back to polling; retry socket after a delay
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    self.connectWebSocket()
                }
            case .success(let message):
                self.setConnected(true)
                if case let .string(text) = message,
                   let data = text.data(using: .utf8) {
                    self.handlePayload(data)
                }
                self.receiveLoop()
            }
        }
    }

    @available(iOS 13.0, *)
    private func sendWS(_ dict: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let str = String(data: data, encoding: .utf8) else { return }
        wsTask?.send(.string(str)) { _ in }
    }

    // MARK: - REST

    private func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) {
            [weak self] _ in self?.fetchStateOnce()
        }
    }

    private func fetchStateOnce() {
        guard let url = URL(string: "\(baseURL)/api/state") else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 4
        session.dataTask(with: req) { [weak self] data, _, err in
            guard let self = self else { return }
            if err != nil { self.setConnected(false); return }
            self.setConnected(true)
            if let data = data { self.handlePayload(data) }
        }.resume()
    }

    private func post(_ path: String, body: [String: Any] = [:]) {
        // Prefer the websocket for transport commands when available.
        guard let url = URL(string: "\(baseURL)\(path)") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 4
        session.dataTask(with: req).resume()
    }

    // MARK: - Commands (used by the UI)

    func playPause() {
        if #available(iOS 13.0, *), connected, wsTask != nil {
            sendWS(["action": "playpause"]); return
        }
        post("/api/playpause")
    }

    func next() {
        if #available(iOS 13.0, *), connected, wsTask != nil { sendWS(["action": "next"]); return }
        post("/api/next")
    }

    func previous() {
        if #available(iOS 13.0, *), connected, wsTask != nil { sendWS(["action": "previous"]); return }
        post("/api/previous")
    }

    func setVolume(_ value: Int) {
        if #available(iOS 13.0, *), connected, wsTask != nil {
            sendWS(["action": "volume", "value": value]); return
        }
        post("/api/volume", body: ["value": value])
    }

    func toggleMute() {
        if #available(iOS 13.0, *), connected, wsTask != nil { sendWS(["action": "mute"]); return }
        post("/api/mute")
    }

    func seek(_ position: Double) {
        if #available(iOS 13.0, *), connected, wsTask != nil {
            sendWS(["action": "seek", "position": position]); return
        }
        post("/api/seek", body: ["position": position])
    }

    // MARK: - Parsing

    private func handlePayload(_ data: Data) {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return }
        // Either {"state":..} (REST) or {"type":"state","state":..} (WS)
        guard let s = obj["state"] as? [String: Any] else { return }

        var st = PlaybackState()
        st.source = s["source"] as? String ?? "none"
        st.isPlaying = s["is_playing"] as? Bool ?? false
        st.position = s["position"] as? Double ?? 0
        st.volume = s["volume"] as? Int ?? 50
        st.muted = s["muted"] as? Bool ?? false
        st.online = s["online"] as? Bool ?? false
        if let t = s["track"] as? [String: Any] {
            st.track.title = t["title"] as? String ?? "Nothing playing"
            st.track.artist = t["artist"] as? String ?? "—"
            st.track.album = t["album"] as? String ?? ""
            st.track.duration = t["duration"] as? Double ?? 0
            st.track.artworkURL = t["artwork_url"] as? String
        }
        self.state = st
        DispatchQueue.main.async { self.delegate?.clientDidUpdate(state: st) }
    }

    private func setConnected(_ value: Bool) {
        if connected != value {
            connected = value
            DispatchQueue.main.async { self.delegate?.clientConnectionChanged(connected: value) }
        }
    }
}
