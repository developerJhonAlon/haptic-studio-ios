import ExpoModulesCore
import CoreHaptics
import AVKit

public final class HapticMovieModule: Module {
  private var session: HapticPlayback?
  private var previewEngine: CHHapticEngine?
  private var previewPlayer: CHHapticPatternPlayer?

  public func definition() -> ModuleDefinition {
    Name("HapticMovie")

    AsyncFunction("isSupported") { () -> Bool in CHHapticEngine.capabilitiesForHardware().supportsHaptics }

    AsyncFunction("playVideo") { (uri: String, json: String, enabled: Bool, promise: Promise) in
      do {
        guard self.session == nil else { throw MovieError.alreadyPlaying }
        guard let url = URL(string:uri), url.isFileURL, FileManager.default.fileExists(atPath:url.path) else { throw MovieError.invalidVideo }
        guard let presenter = self.appContext?.utilities?.currentViewController(), presenter.presentedViewController == nil else { throw MovieError.noPresenter }
        let project = try HapticProject.parse(json)
        self.stopPreview()
        let session = try HapticPlayback(url:url,project:project,enabled:enabled)
        self.session = session
        session.onFinish = { [weak self] error in
          self?.session = nil
          if let error = error { promise.reject("E_PLAYBACK",error) } else { promise.resolve(nil) }
        }
        presenter.present(session.controller,animated:true) { session.player.play() }
      } catch { promise.reject("E_PLAYBACK",error.localizedDescription) }
    }.runOnQueue(.main)

    AsyncFunction("preview") { (json: String) in
      guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { throw MovieError.unsupported }
      guard self.session == nil else { throw MovieError.alreadyPlaying }
      guard let data = json.data(using:.utf8), data.count<10000 else { throw MovieError.invalidProject }
      let e = try JSONDecoder().decode(HapticEffect.self,from:data)
      guard ["tap","heartbeat","rise","rumble","pulse"].contains(e.type),
        [e.duration,e.intensity,e.sharpness].allSatisfy({$0.isFinite}), e.duration>=0.05,
        (0...100).contains(e.intensity),(0...100).contains(e.sharpness) else { throw MovieError.invalidProject }
      self.stopPreview()
      guard e.intensity>0 else { return }
      let engine = try CHHapticEngine()
      engine.playsHapticsOnly = true
      try engine.start()
      self.previewEngine = engine
      let short = HapticEffect(id:e.id,type:e.type,start:0,duration:min(e.duration,3),intensity:e.intensity,sharpness:e.sharpness)
      let segment = HapticSegment(id:e.id,effect:short,start:0,end:short.duration)
      if let pattern = try segment.pattern(from:0) {
        self.previewPlayer = try engine.makePlayer(with:pattern)
        try self.previewPlayer?.start(atTime:CHHapticTimeImmediate)
      }
      DispatchQueue.main.asyncAfter(deadline:.now()+short.duration+0.1) { [weak self, weak engine] in
        guard let self = self, self.previewEngine === engine else { return }
        self.stopPreview()
      }
    }.runOnQueue(.main)

    OnDestroy { DispatchQueue.main.async { self.session?.close(); self.session = nil; self.stopPreview() } }
  }

  private func stopPreview() {
    try? previewPlayer?.stop(atTime:CHHapticTimeImmediate)
    previewPlayer = nil
    previewEngine?.stop(completionHandler:nil)
    previewEngine = nil
  }
}
