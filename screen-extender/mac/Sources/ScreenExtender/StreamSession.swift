import Foundation
import Network
import ScreenCaptureKit
import VideoToolbox
import CoreMedia
import CVD

/// Creates a virtual display, captures it, encodes H.264 and streams it to the Pi.
final class StreamSession: NSObject, SCStreamOutput, SCStreamDelegate {
    var onStatus: ((String, Bool) -> Void)?
    private(set) var isRunning = false

    private let width = 1920
    private let height = 1080
    private let queue = DispatchQueue(label: "screenextender.session")

    private var virtualDisplay: CVDVirtualDisplay?
    private var browser: NWBrowser?
    private var connection: NWConnection?
    private var connReady = false
    private var stream: SCStream?
    private var encoder: VTCompressionSession?
    private var lastPixelBuffer: CVPixelBuffer?
    private var needKeyframe = true

    private let lock = NSLock()
    private var pendingBytes = 0

    // MARK: start / stop

    func start() {
        guard !isRunning else { return }

        if !CGPreflightScreenCaptureAccess() {
            _ = CGRequestScreenCaptureAccess()
            onStatus?("Allow Screen Recording in System Settings, then reopen the app", false)
            return
        }
        guard let vd = CVDVirtualDisplay.make(name: "Pi Screen", width: UInt(width), height: UInt(height), refreshRate: 60) else {
            onStatus?("Couldn't create the virtual display", false)
            return
        }
        virtualDisplay = vd
        isRunning = true
        setupEncoder()
        startBrowsing()
        let id = vd.displayID
        Task { await startCapture(displayID: id) }
        onStatus?("Looking for your Pi…", false)
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        browser?.cancel(); browser = nil
        connection?.cancel(); connection = nil
        connReady = false
        let s = stream; stream = nil
        Task { try? await s?.stopCapture() }
        if let e = encoder { VTCompressionSessionInvalidate(e); encoder = nil }
        lastPixelBuffer = nil
        virtualDisplay = nil          // releasing it removes the extra monitor
        onStatus?("Off", false)
    }

    // MARK: capture

    private func startCapture(displayID: CGDirectDisplayID) async {
        for _ in 0..<12 {
            guard isRunning else { return }
            if let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false),
               let display = content.displays.first(where: { $0.displayID == displayID }) {
                let filter = SCContentFilter(display: display, excludingWindows: [])
                let cfg = SCStreamConfiguration()
                cfg.width = width
                cfg.height = height
                cfg.minimumFrameInterval = CMTime(value: 1, timescale: 60)
                cfg.pixelFormat = kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
                cfg.queueDepth = 4
                cfg.showsCursor = true
                let s = SCStream(filter: filter, configuration: cfg, delegate: self)
                do {
                    try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
                    try await s.startCapture()
                    stream = s
                } catch {
                    onStatus?("Capture failed: \(error.localizedDescription)", false)
                }
                return
            }
            try? await Task.sleep(nanoseconds: 500_000_000)
        }
        onStatus?("Couldn't capture the virtual display", false)
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sb.isValid, let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        if let atts = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
           let raw = atts.first?[.status] as? Int,
           raw != SCFrameStatus.complete.rawValue {
            return   // idle/blank frame, nothing new to send
        }
        lastPixelBuffer = pb
        guard connReady else { return }
        encode(pb, pts: CMSampleBufferGetPresentationTimeStamp(sb))
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        onStatus?("Capture stopped: \(error.localizedDescription)", false)
    }

    // MARK: encode

    private func setupEncoder() {
        var session: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: nil, width: Int32(width), height: Int32(height),
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil, imageBufferAttributes: nil,
            compressedDataAllocator: nil, outputCallback: nil, refcon: nil,
            compressionSessionOut: &session)
        guard status == noErr, let s = session else { return }
        func set(_ key: CFString, _ value: CFTypeRef) { VTSessionSetProperty(s, key: key, value: value) }
        set(kVTCompressionPropertyKey_RealTime, kCFBooleanTrue)
        set(kVTCompressionPropertyKey_ProfileLevel, kVTProfileLevel_H264_Main_AutoLevel)
        set(kVTCompressionPropertyKey_AllowFrameReordering, kCFBooleanFalse)
        set(kVTCompressionPropertyKey_AverageBitRate, NSNumber(value: 12_000_000) as CFNumber)
        set(kVTCompressionPropertyKey_ExpectedFrameRate, NSNumber(value: 60) as CFNumber)
        set(kVTCompressionPropertyKey_MaxKeyFrameIntervalDuration, NSNumber(value: 2) as CFNumber)
        VTCompressionSessionPrepareToEncodeFrames(s)
        encoder = s
    }

    private func encode(_ pb: CVPixelBuffer, pts: CMTime, force: Bool = false) {
        guard let enc = encoder else { return }
        var props: CFDictionary?
        if force || needKeyframe {
            props = [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary
            needKeyframe = false
        }
        VTCompressionSessionEncodeFrame(
            enc, imageBuffer: pb, presentationTimeStamp: pts, duration: .invalid,
            frameProperties: props, infoFlagsOut: nil
        ) { [weak self] status, _, sample in
            guard status == noErr, let sample else { return }
            self?.queue.async { self?.send(sample) }
        }
    }

    // MARK: network

    private func startBrowsing() {
        let b = NWBrowser(for: .bonjour(type: "_macscreen._tcp", domain: nil), using: .tcp)
        b.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self, self.isRunning, self.connection == nil, let r = results.first else { return }
            self.connect(to: r.endpoint)
        }
        b.start(queue: queue)
        browser = b
    }

    private func retryConnect() {
        guard isRunning, connection == nil, let r = browser?.browseResults.first else { return }
        connect(to: r.endpoint)
    }

    private func connect(to endpoint: NWEndpoint) {
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 2
        tcp.keepaliveInterval = 2
        tcp.keepaliveCount = 3
        let c = NWConnection(to: endpoint, using: NWParameters(tls: nil, tcp: tcp))
        c.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.connReady = true
                self.needKeyframe = true
                self.onStatus?("Streaming to your Pi", true)
                if let pb = self.lastPixelBuffer {
                    self.encode(pb, pts: CMClockGetTime(CMClockGetHostTimeClock()), force: true)
                }
            case .waiting, .failed, .cancelled:
                self.connReady = false
                c.cancel()
                if self.connection === c { self.connection = nil }
                if self.isRunning {
                    self.onStatus?("Looking for your Pi…", false)
                    self.queue.asyncAfter(deadline: .now() + 2) { self.retryConnect() }
                }
            default:
                break
            }
        }
        connection = c
        c.start(queue: queue)
    }

    private func send(_ sample: CMSampleBuffer) {
        guard connReady, let conn = connection else { return }

        let atts = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]]
        let isKey = !((atts?.first?[kCMSampleAttachmentKey_NotSync] as? Bool) ?? false)

        lock.lock(); let backlog = pendingBytes; lock.unlock()
        if backlog > 1_500_000 && !isKey {      // Pi/network can't keep up: drop, resync on next keyframe
            needKeyframe = true
            return
        }

        let startCode: [UInt8] = [0, 0, 0, 1]
        var data = Data()

        if isKey, let fd = CMSampleBufferGetFormatDescription(sample) {
            for i in 0..<2 {   // SPS, PPS
                var ptr: UnsafePointer<UInt8>?
                var size = 0
                if CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
                    fd, parameterSetIndex: i, parameterSetPointerOut: &ptr, parameterSetSizeOut: &size,
                    parameterSetCountOut: nil, nalUnitHeaderLengthOut: nil) == noErr, let ptr {
                    data.append(contentsOf: startCode)
                    data.append(ptr, count: size)
                }
            }
        }

        guard let block = CMSampleBufferGetDataBuffer(sample) else { return }
        var length = 0
        var base: UnsafeMutablePointer<Int8>?
        guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil,
                                          totalLengthOut: &length, dataPointerOut: &base) == noErr,
              let base else { return }
        let raw = UnsafeRawPointer(base)
        var offset = 0
        while offset + 4 <= length {            // AVCC (length-prefixed) -> Annex B (start codes)
            var n: UInt32 = 0
            memcpy(&n, raw + offset, 4)
            let nalLen = Int(CFSwapInt32BigToHost(n))
            offset += 4
            guard nalLen > 0, offset + nalLen <= length else { break }
            data.append(contentsOf: startCode)
            data.append(Data(bytes: raw + offset, count: nalLen))
            offset += nalLen
        }

        let size = data.count
        lock.lock(); pendingBytes += size; lock.unlock()
        conn.send(content: data, completion: .contentProcessed { [weak self] _ in
            guard let self else { return }
            self.lock.lock(); self.pendingBytes -= size; self.lock.unlock()
        })
    }
}
