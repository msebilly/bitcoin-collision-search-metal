//
//  SearchCoordinator.swift
//  Bitcoin Address Collision Search Coordinator
//
//  管理 GPU 任务分发、范围递增和性能统计
//

import Foundation
import Metal
import MetalKit

// ============================================================================
// 搜索结果结构 (与 Metal 内核对应)
// ============================================================================

struct SearchResult {
    var found: UInt32
    var privateKey: [UInt32]  // 8 个 uint32_t
    var publicKeyX: [UInt32]   // 8 个 uint32_t
    var publicKeyY: [UInt32]   // 8 个 uint32_t
    var hash160: [UInt8]       // 20 字节
    
    init() {
        found = 0
        privateKey = [UInt32](repeating: 0, count: 8)
        publicKeyX = [UInt32](repeating: 0, count: 8)
        publicKeyY = [UInt32](repeating: 0, count: 8)
        hash160 = [UInt8](repeating: 0, count: 20)
    }
}

// ============================================================================
// 搜索配置
// ============================================================================

struct SearchConfig {
    var startKey: [UInt32]           // 起始私钥 (256-bit)
    var targetHash160: [UInt8]       // 目标地址的 Hash160
    var batchSizePerThread: UInt32   // 每个线程处理的私钥数量
    var totalThreads: UInt32         // GPU 线程总数
    
    // 性能优化参数
    var threadgroupSize: MTLSize     // Threadgroup 大小
    var gridSize: MTLSize            // 网格大小
    
    init(startKey: [UInt32], targetHash160: [UInt8]) {
        self.startKey = startKey
        self.targetHash160 = targetHash160
        self.batchSizePerThread = 1  // 每个线程处理的私钥数量（最小值，最大稳定性）
        self.totalThreads = 0            // 稍后根据 GPU 能力设置
        
        // 默认值，稍后根据设备优化
        self.threadgroupSize = MTLSize(width: 256, height: 1, depth: 1)
        self.gridSize = MTLSize(width: 1, height: 1, depth: 1)
    }
}

// ============================================================================
// GPU 搜索协调器
// ============================================================================

class SearchCoordinator {
    
    // Metal 核心组件
    private var device: MTLDevice!
    private var commandQueue: MTLCommandQueue!
    private var library: MTLLibrary!
    private var pipelineState: MTLComputePipelineState!
    
    // Buffer 管理 (使用 Shared 模式实现零拷贝)
    private var startKeyBuffer: MTLBuffer!
    private var targetHash160Buffer: MTLBuffer!
    private var resultBuffer: MTLBuffer!
    private var counterBuffer: MTLBuffer!
    private var batchSizeBuffer: MTLBuffer!
    
    // 搜索配置和状态
    private var config: SearchConfig
    private var isRunning: Bool = false
    private var currentStartKey: [UInt32]
    
    // 性能统计
    private var totalHashesComputed: UInt64 = 0
    private var startTime: Date?
    private var lastUpdateTime: Date?
    private var lastHashCount: UInt64 = 0
    
    // 回调
    var onProgress: ((Double, String) -> Void)?  // (hashesPerSecond, status)
    var onResult: ((SearchResult, Double) -> Void)?  // (result, elapsed)
    
    // ============================================================================
    // 初始化
    // ============================================================================
    
    init(config: SearchConfig) throws {
        self.config = config
        self.currentStartKey = config.startKey
        
        try initializeMetal()
        try optimizeForDevice()
        try allocateBuffers()
    }
    
    /// 初始化 Metal 设备和管道
    private func initializeMetal() throws {
        // 1. 选择最优 GPU 设备
        guard let device = MTLCreateSystemDefaultDevice() else {
            throw NSError(domain: "Metal", code: -1,
                         userInfo: [NSLocalizedDescriptionKey: "Metal 不可用，请确认设备支持 Metal"])
        }
        self.device = device
        
        print("✓ 使用 GPU: \(device.name)")
        print("  - 最大线程组大小: \(device.maxThreadsPerThreadgroup)")
        print("  - 推荐线程执行宽度: \(device.recommendedMaxWorkingSetSize / 1024 / 1024) MB")
        
        // 2. 创建命令队列
        guard let commandQueue = device.makeCommandQueue() else {
            throw NSError(domain: "Metal", code: -2,
                         userInfo: [NSLocalizedDescriptionKey: "无法创建 CommandQueue"])
        }
        self.commandQueue = commandQueue
        
        // 3. 加载 Metal 库
        let libraryPath = Bundle.main.path(forResource: "secp256k1", ofType: "metallib")
        ?? "./secp256k1.metal"  // 开发时直接使用源文件路径
        
        // 优先从编译后的库加载，否则运行时编译
        if let path = libraryPath as String?, FileManager.default.fileExists(atPath: path),
           path.hasSuffix(".metallib") {
            self.library = try device.makeLibrary(filepath: path)
            print("✓ 加载预编译 Metal 库")
        } else {
            // 运行时编译 (开发模式)
            let sourcePath = "./secp256k1.metal"
            if FileManager.default.fileExists(atPath: sourcePath) {
                let source = try String(contentsOfFile: sourcePath)
                self.library = try device.makeLibrary(source: source, options: nil)
                print("✓ 运行时编译 Metal 源代码")
            } else {
                // 从 Bundle 加载默认库
                guard let library = device.makeDefaultLibrary() else {
                    throw NSError(domain: "Metal", code: -3,
                                 userInfo: [NSLocalizedDescriptionKey: "无法加载 Metal 库"])
                }
                self.library = library
                print("✓ 加载默认 Metal 库")
            }
        }
        
        // 4. 创建计算管道
        guard let kernelFunction = library.makeFunction(name: "search_collision") else {
            throw NSError(domain: "Metal", code: -4,
                         userInfo: [NSLocalizedDescriptionKey: "找不到 'search_collision' 内核函数"])
        }
        
        self.pipelineState = try device.makeComputePipelineState(function: kernelFunction)
        print("✓ 计算管道已创建")
    }
    
    /// 根据设备优化 Threadgroup 配置
    private func optimizeForDevice() throws {
        let maxThreadsPerGroup = pipelineState.maxTotalThreadsPerThreadgroup
        let threadExecutionWidth = pipelineState.threadExecutionWidth
        
        // 针对 Apple Silicon 优化 (M1/M2/M3/M4)
        // 推荐使用线程执行宽度的倍数，通常为 32 的倍数
        var optimalWidth = threadExecutionWidth
        while optimalWidth * 2 <= maxThreadsPerGroup && optimalWidth < 1024 {
            optimalWidth *= 2
        }
        
        config.threadgroupSize = MTLSize(width: optimalWidth, height: 1, depth: 1)
        
        // 计算网格大小：尽可能多的线程组以充分利用 GPU
        let deviceCores = getApproximateGPUCores()
        let numThreadgroups = max(deviceCores * 4, 256)  // 至少 256 个线程组
        
        config.totalThreads = UInt32(numThreadgroups * optimalWidth)
        config.gridSize = MTLSize(width: numThreadgroups, height: 1, depth: 1)
        
        print("✓ GPU 线程配置:")
        print("  - Threadgroup 大小: \(optimalWidth)")
        print("  - 线程组数量: \(numThreadgroups)")
        print("  - 总线程数: \(config.totalThreads)")
        print("  - 每批处理私钥数: \(UInt64(config.totalThreads) * UInt64(config.batchSizePerThread))")
    }
    
    /// 估算 GPU 核心数 (基于已知的 Apple Silicon 规格)
    private func getApproximateGPUCores() -> Int {
        let deviceName = device.name.lowercased()
        
        if deviceName.contains("m4") {
            return deviceName.contains("max") ? 40 : (deviceName.contains("pro") ? 20 : 10)
        } else if deviceName.contains("m3") {
            return deviceName.contains("max") ? 40 : (deviceName.contains("pro") ? 18 : 10)
        } else if deviceName.contains("m2") {
            return deviceName.contains("ultra") ? 76 : (deviceName.contains("max") ? 38 : (deviceName.contains("pro") ? 19 : 10))
        } else if deviceName.contains("m1") {
            return deviceName.contains("ultra") ? 64 : (deviceName.contains("max") ? 32 : (deviceName.contains("pro") ? 16 : 8))
        }
        
        // 默认值
        return 8
    }
    
    /// 分配 GPU Buffers (使用 Shared 模式实现零拷贝)
    private func allocateBuffers() throws {
        // 1. 起始私钥 Buffer (32 bytes = 8 * uint32_t)
        startKeyBuffer = device.makeBuffer(
            length: 32,
            options: .storageModeShared  // 零拷贝模式
        )
        guard startKeyBuffer != nil else {
            throw NSError(domain: "Metal", code: -5,
                         userInfo: [NSLocalizedDescriptionKey: "无法分配 startKeyBuffer"])
        }
        
        // 2. 目标 Hash160 Buffer (20 bytes)
        targetHash160Buffer = device.makeBuffer(
            bytes: config.targetHash160,
            length: 20,
            options: .storageModeShared
        )
        
        // 3. 搜索结果 Buffer (结构体大小计算)
        let resultSize = MemoryLayout<UInt32>.size +       // found (4 bytes)
                         32 +                               // privateKey (32 bytes)
                         32 +                               // publicKeyX (32 bytes)
                         32 +                               // publicKeyY (32 bytes)
                         20                                 // hash160 (20 bytes)
        
        resultBuffer = device.makeBuffer(
            length: resultSize,
            options: .storageModeShared
        )
        
        // 初始化 found 标志为 0
        let resultPointer = resultBuffer.contents().bindMemory(to: UInt32.self, capacity: 1)
        resultPointer.pointee = 0
        
        // 4. 计数器 Buffer (用于统计已搜索的私钥数)
        counterBuffer = device.makeBuffer(
            length: MemoryLayout<UInt32>.size,
            options: .storageModeShared
        )
        let counterPointer = counterBuffer.contents().bindMemory(to: UInt32.self, capacity: 1)
        counterPointer.pointee = 0
        
        // 5. 批次大小 Buffer
        batchSizeBuffer = device.makeBuffer(
            bytes: &config.batchSizePerThread,
            length: MemoryLayout<UInt32>.size,
            options: .storageModeShared
        )
        
        print("✓ GPU Buffers 已分配 (Shared 模式)")
    }
    
    // ============================================================================
    // 搜索控制
    // ============================================================================
    
    /// 开始搜索
    func startSearch() {
        guard !isRunning else {
            print("⚠️ 搜索已在运行中")
            return
        }
        
        isRunning = true
        startTime = Date()
        lastUpdateTime = Date()
        lastHashCount = 0
        totalHashesComputed = 0
        
        print("\n🚀 开始搜索...")
        print("  起始私钥: \(formatBigNumber(currentStartKey))")
        print("  目标 Hash160: \(config.targetHash160.map { String(format: "%02x", $0) }.joined())")
        print("=" + String(repeating: "=", count: 70))
        
        // 启动搜索循环
        DispatchQueue.global(qos: .userInteractive).async {
            self.searchLoop()
        }
        
        // 启动性能监控线程
        DispatchQueue.global(qos: .utility).async {
            self.monitorPerformance()
        }
    }
    
    /// 停止搜索
    func stopSearch() {
        isRunning = false
        print("\n⏸️  搜索已停止")
        printFinalStatistics()
    }
    
    /// 主搜索循环
    private func searchLoop() {
        while isRunning {
            // 更新起始私钥到 Buffer
            updateStartKeyBuffer()
            
            // 重置计数器和结果标志
            resetCounterAndResult()
            
            // 提交 GPU 任务
            executeGPUSearch()
            
            // 检查结果
            if checkResult() {
                isRunning = false
                break
            }
            
            // 递增搜索范围
            incrementSearchRange()
        }
        
        if isRunning {
            print("\n✅ 搜索完成但未找到匹配")
        }
        
        isRunning = false
    }
    
    /// 更新起始私钥到 GPU Buffer
    private func updateStartKeyBuffer() {
        let pointer = startKeyBuffer.contents().bindMemory(to: UInt32.self, capacity: 8)
        for i in 0..<8 {
            pointer[i] = currentStartKey[i]
        }
        // DEBUG: 打印传递给GPU的私钥（注释掉以避免干扰测试）
        // print("🔍 DEBUG: 传递给GPU的 start_key: \(formatBigNumber(currentStartKey))")
    }
    
    /// 重置计数器和结果
    private func resetCounterAndResult() {
        let counterPointer = counterBuffer.contents().bindMemory(to: UInt32.self, capacity: 1)
        counterPointer.pointee = 0
        
        let resultPointer = resultBuffer.contents().bindMemory(to: UInt32.self, capacity: 1)
        resultPointer.pointee = 0
    }
    
    /// 执行 GPU 搜索
    private func executeGPUSearch() {
        guard let commandBuffer = commandQueue.makeCommandBuffer(),
              let computeEncoder = commandBuffer.makeComputeCommandEncoder() else {
            print("❌ 无法创建 Command Buffer/Encoder")
            return
        }
        
        // 设置计算管道
        computeEncoder.setComputePipelineState(pipelineState)
        
        // 绑定 Buffers
        computeEncoder.setBuffer(startKeyBuffer, offset: 0, index: 0)
        computeEncoder.setBuffer(targetHash160Buffer, offset: 0, index: 1)
        computeEncoder.setBuffer(resultBuffer, offset: 0, index: 2)
        computeEncoder.setBuffer(counterBuffer, offset: 0, index: 3)
        computeEncoder.setBuffer(batchSizeBuffer, offset: 0, index: 4)
        
        // 分发线程
        computeEncoder.dispatchThreadgroups(
            config.gridSize,
            threadsPerThreadgroup: config.threadgroupSize
        )
        
        computeEncoder.endEncoding()
        
        // 提交并等待完成
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        
        // 检查GPU错误
        if let error = commandBuffer.error {
            print("❌ GPU命令缓冲区错误: \(error.localizedDescription)")
            if let nsError = error as NSError? {
                print("   错误代码: \(nsError.code)")
                print("   错误域: \(nsError.domain)")
                if let userInfo = nsError.userInfo as? [String: Any] {
                    for (key, value) in userInfo {
                        print("   \(key): \(value)")
                    }
                }
            }
            return
        }
        
        if commandBuffer.status == .error {
            print("❌ GPU命令状态错误")
            return
        }
        
        // 更新统计
        let counter = counterBuffer.contents().load(as: UInt32.self)
        totalHashesComputed += UInt64(counter)
    }
    
    /// 检查搜索结果
    private func checkResult() -> Bool {
        let resultPointer = resultBuffer.contents()
        let found = resultPointer.load(as: UInt32.self)
        
        if found == 1 {
            // 解析结果
            var result = SearchResult()
            result.found = found
            
            let uint32Pointer = resultPointer.advanced(by: 4).bindMemory(to: UInt32.self, capacity: 24)
            for i in 0..<8 {
                result.privateKey[i] = uint32Pointer[i]
                result.publicKeyX[i] = uint32Pointer[8 + i]
                result.publicKeyY[i] = uint32Pointer[16 + i]
            }
            
            let uint8Pointer = resultPointer.advanced(by: 4 + 96).bindMemory(to: UInt8.self, capacity: 20)
            for i in 0..<20 {
                result.hash160[i] = uint8Pointer[i]
            }
            
            // 计算耗时
            let elapsed = Date().timeIntervalSince(startTime!)
            
            // 通知结果
            print("\n" + String(repeating: "=", count: 70))
            print("🎉 找到匹配！")
            print("=" + String(repeating: "=", count: 70))
            print("私钥: \(formatBigNumber(result.privateKey))")
            print("公钥 X: \(formatBigNumber(result.publicKeyX))")
            print("公钥 Y: \(formatBigNumber(result.publicKeyY))")
            print("Hash160: \(result.hash160.map { String(format: "%02x", $0) }.joined())")
            print("耗时: \(String(format: "%.2f", elapsed)) 秒")
            print("=" + String(repeating: "=", count: 70))
            
            onResult?(result, elapsed)
            return true
        }
        
        return false
    }
    
    /// 递增搜索范围
    private func incrementSearchRange() {
        let increment = UInt64(config.totalThreads) * UInt64(config.batchSizePerThread)
        
        var carry: UInt64 = increment
        for i in 0..<8 {
            let sum = UInt64(currentStartKey[i]) + carry
            currentStartKey[i] = UInt32(truncatingIfNeeded: sum)
            carry = sum >> 32
            
            if carry == 0 {
                break
            }
        }
    }
    
    // ============================================================================
    // 性能监控
    // ============================================================================
    
    /// 性能监控循环
    private func monitorPerformance() {
        while isRunning {
            Thread.sleep(forTimeInterval: 1.0)  // 每秒更新一次
            
            let now = Date()
            let elapsed = now.timeIntervalSince(lastUpdateTime ?? startTime ?? now)
            
            if elapsed >= 1.0 {
                let hashDelta = totalHashesComputed - lastHashCount
                let hashesPerSecond = Double(hashDelta) / elapsed
                
                lastHashCount = totalHashesComputed
                lastUpdateTime = now
                
                // 格式化输出
                let status = formatHashRate(hashesPerSecond)
                print("⚡️ \(status) | 总计: \(formatLargeNumber(totalHashesComputed)) 哈希 | 当前范围: \(formatBigNumber(currentStartKey))")
                
                onProgress?(hashesPerSecond, status)
            }
        }
    }
    
    /// 打印最终统计
    private func printFinalStatistics() {
        guard let startTime = startTime else { return }
        
        let totalTime = Date().timeIntervalSince(startTime)
        let avgHashRate = Double(totalHashesComputed) / totalTime
        
        print("\n" + String(repeating: "=", count: 70))
        print("📊 最终统计")
        print("=" + String(repeating: "=", count: 70))
        print("总运行时间: \(formatTime(totalTime))")
        print("总哈希数: \(formatLargeNumber(totalHashesComputed))")
        print("平均速度: \(formatHashRate(avgHashRate))")
        print("=" + String(repeating: "=", count: 70))
    }
    
    // ============================================================================
    // 工具函数
    // ============================================================================
    
    private func formatBigNumber(_ num: [UInt32]) -> String {
        return num.reversed().map { String(format: "%08x", $0) }.joined()
    }
    
    private func formatLargeNumber(_ num: UInt64) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: num)) ?? "\(num)"
    }
    
    private func formatHashRate(_ rate: Double) -> String {
        if rate >= 1_000_000_000 {
            return String(format: "%.2f GH/s", rate / 1_000_000_000)
        } else if rate >= 1_000_000 {
            return String(format: "%.2f MH/s", rate / 1_000_000)
        } else if rate >= 1_000 {
            return String(format: "%.2f KH/s", rate / 1_000)
        } else {
            return String(format: "%.2f H/s", rate)
        }
    }
    
    private func formatTime(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        let secs = Int(seconds) % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, secs)
    }
}
