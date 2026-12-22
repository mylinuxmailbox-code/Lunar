import Darwin
import Foundation

public struct PerformanceSnapshot: Sendable, Equatable {
    public let timestamp: Date
    public let physicalMemoryMB: Double
    public let cpuTimeSeconds: Double
    public let gpuFrameTimeMs: Double?
    public let gpuUtilizationEstimate: Double?
    public let inputTextureSize: String
    public let outputTextureSize: String
    public let droppedFrames: Int
    public let isUpscalingActive: Bool

    public init(
        timestamp: Date = Date(),
        physicalMemoryMB: Double,
        cpuTimeSeconds: Double,
        gpuFrameTimeMs: Double? = nil,
        gpuUtilizationEstimate: Double? = nil,
        inputTextureSize: String = "0×0",
        outputTextureSize: String = "0×0",
        droppedFrames: Int = 0,
        isUpscalingActive: Bool = false
    ) {
        self.timestamp = timestamp
        self.physicalMemoryMB = physicalMemoryMB
        self.cpuTimeSeconds = cpuTimeSeconds
        self.gpuFrameTimeMs = gpuFrameTimeMs
        self.gpuUtilizationEstimate = gpuUtilizationEstimate
        self.inputTextureSize = inputTextureSize
        self.outputTextureSize = outputTextureSize
        self.droppedFrames = droppedFrames
        self.isUpscalingActive = isUpscalingActive
    }
}

public actor PerformanceMetricsStore {
    private var lastGPUFrameTimeMs: Double?
    private var lastInputSize: String = "0×0"
    private var lastOutputSize: String = "0×0"
    private var droppedFrames: Int = 0
    private var upscalingActive: Bool = false
    private var history: [PerformanceSnapshot] = []
    private let maxHistory = 64

    public init() {}

    public func recordFrame(
        gpuFrameTimeMs: Double?,
        inputWidth: Int,
        inputHeight: Int,
        outputWidth: Int,
        outputHeight: Int,
        upscalingActive: Bool
    ) {
        self.lastGPUFrameTimeMs = gpuFrameTimeMs
        self.lastInputSize = "\(inputWidth)×\(inputHeight)"
        self.lastOutputSize = "\(outputWidth)×\(outputHeight)"
        self.upscalingActive = upscalingActive
    }

    public func recordDroppedFrame() {
        droppedFrames += 1
    }

    public func captureSnapshot() -> PerformanceSnapshot {
        let snap = PerformanceSnapshot(
            physicalMemoryMB: Self.queryPhysicalFootprintMB(),
            cpuTimeSeconds: Self.queryCPUTimeSeconds(),
            gpuFrameTimeMs: lastGPUFrameTimeMs,
            gpuUtilizationEstimate: nil,
            inputTextureSize: lastInputSize,
            outputTextureSize: lastOutputSize,
            droppedFrames: droppedFrames,
            isUpscalingActive: upscalingActive
        )
        history.append(snap)
        if history.count > maxHistory {
            history.removeFirst(history.count - maxHistory)
        }
        return snap
    }

    public func recentSnapshots() -> [PerformanceSnapshot] {
        history
    }

    public static func queryPhysicalFootprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Double(info.phys_footprint) / (1024.0 * 1024.0)
    }

    public static func queryCPUTimeSeconds() -> Double {
        var info = task_thread_times_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_thread_times_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(TASK_THREAD_TIMES_INFO), intPtr, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return Double(info.user_time.seconds) + Double(info.user_time.microseconds) / 1_000_000.0
             + Double(info.system_time.seconds) + Double(info.system_time.microseconds) / 1_000_000.0
    }
}
