import Foundation
import Darwin
import QuartzCore

/// Health readout for testing on a real iPad or Mac: frame rate, slowest frame, GPU time per frame, CPU use,
/// memory footprint and heat. Sampled twice a second on the main thread, and only while the panel is open.
@MainActor
public final class PerfStats: ObservableObject {
    public struct Sample: Equatable {
        public var fps = 0.0, worstMs = 0.0, gpuMs = 0.0, cpu = 0.0, memoryMB = 0.0
        public var thermal = ProcessInfo.ThermalState.nominal
    }
    @Published public private(set) var sample = Sample()
    public var active = false { didSet { if active { reset() } } }

    private var frames = 0, worst = 0.0, last: CFTimeInterval = 0, windowStart: CFTimeInterval = 0

    /// Called by the engine once per drawn frame.
    func frame(now: CFTimeInterval, gpuMs: Double) {
        guard active else { return }
        if last > 0 { worst = max(worst, now - last) }
        last = now; frames += 1
        if windowStart == 0 { windowStart = now }
        let span = now - windowStart
        guard span >= 0.5 else { return }
        sample = Sample(fps: Double(frames) / span, worstMs: worst * 1000, gpuMs: gpuMs, cpu: PerfStats.cpuPercent(),
                        memoryMB: PerfStats.footprintMB(), thermal: ProcessInfo.processInfo.thermalState)
        frames = 0; worst = 0; windowStart = now
    }
    private func reset() { frames = 0; worst = 0; last = 0; windowStart = 0 }

    /// Memory the system counts against the app (what Xcode's gauge and the jetsam limit use).
    nonisolated static func footprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return kr == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }

    /// CPU use of all threads of this process, in percent of one core (can exceed 100 on several cores).
    nonisolated static func cpuPercent() -> Double {
        var list: thread_act_array_t?
        var n: mach_msg_type_number_t = 0
        guard task_threads(mach_task_self_, &list, &n) == KERN_SUCCESS, let threads = list else { return 0 }
        defer { vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: threads)), vm_size_t(Int(n) * MemoryLayout<thread_t>.stride)) }
        var total = 0.0
        for i in 0..<Int(n) {
            var info = thread_basic_info()
            var c = mach_msg_type_number_t(THREAD_INFO_MAX)
            let kr = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(c)) { thread_info(threads[i], thread_flavor_t(THREAD_BASIC_INFO), $0, &c) }
            }
            if kr == KERN_SUCCESS, info.flags & TH_FLAGS_IDLE == 0 { total += Double(info.cpu_usage) / Double(TH_USAGE_SCALE) * 100 }
            mach_port_deallocate(mach_task_self_, threads[i])
        }
        return total
    }
}
