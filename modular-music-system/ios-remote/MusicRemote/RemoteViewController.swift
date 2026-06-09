//
//  RemoteViewController.swift
//  MusicRemote
//
//  The whole remote UI in one screen: album art, title/artist, a scrubber,
//  big prev / play-pause / next buttons, a volume slider with mute, and a
//  connection indicator. Built entirely in code (no storyboards) so it drops
//  cleanly onto an iOS 12 iPhone 5s with a 4" screen.
//
import UIKit

final class RemoteViewController: UIViewController, MusicClientDelegate {

    private let client = MusicClient()

    // UI
    private let artView = UIImageView()
    private let artGlyph = UILabel()
    private let sourceLabel = UILabel()
    private let titleLabel = UILabel()
    private let artistLabel = UILabel()
    private let curTime = UILabel()
    private let durTime = UILabel()
    private let seek = UISlider()
    private let prevBtn = UIButton(type: .system)
    private let playBtn = UIButton(type: .system)
    private let nextBtn = UIButton(type: .system)
    private let muteBtn = UIButton(type: .system)
    private let volume = UISlider()
    private let statusDot = UIView()
    private let statusLabel = UILabel()
    private let settingsBtn = UIButton(type: .system)

    private var isScrubbing = false
    private var isAdjustingVolume = false
    private var lastDuration: Double = 0

    private let bg = UIColor(red: 0.047, green: 0.051, blue: 0.071, alpha: 1)
    private let accent = UIColor(red: 0.114, green: 0.725, blue: 0.329, alpha: 1)
    private let muted = UIColor(red: 0.53, green: 0.55, blue: 0.65, alpha: 1)

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = bg
        buildUI()
        client.delegate = self
        client.start()
    }

    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }

    // MARK: - UI

    private func buildUI() {
        // status row
        statusDot.backgroundColor = muted
        statusDot.layer.cornerRadius = 5
        statusLabel.text = "Connecting…"
        statusLabel.textColor = muted
        statusLabel.font = .systemFont(ofSize: 13, weight: .medium)

        settingsBtn.setTitle("⚙", for: .normal)
        settingsBtn.tintColor = muted
        settingsBtn.titleLabel?.font = .systemFont(ofSize: 22)
        settingsBtn.addTarget(self, action: #selector(openSettings), for: .touchUpInside)

        // artwork
        artView.contentMode = .scaleAspectFill
        artView.clipsToBounds = true
        artView.layer.cornerRadius = 22
        artView.backgroundColor = UIColor(red: 0.11, green: 0.12, blue: 0.16, alpha: 1)
        artGlyph.text = "♪"
        artGlyph.font = .systemFont(ofSize: 90)
        artGlyph.textColor = muted
        artGlyph.textAlignment = .center

        // labels
        sourceLabel.text = "LOCAL"
        sourceLabel.font = .systemFont(ofSize: 12, weight: .heavy)
        sourceLabel.textColor = muted
        sourceLabel.textAlignment = .center

        titleLabel.text = "Nothing playing"
        titleLabel.font = .systemFont(ofSize: 24, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.textAlignment = .center
        titleLabel.numberOfLines = 1
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.7

        artistLabel.text = "—"
        artistLabel.font = .systemFont(ofSize: 16, weight: .regular)
        artistLabel.textColor = muted
        artistLabel.textAlignment = .center

        // seek
        seek.minimumTrackTintColor = .white
        seek.maximumTrackTintColor = UIColor(white: 1, alpha: 0.18)
        seek.setThumbImage(thumb(8), for: .normal)
        seek.addTarget(self, action: #selector(seekTouchDown), for: .touchDown)
        seek.addTarget(self, action: #selector(seekChanged), for: .valueChanged)
        seek.addTarget(self, action: #selector(seekCommit), for: [.touchUpInside, .touchUpOutside])

        curTime.text = "0:00"; durTime.text = "0:00"
        [curTime, durTime].forEach {
            $0.font = .systemFont(ofSize: 12); $0.textColor = muted
        }
        durTime.textAlignment = .right

        // transport buttons
        styleTransport(prevBtn, "⏮", size: 30)
        styleTransport(nextBtn, "⏭", size: 30)
        prevBtn.addTarget(self, action: #selector(tapPrev), for: .touchUpInside)
        nextBtn.addTarget(self, action: #selector(tapNext), for: .touchUpInside)

        playBtn.setTitle("▶", for: .normal)
        playBtn.titleLabel?.font = .systemFont(ofSize: 34)
        playBtn.setTitleColor(UIColor(red: 0.01, green: 0.07, blue: 0.04, alpha: 1), for: .normal)
        playBtn.backgroundColor = accent
        playBtn.layer.cornerRadius = 44
        playBtn.addTarget(self, action: #selector(tapPlay), for: .touchUpInside)

        // volume
        muteBtn.setTitle("🔊", for: .normal)
        muteBtn.titleLabel?.font = .systemFont(ofSize: 22)
        muteBtn.addTarget(self, action: #selector(tapMute), for: .touchUpInside)

        volume.minimumValue = 0; volume.maximumValue = 100; volume.value = 50
        volume.minimumTrackTintColor = accent
        volume.maximumTrackTintColor = UIColor(white: 1, alpha: 0.18)
        volume.setThumbImage(thumb(11), for: .normal)
        volume.addTarget(self, action: #selector(volTouchDown), for: .touchDown)
        volume.addTarget(self, action: #selector(volChanged), for: .valueChanged)
        volume.addTarget(self, action: #selector(volCommit), for: [.touchUpInside, .touchUpOutside])

        // layout via stack views
        let statusRow = UIStackView(arrangedSubviews: [statusDot, statusLabel, spacer(), settingsBtn])
        statusRow.alignment = .center; statusRow.spacing = 8

        let timeRow = UIStackView(arrangedSubviews: [curTime, durTime])
        timeRow.distribution = .fillEqually

        let transport = UIStackView(arrangedSubviews: [prevBtn, playBtn, nextBtn])
        transport.alignment = .center; transport.distribution = .equalCentering

        let volRow = UIStackView(arrangedSubviews: [muteBtn, volume])
        volRow.alignment = .center; volRow.spacing = 12

        let stack = UIStackView(arrangedSubviews: [
            statusRow, artView, sourceLabel, titleLabel, artistLabel,
            seek, timeRow, transport, volRow
        ])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setCustomSpacing(20, after: artistLabel)
        stack.setCustomSpacing(4, after: seek)
        stack.setCustomSpacing(24, after: timeRow)
        stack.setCustomSpacing(26, after: transport)
        view.addSubview(stack)

        statusDot.translatesAutoresizingMaskIntoConstraints = false
        artView.translatesAutoresizingMaskIntoConstraints = false
        playBtn.translatesAutoresizingMaskIntoConstraints = false
        prevBtn.translatesAutoresizingMaskIntoConstraints = false
        nextBtn.translatesAutoresizingMaskIntoConstraints = false

        artView.addSubview(artGlyph)
        artGlyph.translatesAutoresizingMaskIntoConstraints = false

        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 22),
            stack.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -22),
            stack.topAnchor.constraint(equalTo: g.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: g.bottomAnchor, constant: -14),

            statusDot.widthAnchor.constraint(equalToConstant: 10),
            statusDot.heightAnchor.constraint(equalToConstant: 10),

            artView.heightAnchor.constraint(equalTo: artView.widthAnchor),

            artGlyph.centerXAnchor.constraint(equalTo: artView.centerXAnchor),
            artGlyph.centerYAnchor.constraint(equalTo: artView.centerYAnchor),

            playBtn.widthAnchor.constraint(equalToConstant: 88),
            playBtn.heightAnchor.constraint(equalToConstant: 88),
            prevBtn.widthAnchor.constraint(equalToConstant: 64),
            nextBtn.widthAnchor.constraint(equalToConstant: 64),
        ])
    }

    // MARK: - Small helpers

    private func spacer() -> UIView {
        let v = UIView()
        v.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return v
    }

    private func styleTransport(_ b: UIButton, _ glyph: String, size: CGFloat) {
        b.setTitle(glyph, for: .normal)
        b.titleLabel?.font = .systemFont(ofSize: size)
        b.tintColor = .white
        b.setTitleColor(.white, for: .normal)
    }

    private func thumb(_ r: CGFloat) -> UIImage {
        let d = r * 2
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: d, height: d))
        return renderer.image { ctx in
            UIColor.white.setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 0, y: 0, width: d, height: d))
        }
    }

    private func mmss(_ s: Double) -> String {
        let v = max(0, Int(s))
        return String(format: "%d:%02d", v / 60, v % 60)
    }

    // MARK: - Actions

    @objc private func tapPlay() { haptic(); client.playPause() }
    @objc private func tapNext() { haptic(); client.next() }
    @objc private func tapPrev() { haptic(); client.previous() }
    @objc private func tapMute() { haptic(); client.toggleMute() }

    @objc private func seekTouchDown() { isScrubbing = true }
    @objc private func seekChanged() {
        curTime.text = mmss(Double(seek.value) / 100 * lastDuration)
    }
    @objc private func seekCommit() {
        client.seek(Double(seek.value) / 100 * lastDuration)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.isScrubbing = false }
    }

    @objc private func volTouchDown() { isAdjustingVolume = true }
    @objc private func volChanged() { /* live label could go here */ }
    @objc private func volCommit() {
        client.setVolume(Int(volume.value))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { self.isAdjustingVolume = false }
    }

    @objc private func openSettings() {
        let alert = UIAlertController(title: "Connect to RT",
            message: "Enter the Surface RT's hotspot IP and port.",
            preferredStyle: .alert)
        alert.addTextField { $0.text = self.client.host; $0.placeholder = "172.16.42.1" }
        alert.addTextField { $0.text = String(self.client.port); $0.keyboardType = .numberPad }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Save", style: .default) { _ in
            if let h = alert.textFields?[0].text, !h.isEmpty { self.client.host = h }
            if let p = alert.textFields?[1].text, let pi = Int(p) { self.client.port = pi }
            self.client.stop(); self.client.start()
        })
        present(alert, animated: true)
    }

    private func haptic() {
        if #available(iOS 10.0, *) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }

    // MARK: - MusicClientDelegate

    func clientDidUpdate(state: PlaybackState) {
        lastDuration = state.track.duration
        sourceLabel.text = state.source.uppercased()
        titleLabel.text = state.track.title
        artistLabel.text = state.track.artist
        playBtn.setTitle(state.isPlaying ? "❚❚" : "▶", for: .normal)

        if !isScrubbing {
            seek.value = lastDuration > 0 ? Float(state.position / lastDuration * 100) : 0
            curTime.text = mmss(state.position)
            durTime.text = mmss(lastDuration)
        }
        if !isAdjustingVolume {
            volume.value = Float(max(0, state.volume))
        }
        muteBtn.setTitle(state.muted ? "🔇" : "🔊", for: .normal)

        // source-tinted accent for the title pill
        let isSpotify = state.source == "spotify"
        sourceLabel.textColor = isSpotify ? accent : UIColor(red: 0.357, green: 0.557, blue: 0.937, alpha: 1)

        // artwork
        if let urlStr = state.track.artworkURL, let url = URL(string: urlStr) {
            artGlyph.isHidden = true
            loadArtwork(url)
        } else {
            artGlyph.isHidden = false
            artView.image = nil
        }
    }

    func clientConnectionChanged(connected: Bool) {
        statusDot.backgroundColor = connected ? accent : UIColor(red: 1, green: 0.34, blue: 0.44, alpha: 1)
        statusLabel.text = connected ? "Connected to RT" : "Searching for RT…"
    }

    private func loadArtwork(_ url: URL) {
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let data = data, let img = UIImage(data: data) else { return }
            DispatchQueue.main.async { self?.artView.image = img }
        }.resume()
    }
}
