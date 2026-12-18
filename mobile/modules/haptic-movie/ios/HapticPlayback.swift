import AVKit
import CoreHaptics

final class MovieController: AVPlayerViewController {
  var onClose: (() -> Void)?
  override func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    if isBeingDismissed || presentingViewController == nil { onClose?(); onClose = nil }
  }
}

final class HapticPlayback {
  let player: AVPlayer
  let controller = MovieController()
  private var engine: CHHapticEngine?
  private var active: [(end:Double, player:CHHapticPatternPlayer)] = []
  private var segments: [HapticSegment]
  private var scheduled = Set<String>()
  private var nextSegment = 0
  private var timer: Any?
  private var observations: [NSKeyValueObservation] = []
  private var notifications: [NSObjectProtocol] = []
  private var lastMedia: Double?
  private var lastHost = ProcessInfo.processInfo.systemUptime
  private var enabled: Bool
  private var failed = false
  private var finished = false
  private let project: HapticProject
  var onFinish: ((String?) -> Void)?
  private var statusLabel = UILabel()

  init(url: URL, project: HapticProject, enabled: Bool) throws {
    self.project = project
    self.enabled = enabled && CHHapticEngine.capabilitiesForHardware().supportsHaptics
    self.segments = HapticSegment.split(project.effects)
    player = AVPlayer(url:url)
    player.allowsExternalPlayback = false
    controller.player = player
    controller.allowsPictureInPicturePlayback = false
    controller.modalPresentationStyle = .fullScreen
    try AVAudioSession.sharedInstance().setCategory(.playback,mode:.moviePlayback)
    try AVAudioSession.sharedInstance().setActive(true)
    if self.enabled {
      let h = try CHHapticEngine(audioSession: AVAudioSession.sharedInstance())
      h.isAutoShutdownEnabled = false
      h.playsHapticsOnly = true
      engine = h
      h.resetHandler = { [weak self] in DispatchQueue.main.async { self?.restartEngine() } }
      h.stoppedHandler = { [weak self] _ in DispatchQueue.main.async { self?.player.pause(); self?.reset(); self?.setStatus("Motor háptico detenido. Pulsa reproducir para reintentar.") } }
      try h.start()
    }
    controller.onClose = { [weak self] in self?.close() }
    setupStatus()
    timer = player.addPeriodicTimeObserver(forInterval:CMTime(seconds:1.0/60,preferredTimescale:600),queue:.main) { [weak self] _ in self?.tick() }
    observations.append(player.observe(\.timeControlStatus,options:[.new]) { [weak self] _,_ in
      DispatchQueue.main.async {
        guard let self = self else { return }
        if self.player.timeControlStatus == .playing { self.restartEngine(); self.tick() } else { self.reset() }
      }
    })
    if let item = player.currentItem {
      observations.append(item.observe(\.status,options:[.new]) { [weak self] item,_ in
        DispatchQueue.main.async {
          guard let self = self else { return }
          if item.status == .failed { self.fail("No se pudo decodificar el video. Usa MP4/H.264.") }
          if item.status == .readyToPlay {
            let actual = item.duration.seconds
            if actual.isFinite && abs(actual-self.project.video.duration)>1 { self.setStatus("Duración diferente: comprueba que elegiste el mismo video.") }
          }
        }
      })
      notifications.append(NotificationCenter.default.addObserver(forName:.AVPlayerItemTimeJumped,object:item,queue:.main) { [weak self] _ in self?.reset() })
      notifications.append(NotificationCenter.default.addObserver(forName:.AVPlayerItemDidPlayToEndTime,object:item,queue:.main) { [weak self] _ in self?.reset() })
    }
    notifications.append(NotificationCenter.default.addObserver(forName:UIApplication.willResignActiveNotification,object:nil,queue:.main) { [weak self] _ in self?.player.pause(); self?.reset() })
    notifications.append(NotificationCenter.default.addObserver(forName:AVAudioSession.interruptionNotification,object:nil,queue:.main) { [weak self] _ in self?.player.pause(); self?.reset() })
  }

  private func setupStatus() {
    controller.loadViewIfNeeded()
    statusLabel.textColor = UIColor(red:0.77,green:0.95,blue:0.48,alpha:1)
    statusLabel.font = .systemFont(ofSize:11,weight:.medium)
    statusLabel.numberOfLines = 2
    statusLabel.textAlignment = .center
    statusLabel.backgroundColor = UIColor.black.withAlphaComponent(0.65)
    statusLabel.translatesAutoresizingMaskIntoConstraints = false
    controller.view.addSubview(statusLabel)
    NSLayoutConstraint.activate([
      statusLabel.leadingAnchor.constraint(equalTo:controller.view.safeAreaLayoutGuide.leadingAnchor,constant:60),
      statusLabel.trailingAnchor.constraint(equalTo:controller.view.safeAreaLayoutGuide.trailingAnchor,constant:-60),
      statusLabel.bottomAnchor.constraint(equalTo:controller.view.safeAreaLayoutGuide.bottomAnchor,constant:-90)
    ])
    setStatus(enabled ? "Core Haptics · Reproducción a 1×" : "Video sin vibración")
  }

  private func setStatus(_ message: String) { statusLabel.text = message }

  private func restartEngine() {
    guard enabled, !failed, !finished else { return }
    do { try engine?.start(); reset() }
    catch { fail("No se pudo reiniciar Core Haptics: \(error.localizedDescription)") }
  }

  private func reset() {
    for item in active { try? item.player.stop(atTime:CHHapticTimeImmediate) }
    active.removeAll(); scheduled.removeAll(); lastMedia = nil; nextSegment = 0
  }

  private func tick() {
    guard enabled, !failed, !finished, player.timeControlStatus == .playing else { return }
    // First version supports 1× only. Do not let video speed silently change sync.
    if player.rate != 1 { player.rate = 1; reset(); setStatus("Velocidad fijada a 1× para sincronizar los efectos.") }
    let now = player.currentTime().seconds
    guard now.isFinite, let engine = engine else { return }
    let host = ProcessInfo.processInfo.systemUptime
    if let previous = lastMedia, abs((now-previous)-(host-lastHost))>0.15 { reset() }
    lastMedia = now; lastHost = host
    active.removeAll { $0.end < now-0.1 }
    // Schedule against the engine's clock with a small look-ahead. No JS timer
    // participates in native playback. Pause, seek, buffering and interruptions
    // cancel queued players; resuming rebuilds any continuous effect in progress.
    while nextSegment < segments.count {
      let segment = segments[nextSegment]
      if segment.start > now+0.12 { break }
      nextSegment += 1
      if segment.end <= now || scheduled.contains(segment.id) { continue }
      scheduled.insert(segment.id)
      do {
        guard let pattern = try segment.pattern(from:max(now,segment.start)) else { continue }
        let haptic = try engine.makePlayer(with:pattern)
        try haptic.start(atTime:engine.currentTime+max(0,segment.start-now))
        active.append((end:segment.end,player:haptic))
      } catch { fail("Error de reproducción háptica: \(error.localizedDescription)"); break }
    }
  }

  private func fail(_ message: String) { failed = true; player.pause(); reset(); setStatus(message) }

  func close() {
    guard !finished else { return }
    finished = true; player.pause(); reset()
    if let timer = timer { player.removeTimeObserver(timer); self.timer = nil }
    observations.removeAll()
    notifications.forEach { NotificationCenter.default.removeObserver($0) }; notifications.removeAll()
    // Core Haptics requires non-optional handlers; detach playback callbacks
    // before stopping the engine so closing cannot trigger a restart.
    engine?.stoppedHandler = { _ in }
    engine?.resetHandler = {}
    engine?.stop(completionHandler:nil); engine = nil
    controller.player = nil
    let callback = onFinish; onFinish = nil
    callback?(failed ? statusLabel.text : nil)
  }
}
