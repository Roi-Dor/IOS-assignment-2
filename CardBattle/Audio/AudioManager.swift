import AVFoundation

/// Centralized sound + music playback. One shared instance so music survives
/// view transitions but can be stopped deterministically on lifecycle events.
final class AudioManager: NSObject {
    static let shared = AudioManager()

    private var musicPlayer: AVAudioPlayer?
    private var musicName: String?
    private var sfxPlayers: [AVAudioPlayer] = []   // keep refs so short SFX aren't deallocated mid-play

    private override init() {
        super.init()
        configureSession()
    }

    private func configureSession() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func url(for name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Sounds")
            ?? Bundle.main.url(forResource: name, withExtension: "wav")
    }

    // MARK: - Background music (looping)

    func startMusic(named name: String) {
        guard musicName != name || musicPlayer == nil else { return }
        guard let url = url(for: name) else { return }
        musicPlayer = try? AVAudioPlayer(contentsOf: url)
        musicPlayer?.numberOfLoops = -1
        musicPlayer?.volume = 0.5
        musicPlayer?.prepareToPlay()
        musicPlayer?.play()
        musicName = name
    }

    func stopMusic() {
        musicPlayer?.stop()
        musicPlayer = nil
        musicName = nil
    }

    func pauseMusic() {
        musicPlayer?.pause()
    }

    func resumeMusic() {
        musicPlayer?.play()
    }

    // MARK: - One-shot effects

    func playFlip() { play(oneShot: "flip") }
    func playWin() { play(oneShot: "win") }
    func playGameOver() { play(oneShot: "gameover") } // reuses the same "gameover" clip for a house win too

    private func play(oneShot name: String) {
        guard let url = url(for: name), let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.delegate = self
        sfxPlayers.append(player)
        player.play()
        sfxPlayers.removeAll { !$0.isPlaying && $0 !== player }
    }
}

extension AudioManager: AVAudioPlayerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        sfxPlayers.removeAll { $0 === player }
    }
}
