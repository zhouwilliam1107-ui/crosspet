import AVFoundation
import Cocoa

final class MusicPlayerDelegate: NSObject, AVAudioPlayerDelegate {
    weak var app: App?
    init(app: App) { self.app = app }
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { [weak self] in
            self?.app?.onMusicFinished()
        }
    }
}

extension App {
    var musicDir: URL { root.appendingPathComponent("music", isDirectory: true) }

    func ensureMusicDir() {
        try? FileManager.default.createDirectory(at: musicDir, withIntermediateDirectories: true)
    }

    func listMusicFiles() -> [URL] {
        ensureMusicDir()
        let exts: Set<String> = ["mp3", "m4a", "wav", "aac", "flac", "ogg"]
        let items = (try? FileManager.default.contentsOfDirectory(
            at: musicDir,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        return items
            .filter { exts.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
    }

    func preferredPrincessTrack(in files: [URL]) -> URL? {
        let keywords = ["世界第一公主殿下", "world is mine", "world_is_mine", "worldismine", "公主殿下", "ワールドイズマイン"]
        let matched = files.filter { url in
            let lower = url.deletingPathExtension().lastPathComponent.lowercased()
            return keywords.contains { lower.contains($0) }
        }
        if let hiRes = matched.first(where: { $0.pathExtension.lowercased() != "wav" }) {
            return hiRes
        }
        return matched.first ?? files.first
    }

    func handleMusicMessage(_ d: [String: Any]) {
        guard let action = d["music"] as? String else { return }
        switch action {
        case "playPrincess":
            playPrincessSong()
        case "play":
            if let track = d["track"] as? String {
                playMusic(filename: track)
            } else {
                playPrincessSong()
            }
        case "toggle":
            toggleMusicPlayback()
        case "stop":
            stopMusic()
        case "openFolder":
            openMusicFolder()
        case "refresh":
            pushMusicState()
        default:
            break
        }
    }

    @objc func playPrincessSong() {
        let files = listMusicFiles()
        guard let target = preferredPrincessTrack(in: files) else {
            js("say('还没有音乐哦～点「加歌」放进歌单吧 ♪')")
            openMusicFolder()
            return
        }
        playMusicURL(target)
    }

    @objc func playMenuTrack(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        playMusic(filename: name)
    }

    func playMusic(filename: String) {
        let files = listMusicFiles()
        guard let target = files.first(where: { $0.lastPathComponent == filename }) else {
            pushMusicState()
            return
        }
        playMusicURL(target)
    }

    private func playMusicURL(_ url: URL) {
        do {
            musicPlayer?.stop()
            let player = try AVAudioPlayer(contentsOf: url)
            let del = MusicPlayerDelegate(app: self)
            player.delegate = del
            player.volume = 0.75
            player.prepareToPlay()
            player.play()
            musicPlayer = player
            musicDelegate = del
            currentMusicFile = url.lastPathComponent
            isMusicPaused = false
            pushMusicState()
        } catch {
            currentMusicFile = nil
            isMusicPaused = false
            pushMusicState()
            js("say('这首歌好像打不开呀…换一首试试 ♪')")
        }
    }

    @objc func toggleMusicPlayback() {
        guard let player = musicPlayer else {
            playPrincessSong()
            return
        }
        if player.isPlaying {
            player.pause()
            isMusicPaused = true
        } else {
            player.play()
            isMusicPaused = false
        }
        pushMusicState()
    }

    @objc func stopMusic() {
        musicPlayer?.stop()
        musicPlayer = nil
        musicDelegate = nil
        currentMusicFile = nil
        isMusicPaused = false
        pushMusicState()
    }

    @objc func openMusicFolder() {
        ensureMusicDir()
        NSWorkspace.shared.open(musicDir)
    }

    func onMusicFinished() {
        musicPlayer = nil
        musicDelegate = nil
        currentMusicFile = nil
        isMusicPaused = false
        pushMusicState()
    }

    func pushMusicState() {
        let files = listMusicFiles().map { $0.lastPathComponent }
        let playing = musicPlayer?.isPlaying == true
        let state: [String: Any] = [
            "playing": playing,
            "paused": isMusicPaused,
            "current": currentMusicFile ?? "",
            "tracks": files,
        ]
        if let data = try? JSONSerialization.data(withJSONObject: state),
           let json = String(data: data, encoding: .utf8) {
            js("if (window.setMusicState) setMusicState(\(json))")
        }
    }
}
