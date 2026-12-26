#!/usr/bin/env swift
// Native macOS VideoToolbox MV-HEVC + Apple Projected Media Profile (APMP) VR180 / VR360 Encoder
// Converts a Side-by-Side (SBS) VR180 or Over-Under (OU, Top=Left, Bottom=Right) VR360 .mov/.mp4
// into a native Apple Vision Pro MV-HEVC .mov (HalfEquirectangular 180° or Equirectangular 360° + 63mm IPD + audio).
//
// Usage:
//   swift scripts/encode-vr180-mvhevc.swift <input.mov> <output.mov> [bitrateMbps] [eyeWidth] [eyeHeight] [mode: vr180|vr360]

import AVFoundation
import CoreImage
import CoreMedia
import CoreVideo
import Foundation
import VideoToolbox

var mvhevcLockFd: Int32 = -1

func releaseMvhevcLock() {
  if mvhevcLockFd >= 0 {
    _ = flock(mvhevcLockFd, LOCK_UN)
    _ = close(mvhevcLockFd)
    mvhevcLockFd = -1
  }
}

func fail(_ msg: String) -> Never {
  fputs("Error: \(msg)\n", stderr)
  releaseMvhevcLock()
  exit(1)
}

var positionalArgs: [String] = []
var forceExactFramePts = false
var lockTimeoutSec: Double = Double(ProcessInfo.processInfo.environment["LAGOPUS_MVHEVC_LOCK_TIMEOUT"] ?? "") ?? 900.0

var argIdx = 1
while argIdx < CommandLine.arguments.count {
  let a = CommandLine.arguments[argIdx]
  if a == "--exact-frame-pts" {
    forceExactFramePts = true
  } else if a == "--lock-timeout", argIdx + 1 < CommandLine.arguments.count {
    argIdx += 1
    if let v = Double(CommandLine.arguments[argIdx]), v > 0 {
      lockTimeoutSec = v
    }
  } else {
    positionalArgs.append(a)
  }
  argIdx += 1
}

if positionalArgs.count < 2 {
  print("Usage: swift scripts/encode-vr180-mvhevc.swift [--exact-frame-pts] [--lock-timeout <sec>] <input.mov> <output.mov> [bitrateMbps] [eyeWidth] [eyeHeight] [vr180|vr360|spatial]")
  exit(1)
}

let inputURL = URL(fileURLWithPath: positionalArgs[0])
let outputURL = URL(fileURLWithPath: positionalArgs[1])
let bitrateMbps = positionalArgs.count >= 3 ? (Double(positionalArgs[2]) ?? 90.0) : 90.0
let overrideEyeW = positionalArgs.count >= 4 ? (Int(positionalArgs[3]) ?? 0) : 0
let overrideEyeH = positionalArgs.count >= 5 ? (Int(positionalArgs[4]) ?? 0) : 0
let vrMode = (positionalArgs.count >= 6 ? positionalArgs[5].lowercased() : "vr180")
let isVr360 = (vrMode == "vr360")
let isSpatial = (vrMode == "spatial")

// Serialize Apple VideoToolbox hardware Multiview HEVC (MV-HEVC) sessions across parallel CLI jobs
// using a per-user trusted temp lock with explicit error checking and bounded timeout!
let lockPath = URL(fileURLWithPath: NSTemporaryDirectory())
  .appendingPathComponent("lagopus-mvhevc-vt-\(getuid()).lock")
  .path
mvhevcLockFd = open(lockPath, O_CREAT | O_RDWR, 0o600)
if mvhevcLockFd < 0 {
  fail("Failed to open MV-HEVC hardware lock file at \(lockPath) (errno=\(errno))")
}
let lockDeadline = Date().addingTimeInterval(lockTimeoutSec)
var loggedWait = false
while true {
  if flock(mvhevcLockFd, LOCK_EX | LOCK_NB) == 0 {
    break
  }
  let err = errno
  if err != EWOULDBLOCK && err != EINTR {
    fail("Failed to acquire MV-HEVC hardware lock at \(lockPath) (errno=\(err))")
  }
  if Date() >= lockDeadline {
    fail("Timed out waiting \(Int(lockTimeoutSec))s for MV-HEVC hardware lock at \(lockPath)")
  }
  if !loggedWait {
    fputs("Waiting for active MV-HEVC VideoToolbox hardware session lock (\(lockPath))...\n", stderr)
    loggedWait = true
  }
  usleep(100_000)
}

if FileManager.default.fileExists(atPath: outputURL.path) {
  try? FileManager.default.removeItem(at: outputURL)
}

let sema = DispatchSemaphore(value: 0)
var exitCode: Int32 = 0

Task {
  do {
    let asset = AVURLAsset(url: inputURL)
    let videoTracks = try await asset.loadTracks(withMediaType: .video)
    guard let videoTrack = videoTracks.first else {
      fail("No video track found in \(inputURL.path)")
    }
    let audioTracks = try await asset.loadTracks(withMediaType: .audio)
    let naturalSize = try await videoTrack.load(.naturalSize)
    let nominalFps = try await videoTrack.load(.nominalFrameRate)

    let srcW = Int(naturalSize.width.rounded())
    let srcH = Int(naturalSize.height.rounded())
    let rawEyeW = isVr360 ? max(64, srcW & ~1) : max(64, (srcW / 2) & ~1)
    let rawEyeH = isVr360 ? max(64, (srcH / 2) & ~1) : max(64, srcH & ~1)
    let outEyeW = overrideEyeW > 0 ? (overrideEyeW & ~1) : rawEyeW
    let outEyeH = overrideEyeH > 0 ? (overrideEyeH & ~1) : rawEyeH
    let fps = nominalFps > 1 ? Double(nominalFps) : 60.0

    let layoutLabel = isVr360 ? "VR360 Over-Under" : (isSpatial ? "Spatial Video SBS" : "VR180 SBS")
    print("Input \(layoutLabel): \(srcW)x\(srcH) @ \(String(format: "%.2f", fps))fps -> MV-HEVC per-eye: \(outEyeW)x\(outEyeH) @ \(Int(bitrateMbps)) Mbps")

    let reader = try AVAssetReader(asset: asset)
    let videoReaderOutput = AVAssetReaderTrackOutput(
      track: videoTrack,
      outputSettings: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
      ]
    )
    videoReaderOutput.alwaysCopiesSampleData = false
    guard reader.canAdd(videoReaderOutput) else { fail("Cannot add video reader output") }
    reader.add(videoReaderOutput)

    var audioReaderOutput: AVAssetReaderTrackOutput? = nil
    if let aTrack = audioTracks.first {
      let aOut = AVAssetReaderTrackOutput(
        track: aTrack,
        outputSettings: [
          AVFormatIDKey: kAudioFormatLinearPCM,
          AVLinearPCMBitDepthKey: 16,
          AVLinearPCMIsFloatKey: false,
          AVLinearPCMIsBigEndianKey: false,
          AVLinearPCMIsNonInterleaved: false,
          AVSampleRateKey: 48000,
          AVNumberOfChannelsKey: 2,
        ]
      )
      if reader.canAdd(aOut) {
        reader.add(aOut)
        audioReaderOutput = aOut
      }
    }

    let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)

    // Configure Apple Vision Pro native MV-HEVC + APMP Half-Equirectangular VR180 properties
    // Use a 5.0-second GOP (300 frames @ 60fps) + exact rational CMTime to eliminate 1s-2s IDR decode spikes!
    let fpsInt = max(1, Int(fps.rounded()))
    var compressionProps: [String: Any] = [
      AVVideoAverageBitRateKey: Int(bitrateMbps * 1_000_000.0),
      AVVideoExpectedSourceFrameRateKey: fps,
      AVVideoMaxKeyFrameIntervalKey: fpsInt * 5,
      AVVideoMaxKeyFrameIntervalDurationKey: 5.0,
      AVVideoProfileLevelKey: kVTProfileLevel_HEVC_Main_AutoLevel as String,
      kVTCompressionPropertyKey_MVHEVCVideoLayerIDs as String: [0, 1],
      kVTCompressionPropertyKey_MVHEVCViewIDs as String: [0, 1],
      kVTCompressionPropertyKey_MVHEVCLeftAndRightViewIDs as String: [0, 1],
      kVTCompressionPropertyKey_HasLeftStereoEyeView as String: true,
      kVTCompressionPropertyKey_HasRightStereoEyeView as String: true,
      kVTCompressionPropertyKey_HeroEye as String: kCMFormatDescriptionHeroEye_Left as String,
      kVTCompressionPropertyKey_HorizontalFieldOfView as String: isSpatial ? 63_400 : (isVr360 ? 360_000 : 180_000), // 63.4°, 360°, or 180°
      kVTCompressionPropertyKey_StereoCameraBaseline as String: 63_000,   // 63.000 mm IPD
      kVTCompressionPropertyKey_HorizontalDisparityAdjustment as String: 0,
    ]
    if !isSpatial {
      if #available(macOS 26.0, *) {
        compressionProps[kVTCompressionPropertyKey_ProjectionKind as String] =
          (isVr360
            ? kCMFormatDescriptionProjectionKind_Equirectangular
            : kCMFormatDescriptionProjectionKind_HalfEquirectangular) as String
      }
    }

    let videoWriterInput = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.hevc,
        AVVideoWidthKey: outEyeW,
        AVVideoHeightKey: outEyeH,
        AVVideoCompressionPropertiesKey: compressionProps,
      ]
    )
    videoWriterInput.expectsMediaDataInRealTime = false

    let sourceBufAttrs: [String: Any] = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: outEyeW,
      kCVPixelBufferHeightKey as String: outEyeH,
      kCVPixelBufferIOSurfacePropertiesKey as String: [:],
    ]
    let adaptor = AVAssetWriterInputTaggedPixelBufferGroupAdaptor(
      assetWriterInput: videoWriterInput,
      sourcePixelBufferAttributes: sourceBufAttrs
    )
    guard writer.canAdd(videoWriterInput) else { fail("Cannot add MV-HEVC video writer input") }
    writer.add(videoWriterInput)

    var audioWriterInput: AVAssetWriterInput? = nil
    if audioReaderOutput != nil {
      let aIn = AVAssetWriterInput(
        mediaType: .audio,
        outputSettings: [
          AVFormatIDKey: kAudioFormatMPEG4AAC,
          AVEncoderBitRateKey: 192_000,
          AVSampleRateKey: 48000,
          AVNumberOfChannelsKey: 2,
        ]
      )
      aIn.expectsMediaDataInRealTime = false
      if writer.canAdd(aIn) {
        writer.add(aIn)
        audioWriterInput = aIn
      }
    }

    guard reader.startReading() else {
      fail("AVAssetReader failed to start: \(reader.error?.localizedDescription ?? "unknown")")
    }
    guard writer.startWriting() else {
      fail("AVAssetWriter failed to start: \(writer.error?.localizedDescription ?? "unknown")")
    }
    writer.startSession(atSourceTime: .zero)

    let ciContext = CIContext(options: [.useSoftwareRenderer: false, .cacheIntermediates: false])
    let colorSpace = CGColorSpaceCreateDeviceRGB()

    // Create reusable CVPixelBufferPool for per-eye crops
    var poolOut: CVPixelBufferPool?
    let poolAttrs: [String: Any] = [
      kCVPixelBufferPoolMinimumBufferCountKey as String: 6
    ]
    let pbAttrs: [String: Any] = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: outEyeW,
      kCVPixelBufferHeightKey as String: outEyeH,
      kCVPixelBufferIOSurfacePropertiesKey as String: [:],
    ]
    CVPixelBufferPoolCreate(nil, poolAttrs as CFDictionary, pbAttrs as CFDictionary, &poolOut)
    guard let pool = poolOut else { fail("Failed to create CVPixelBufferPool") }

    // CoreImage origin (0,0) is bottom-left:
    // - VR180 SBS: Left = [0..rawEyeW], Right = [rawEyeW..2*rawEyeW]
    // - VR360 OU (Visual Top = Left, Visual Bottom = Right): Left = y:[rawEyeH..2*rawEyeH], Right = y:[0..rawEyeH]
    let leftRect = isVr360
      ? CGRect(x: 0, y: rawEyeH, width: rawEyeW, height: rawEyeH)
      : CGRect(x: 0, y: 0, width: rawEyeW, height: rawEyeH)
    let rightRect = isVr360
      ? CGRect(x: 0, y: 0, width: rawEyeW, height: rawEyeH)
      : CGRect(x: rawEyeW, y: 0, width: rawEyeW, height: rawEyeH)
    let scaleX = CGFloat(outEyeW) / CGFloat(rawEyeW)
    let scaleY = CGFloat(outEyeH) / CGFloat(rawEyeH)
    let needsScale = (outEyeW != rawEyeW || outEyeH != rawEyeH)

    var frameCount = 0
    var lastVideoEndPts = CMTime.zero
    var videoDone = false
    var pendingAudio: CMSampleBuffer? = audioReaderOutput?.copyNextSampleBuffer()
    var audioDone = (audioReaderOutput == nil || audioWriterInput == nil)
    var audioMarkedFinished = false

    // Feed audio whenever AVAssetWriter's audioWriterInput requests media data (never throttle to outPts + 0.5s,
    // which starves AVAssetWriter's muxer when VideoToolbox holds 30-45 MV-HEVC lookahead frames!).
    func pumpReadyAudio() {
      guard !audioDone, let aOut = audioReaderOutput, let aIn = audioWriterInput else { return }
      while aIn.isReadyForMoreMediaData {
        if writer.status != .writing {
          fail("AVAssetWriter failed during audio pump: \(writer.error?.localizedDescription ?? "status=\(writer.status.rawValue)")")
        }
        guard let aSample = pendingAudio else {
          audioDone = true
          if !audioMarkedFinished {
            aIn.markAsFinished()
            audioMarkedFinished = true
          }
          return
        }
        let shouldStop: Bool = autoreleasepool {
          let aPts = CMSampleBufferGetPresentationTimeStamp(aSample)
          if aPts < .zero {
            pendingAudio = aOut.copyNextSampleBuffer()
            return false
          }
          if videoDone && lastVideoEndPts > .zero && aPts >= lastVideoEndPts {
            pendingAudio = nil
            audioDone = true
            return true
          }
          _ = aIn.append(aSample)
          pendingAudio = aOut.copyNextSampleBuffer()
          return false
        }
        if shouldStop {
          if !audioMarkedFinished {
            aIn.markAsFinished()
            audioMarkedFinished = true
          }
          return
        }
      }
    }

    let isExactIntegerCfr = forceExactFramePts && abs(Double(nominalFps) - Double(fpsInt)) < 0.05
    let frameStepPts = CMTime(value: 1, timescale: Int32(fpsInt))
    let fallbackDur = CMTime(seconds: 1.0 / max(1.0, Double(nominalFps > 0 ? nominalFps : Float(fpsInt))), preferredTimescale: 60000)
    var lastOutPts: CMTime? = nil
    let bounds = CGRect(x: 0, y: 0, width: outEyeW, height: outEyeH)

    while !videoDone {
      // Wait for videoWriterInput BEFORE pulling the next 66MB decoded CVPixelBuffer, while freely servicing audioWriterInput!
      while !videoWriterInput.isReadyForMoreMediaData {
        if writer.status != .writing {
          fail("AVAssetWriter failed while waiting for video input: \(writer.error?.localizedDescription ?? "status=\(writer.status.rawValue)")")
        }
        pumpReadyAudio()
        try await Task.sleep(nanoseconds: 2_000_000)
      }

      pumpReadyAudio()

      // Drain every per-frame CMSampleBuffer, IOSurface, and CoreImage texture immediately via autoreleasepool!
      autoreleasepool {
        guard let sampleBuf = videoReaderOutput.copyNextSampleBuffer() else {
          videoDone = true
          return
        }
        guard let srcPix = CMSampleBufferGetImageBuffer(sampleBuf) else { return }

        let outPts: CMTime
        let endPts: CMTime
        if isExactIntegerCfr {
          outPts = CMTime(value: Int64(frameCount), timescale: Int32(fpsInt))
          endPts = CMTimeAdd(outPts, frameStepPts)
        } else {
          let srcPts = CMSampleBufferGetPresentationTimeStamp(sampleBuf)
          if let prev = lastOutPts, srcPts <= prev {
            outPts = CMTimeAdd(prev, CMTime(value: 1, timescale: 60000))
          } else {
            outPts = srcPts.isNumeric && srcPts >= .zero ? srcPts : (lastOutPts.map { CMTimeAdd($0, fallbackDur) } ?? .zero)
          }
          let srcDur = CMSampleBufferGetDuration(sampleBuf)
          endPts = (srcDur.isNumeric && srcDur > .zero) ? CMTimeAdd(outPts, srcDur) : CMTimeAdd(outPts, fallbackDur)
        }
        lastOutPts = outPts
        if endPts > lastVideoEndPts { lastVideoEndPts = endPts }

        var leftBufOpt: CVPixelBuffer?
        var rightBufOpt: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &leftBufOpt)
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &rightBufOpt)
        guard let leftBuf = leftBufOpt, let rightBuf = rightBufOpt else {
          fail("Failed to allocate eye pixel buffers")
        }

        let fullImg = CIImage(cvPixelBuffer: srcPix)
        var leftImg = fullImg.cropped(to: leftRect)
        var rightImg = fullImg.cropped(to: rightRect)
        if isVr360 {
          leftImg = leftImg.transformed(by: CGAffineTransform(translationX: 0, y: CGFloat(-rawEyeH)))
        } else {
          rightImg = rightImg.transformed(by: CGAffineTransform(translationX: CGFloat(-rawEyeW), y: 0))
        }
        if needsScale {
          let sc = CGAffineTransform(scaleX: scaleX, y: scaleY)
          leftImg = leftImg.transformed(by: sc)
          rightImg = rightImg.transformed(by: sc)
        }

        ciContext.render(leftImg, to: leftBuf, bounds: bounds, colorSpace: colorSpace)
        ciContext.render(rightImg, to: rightBuf, bounds: bounds, colorSpace: colorSpace)

        let leftTagged = CMTaggedBuffer(
          tags: [.stereoView(.leftEye), .videoLayerID(0)],
          pixelBuffer: leftBuf
        )
        let rightTagged = CMTaggedBuffer(
          tags: [.stereoView(.rightEye), .videoLayerID(1)],
          pixelBuffer: rightBuf
        )
        if !adaptor.appendTaggedBuffers([leftTagged, rightTagged], withPresentationTime: outPts) {
          fail("Failed to append MV-HEVC frame #\(frameCount): \(writer.error?.localizedDescription ?? "unknown")")
        }
        frameCount += 1
      }
      if frameCount > 0 && (frameCount % 120) == 0 {
        ciContext.clearCaches()
      }
    }
    videoWriterInput.markAsFinished()

    // Drain any remaining audio cleanly trimmed to the video track's end timestamp
    if let aIn = audioWriterInput {
      while !audioDone {
        if writer.status != .writing {
          fail("AVAssetWriter failed while draining audio: \(writer.error?.localizedDescription ?? "status=\(writer.status.rawValue)")")
        }
        if aIn.isReadyForMoreMediaData {
          pumpReadyAudio()
        } else {
          try await Task.sleep(nanoseconds: 2_000_000)
        }
      }
      if !audioMarkedFinished {
        aIn.markAsFinished()
        audioMarkedFinished = true
      }
    }

    if lastVideoEndPts > .zero {
      writer.endSession(atSourceTime: lastVideoEndPts)
    }

    await writer.finishWriting()
    if writer.status != .completed {
      fail("AVAssetWriter did not complete: \(writer.error?.localizedDescription ?? "unknown")")
    }
    let modeTag = isVr360 ? "VR360" : (isSpatial ? "Spatial Video" : "VR180")
    print("✓ Encoded native Apple Vision Pro \(modeTag) MV-HEVC (\(frameCount) frames): \(outputURL.path)")
  } catch {
    fputs("Error: \(error)\n", stderr)
    exitCode = 1
  }
  sema.signal()
}

sema.wait()
releaseMvhevcLock()
exit(exitCode)
