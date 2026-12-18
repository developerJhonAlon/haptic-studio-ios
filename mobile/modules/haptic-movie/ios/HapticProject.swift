import Foundation
import CoreHaptics

struct HapticEffect: Decodable {
  let id: String
  let type: String
  let start: Double
  let duration: Double
  let intensity: Double
  let sharpness: Double
}

struct HapticProject: Decodable {
  struct Video: Decodable { let name: String; let duration: Double }
  let format: String
  let version: Int
  let name: String
  let video: Video
  let effects: [HapticEffect]

  static func parse(_ json: String) throws -> HapticProject {
    guard let data = json.data(using: .utf8), data.count <= 5_000_000 else { throw MovieError.invalidProject }
    let project = try JSONDecoder().decode(HapticProject.self, from: data)
    guard project.format == "haptic-studio", project.version == 1,
      project.video.duration.isFinite, project.video.duration > 0,
      project.video.duration <= 86400, project.effects.count <= 10000 else { throw MovieError.invalidProject }
    var ids = Set<String>()
    var segmentCount = 0
    for e in project.effects {
      guard ids.insert(e.id).inserted, ["tap", "heartbeat", "rise", "rumble", "pulse"].contains(e.type),
        [e.start,e.duration,e.intensity,e.sharpness].allSatisfy({$0.isFinite}),
        e.start >= 0, e.duration >= 0.05, e.start+e.duration <= project.video.duration+0.01,
        (0...100).contains(e.intensity), (0...100).contains(e.sharpness) else { throw MovieError.invalidProject }
      segmentCount += e.type == "tap" || e.type == "heartbeat" ? 1 : Int(ceil(e.duration/10))
      guard segmentCount <= 200000 else { throw MovieError.invalidProject }
    }
    return project
  }
}

enum MovieError: LocalizedError {
  case invalidProject, invalidVideo, noPresenter, unsupported, alreadyPlaying
  var errorDescription: String? {
    switch self {
    case .invalidProject: return "El proyecto háptico no es válido."
    case .invalidVideo: return "No se pudo abrir el video local. Usa el mismo MP4/H.264 del editor."
    case .noPresenter: return "No hay una ventana disponible para abrir el reproductor."
    case .unsupported: return "Core Haptics no está disponible en este dispositivo."
    case .alreadyPlaying: return "Cierra la reproducción actual antes de iniciar otra."
    }
  }
}

struct HapticSegment {
  let id: String
  let effect: HapticEffect
  let start: Double
  let end: Double

  static func split(_ effects: [HapticEffect]) -> [HapticSegment] {
    effects.flatMap { effect -> [HapticSegment] in
      if effect.intensity == 0 { return [] }
      // Core Haptics continuous events have a limited duration. Long editor effects
      // are rendered in small pieces without creating an entire film-long pattern.
      let end = effect.start + effect.duration
      let count = effect.type == "tap" || effect.type == "heartbeat" ? 1 : Int(ceil(effect.duration / 10))
      return (0..<count).map { i in
        let start = effect.start + Double(i)*10
        return HapticSegment(id:"\(effect.id):\(i)",effect:effect,start:start,end:count == 1 ? end : min(start+10,end))
      }
    }.sorted { $0.start < $1.start }
  }

  func pattern(from offset: Double) throws -> CHHapticPattern? {
    let e = effect
    let begin = max(start,offset)
    guard begin < end else { return nil }
    let strength = Float(e.intensity / 100)
    let sharp = Float(e.sharpness / 100)
    var events: [CHHapticEvent] = []
    var curves: [CHHapticParameterCurve] = []
    func tap(_ time: Double, _ gain: Float = 1) {
      guard time >= begin-0.05, time < end else { return }
      events.append(CHHapticEvent(eventType:.hapticTransient,parameters:[
        CHHapticEventParameter(parameterID:.hapticIntensity,value:strength*gain),
        CHHapticEventParameter(parameterID:.hapticSharpness,value:sharp)
      ],relativeTime:max(0,time-begin)))
    }
    switch e.type {
    case "tap": tap(e.start)
    case "heartbeat":
      tap(e.start)
      tap(e.start+min(0.18,e.duration*0.5),0.7)
    case "pulse":
      var i = max(0,Int(ceil((begin-e.start-0.002)/0.25)))
      while e.start+Double(i)*0.25 < end { tap(e.start+Double(i)*0.25); i += 1 }
    default:
      events.append(CHHapticEvent(eventType:.hapticContinuous,parameters:[
        CHHapticEventParameter(parameterID:.hapticIntensity,value:strength),
        CHHapticEventParameter(parameterID:.hapticSharpness,value:sharp)
      ],relativeTime:0,duration:end-begin))
      if e.type == "rise" {
        curves = [CHHapticParameterCurve(parameterID:.hapticIntensityControl,controlPoints:[
          .init(relativeTime:0,value:Float(max(0.05,(begin-e.start)/e.duration))),
          .init(relativeTime:end-begin,value:Float(min(1,(end-e.start)/e.duration)))
        ],relativeTime:0)]
      }
    }
    if events.isEmpty { return nil }
    return try CHHapticPattern(events:events,parameterCurves:curves)
  }
}
