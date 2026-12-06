import CoreAudio
import os
import OSLog
import SwiftUI

/// Meters only the player process. The tap leaves the original output unmuted
/// and keeps only band-energy measurements, never the audio buffer.
private final class PlayerLevelTap {
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var callback: AudioDeviceIOProcID?
    private let meter = OSAllocatedUnfairLock<RhythmBands?>(initialState: nil)

    init?(pid: pid_t) {
        var pid = pid
        var process = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                         UInt32(MemoryLayout<pid_t>.size), &pid, &size, &process) == noErr,
              process != kAudioObjectUnknown else { return nil }

        let description = CATapDescription(monoMixdownOfProcesses: [process])
        description.isPrivate = true
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return nil }

        // A mono mixdown is Float32 on supported systems. Validate before
        // interpreting the callback's memory as floats.
        address.mSelector = kAudioTapPropertyFormat
        var format = AudioStreamBasicDescription()
        size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        guard AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format) == noErr,
              format.mFormatID == kAudioFormatLinearPCM,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mBitsPerChannel == 32, format.mSampleRate > 0 else {
            stop()
            return nil
        }

        let properties: [String: Any] = [
            kAudioAggregateDeviceNameKey: "MacDynamicIsland Music Meter",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [
                [kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]
            ]
        ]
        guard AudioHardwareCreateAggregateDevice(properties as CFDictionary, &device) == noErr else {
            stop()
            return nil
        }

        let meter = self.meter
        meter.withLock { $0 = RhythmBands(sampleRate: format.mSampleRate) }
        let status = AudioDeviceCreateIOProcIDWithBlock(&callback, device, nil) { _, input, _, _, _ in
            for buffer in UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input)) {
                guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
                let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
                meter.withLock { bands in
                    for index in 0..<count { bands?.append(data[index]) }
                }
            }
        }
        guard status == noErr, let callback, AudioDeviceStart(device, callback) == noErr else {
            stop()
            return nil
        }
    }

    func readLevels() -> [Float] {
        meter.withLock { $0?.read() ?? [] }
    }

    deinit { stop() }

    private func stop() {
        if let callback {
            AudioDeviceStop(device, callback)
            AudioDeviceDestroyIOProcID(device, callback)
            self.callback = nil
        }
        if device != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(device)
            device = kAudioObjectUnknown
        }
        if tap != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tap)
            tap = kAudioObjectUnknown
        }
    }
}

struct NetEaseRhythm: View {
    static let preference = "island.neteaseRhythm"

    let pid: pid_t
    let playing: Bool
    let colors: CompactEqualizerMotion.BarColors
    @State private var envelope = RhythmEnvelope()
    private static let log = Logger(subsystem: "org.macdynamicisland.app", category: "Rhythm")

    var body: some View {
        HStack(spacing: CompactIslandLayout.equalizerBarSpacing) {
            ForEach(0..<CompactIslandLayout.equalizerBarCount, id: \.self) { index in
                Capsule()
                    .fill(LinearGradient(colors: [Color(nsColor: colors.top), Color(nsColor: colors.bottom)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: CompactIslandLayout.equalizerBarWidth, height: playing ? 3 + 15 * envelope.levels[index] : 3)
            }
        }
        .frame(width: CompactIslandLayout.equalizerSide, height: CompactIslandLayout.equalizerSide)
        .task(id: pid) {
            envelope = RhythmEnvelope()
            guard let tap = PlayerLevelTap(pid: pid) else {
                Self.log.notice("Could not start the NetEase audio meter")
                return
            }
            var reportedSignal = false
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(40)) } catch { return }
                let energy = tap.readLevels()
                guard energy.count == RhythmBands.count else { continue }
                if !reportedSignal && energy.contains(where: { $0 > 0.003 }) {
                    reportedSignal = true
                    Self.log.notice("Received non-silent NetEase audio; driving six rhythm bands")
                }
                withAnimation(.linear(duration: 0.04)) { envelope.update(energy) }
            }
        }
    }
}
