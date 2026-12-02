import Flutter
import UIKit
import AVFoundation
import Accelerate
import FirebaseMessaging
import FirebaseCore

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    FirebaseApp.configure()
    
    // Request notification permissions
    UNUserNotificationCenter.current().delegate = self
    
    let authOptions: UNAuthorizationOptions = [.alert, .badge, .sound]
    UNUserNotificationCenter.current().requestAuthorization(
      options: authOptions,
      completionHandler: { _, _ in }
    )
    
    application.registerForRemoteNotifications()
    
    // Set Firebase Messaging delegate
    Messaging.messaging().delegate = self
    
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
  
  private let wrapVideo = WrapVideoEncoder()

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "WrapVideoEncoder") {
      let channel = FlutterMethodChannel(
        name: "sweatmark/wrap_video", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { [wrapVideo] call, result in
        wrapVideo.handle(call, result: result)
      }
    }
  }

  override func application(_ application: UIApplication,
                            didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    Messaging.messaging().apnsToken = deviceToken
    super.application(application, didRegisterForRemoteNotificationsWithDeviceToken: deviceToken)
  }
}

extension AppDelegate: MessagingDelegate {
  func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
    let dataDict: [String: String] = ["token": fcmToken ?? ""]
    NotificationCenter.default.post(
      name: Notification.Name("FCMToken"),
      object: nil,
      userInfo: dataDict
    )
  }
}

/// Turns the monthly wrap film's frames into an H.264 MP4. Frames arrive
/// from Flutter as premultiplied RGBA and are written as BGRA.
final class WrapVideoEncoder {
  private var writer: AVAssetWriter?
  private var input: AVAssetWriterInput?
  private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
  private var url: URL?
  private var last: CVPixelBuffer?
  private var width = 0
  private var height = 0
  private var fps: Int32 = 30
  private let queue = DispatchQueue(label: "sweatmark.wrap-video")

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    queue.async {
      do {
        switch call.method {
        case "start":
          try self.start(args)
          DispatchQueue.main.async { result(nil) }
        case "frame":
          try self.frame(args)
          DispatchQueue.main.async { result(nil) }
        case "repeat":
          try self.repeatLast(args)
          DispatchQueue.main.async { result(nil) }
        case "finish":
          self.finish { path, error in
            DispatchQueue.main.async {
              if let path = path { result(path) } else {
                result(FlutterError(code: "finish", message: error, details: nil))
              }
            }
          }
        case "cancel":
          self.cancel()
          DispatchQueue.main.async { result(nil) }
        default:
          DispatchQueue.main.async { result(FlutterMethodNotImplemented) }
        }
      } catch {
        self.cancel()
        DispatchQueue.main.async {
          result(FlutterError(code: call.method, message: "\(error)", details: nil))
        }
      }
    }
  }

  private struct Failure: Error, CustomStringConvertible {
    let description: String
  }

  private func start(_ args: [String: Any]) throws {
    cancel()
    guard let path = args["path"] as? String,
          let width = args["width"] as? Int, let height = args["height"] as? Int,
          let fps = args["fps"] as? Int else { throw Failure(description: "bad arguments") }
    let url = URL(fileURLWithPath: path)
    try? FileManager.default.removeItem(at: url)
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: width,
      AVVideoHeightKey: height,
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: 6_000_000,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        AVVideoExpectedSourceFrameRateKey: fps,
      ],
    ])
    input.expectsMediaDataInRealTime = false
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
      ])
    guard writer.canAdd(input) else { throw Failure(description: "cannot add video input") }
    writer.add(input)
    guard writer.startWriting() else {
      throw Failure(description: writer.error?.localizedDescription ?? "cannot start")
    }
    writer.startSession(atSourceTime: .zero)
    self.writer = writer
    self.input = input
    self.adaptor = adaptor
    self.url = url
    self.width = width
    self.height = height
    self.fps = Int32(fps)
  }

  private func frame(_ args: [String: Any]) throws {
    guard let input = input, let adaptor = adaptor, let writer = writer else {
      throw Failure(description: "not started")
    }
    guard let data = (args["bytes"] as? FlutterStandardTypedData)?.data,
          let index = args["index"] as? Int,
          data.count == width * height * 4 else {
      throw Failure(description: "bad frame")
    }
    var waited = 0
    while !input.isReadyForMoreMediaData {
      if writer.status == .failed || waited > 5000 {
        throw Failure(description: writer.error?.localizedDescription ?? "encoder stalled")
      }
      usleep(1000)
      waited += 1
    }
    guard let pool = adaptor.pixelBufferPool else { throw Failure(description: "no buffer pool") }
    var buffer: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
    guard let pixels = buffer else { throw Failure(description: "no pixel buffer") }
    CVPixelBufferLockBaseAddress(pixels, [])
    defer { CVPixelBufferUnlockBaseAddress(pixels, []) }
    var source = data
    let permuted: vImage_Error = source.withUnsafeMutableBytes { raw in
      var src = vImage_Buffer(
        data: raw.baseAddress, height: vImagePixelCount(height),
        width: vImagePixelCount(width), rowBytes: width * 4)
      var dst = vImage_Buffer(
        data: CVPixelBufferGetBaseAddress(pixels), height: vImagePixelCount(height),
        width: vImagePixelCount(width), rowBytes: CVPixelBufferGetBytesPerRow(pixels))
      // RGBA -> BGRA
      let map: [UInt8] = [2, 1, 0, 3]
      return vImagePermuteChannels_ARGB8888(&src, &dst, map, vImage_Flags(kvImageNoFlags))
    }
    guard permuted == kvImageNoError else { throw Failure(description: "pixel copy failed") }
    try append(pixels, at: index)
    last = pixels
  }

  private func append(_ pixels: CVPixelBuffer, at index: Int) throws {
    guard let input = input, let adaptor = adaptor, let writer = writer else {
      throw Failure(description: "not started")
    }
    var waited = 0
    while !input.isReadyForMoreMediaData {
      if writer.status == .failed || waited > 5000 {
        throw Failure(description: writer.error?.localizedDescription ?? "encoder stalled")
      }
      usleep(1000)
      waited += 1
    }
    let time = CMTime(value: CMTimeValue(index), timescale: fps)
    guard adaptor.append(pixels, withPresentationTime: time) else {
      throw Failure(description: writer.error?.localizedDescription ?? "append failed")
    }
  }

  /// Shows the last frame again for a run of frames where nothing moves.
  private func repeatLast(_ args: [String: Any]) throws {
    guard let pixels = last, let from = args["from"] as? Int,
          let count = args["count"] as? Int else {
      throw Failure(description: "nothing to repeat")
    }
    for i in 0..<max(0, count) {
      try append(pixels, at: from + i)
    }
  }

  private func finish(_ done: @escaping (String?, String?) -> Void) {
    guard let writer = writer, let input = input, let url = url else {
      done(nil, "not started")
      return
    }
    input.markAsFinished()
    writer.finishWriting {
      if writer.status == .completed {
        done(url.path, nil)
      } else {
        done(nil, writer.error?.localizedDescription ?? "could not finish")
      }
    }
    self.writer = nil
    self.input = nil
    self.adaptor = nil
    self.last = nil
  }

  private func cancel() {
    if let writer = writer, writer.status == .writing { writer.cancelWriting() }
    if let url = url, writer != nil { try? FileManager.default.removeItem(at: url) }
    writer = nil
    input = nil
    adaptor = nil
    last = nil
  }
}
