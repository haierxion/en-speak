import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var audioChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // 自定义原生音频通道（与 Android 端同名 enspeak/audio）：
    //   trimMp3   —— AVFoundation 解码 + 裁剪首尾静音 → WAV（对应 Android MediaCodec 版）
    //   audioMode —— 配置 AVAudioSession（record：录音并强制外放；playback：朗读不受静音拨片影响）
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "ENSpeakAudio") else { return }
    let channel = FlutterMethodChannel(name: "enspeak/audio", binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "trimMp3":
        guard let args = call.arguments as? [String: Any],
              let input = args["input"] as? String,
              let output = args["output"] as? String else {
          result(FlutterError(code: "args", message: "missing input/output", details: nil))
          return
        }
        let marginMs = (args["marginMs"] as? Int) ?? 30
        DispatchQueue.global(qos: .userInitiated).async {
          do {
            try AudioTrimmer.trimMp3ToWav(inputPath: input, outputPath: output, marginMs: marginMs)
            DispatchQueue.main.async { result(output) }
          } catch {
            DispatchQueue.main.async {
              result(FlutterError(code: "trim_failed", message: "\(error)", details: nil))
            }
          }
        }
      case "audioMode":
        let mode = (call.arguments as? String) ?? "playback"
        DispatchQueue.main.async {
          do {
            try AudioSessionConfig.apply(mode: mode)
            result(true)
          } catch {
            result(FlutterError(code: "audio_mode", message: "\(error)", details: nil))
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    audioChannel = channel
  }
}

// MARK: - 音频会话（iPhone 特有：静音拨片会让默认类别静音；录音时要强制外放而不是听筒）

enum AudioSessionConfig {
  static func apply(mode: String) throws {
    let session = AVAudioSession.sharedInstance()
    if mode == "record" {
      try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetooth])
      try session.setActive(true)
      try session.overrideOutputAudioPort(.speaker)
    } else {
      // .playback 类别：朗读不受 iPhone 侧面静音拨片影响
      try session.setCategory(.playback, mode: .spokenAudio, options: [])
      try session.setActive(true)
    }
  }
}

// MARK: - 首尾静音裁剪（对应 Android MainActivity.trimMp3ToWav / MediaCodec 版，阈值/余量保持一致）

enum AudioTrimError: Error { case noTrack, readerFailed }

enum AudioTrimmer {
  static let sampleRate = 24000

  static func trimMp3ToWav(inputPath: String, outputPath: String, marginMs: Int) throws {
    let url = URL(fileURLWithPath: inputPath)
    let asset = AVURLAsset(url: url)
    guard let track = asset.tracks(withMediaType: .audio).first else { throw AudioTrimError.noTrack }
    let reader = try AVAssetReader(asset: asset)
    let settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: sampleRate,
      AVNumberOfChannelsKey: 1,
      AVLinearPCMBitDepthKey: 16,
      AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsBigEndianKey: false,
      AVLinearPCMIsNonInterleaved: false,
    ]
    let output = AVAssetReaderTrackOutput(track: track, outputSettings: settings)
    reader.add(output)
    guard reader.startReading() else { throw reader.error ?? AudioTrimError.readerFailed }

    var pcm = Data()
    while let sampleBuffer = output.copyNextSampleBuffer() {
      guard let block = CMSampleBufferGetDataBuffer(sampleBuffer) else { continue }
      var length = 0
      var dataPointer: UnsafeMutablePointer<CChar>?
      let status = CMBlockBufferGetDataPointer(
        block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &dataPointer)
      if status == kCMBlockBufferNoErr, let pointer = dataPointer, length > 0 {
        pcm.append(UnsafeRawPointer(pointer).assumingMemoryBound(to: UInt8.self), count: length)
      }
      CMSampleBufferInvalidate(sampleBuffer)
    }
    if reader.status == .failed { throw reader.error ?? AudioTrimError.readerFailed }

    let totalFrames = pcm.count / 2
    if totalFrames == 0 { throw AudioTrimError.readerFailed }

    // 找首尾有声音的帧（阈值 260 ≈ -42dBFS，与 Android 版一致）
    let threshold = 260
    var first = -1
    var last = -1
    pcm.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
      for i in 0..<totalFrames {
        let lo = Int(raw[i * 2])
        let hi = Int(Int8(bitPattern: raw[i * 2 + 1]))
        let v = abs(lo | (hi << 8))
        if v > threshold {
          if first < 0 { first = i }
          last = i
        }
      }
    }
    if first < 0 {
      first = 0
      last = totalFrames - 1
    }
    let margin = sampleRate * marginMs / 1000
    let startFrame = max(0, first - margin)
    let endFrame = min(totalFrames - 1, last + margin)
    let body = pcm.subdata(in: (startFrame * 2)..<((endFrame + 1) * 2))

    var wav = Data()
    wav.append(contentsOf: Array("RIFF".utf8))
    appendLE32(&wav, UInt32(36 + body.count))
    wav.append(contentsOf: Array("WAVE".utf8))
    wav.append(contentsOf: Array("fmt ".utf8))
    appendLE32(&wav, 16)
    appendLE16(&wav, 1)                       // PCM
    appendLE16(&wav, 1)                       // mono
    appendLE32(&wav, UInt32(sampleRate))
    appendLE32(&wav, UInt32(sampleRate * 2))  // byte rate
    appendLE16(&wav, 2)                       // block align
    appendLE16(&wav, 16)                      // bits
    wav.append(contentsOf: Array("data".utf8))
    appendLE32(&wav, UInt32(body.count))
    wav.append(body)
    try wav.write(to: URL(fileURLWithPath: outputPath), options: .atomic)
  }

  private static func appendLE32(_ data: inout Data, _ value: UInt32) {
    var v = value.littleEndian
    withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
  }

  private static func appendLE16(_ data: inout Data, _ value: UInt16) {
    var v = value.littleEndian
    withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
  }
}
