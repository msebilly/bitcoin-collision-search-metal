//
//  main.swift
//  Bitcoin Address Collision Search
//
//  主程序入口 - Apple Silicon GPU 加速版本
//

import Foundation

// ============================================================================
// 命令行参数解析
// ============================================================================

struct CommandLineArgs {
    var startKey: String?
    var targetAddress: String?
    var randomSearch: Bool = false
    var benchmark: Bool = false
    
    static func parse() -> CommandLineArgs {
        var args = CommandLineArgs()
        let arguments = CommandLine.arguments
        
        var i = 1
        while i < arguments.count {
            let arg = arguments[i]
            
            switch arg {
            case "-s", "--start":
                if i + 1 < arguments.count {
                    args.startKey = arguments[i + 1]
                    i += 1
                }
            case "-t", "--target":
                if i + 1 < arguments.count {
                    args.targetAddress = arguments[i + 1]
                    i += 1
                }
            case "-r", "--random":
                args.randomSearch = true
            case "-b", "--benchmark":
                args.benchmark = true
            case "-h", "--help":
                printHelp()
                exit(0)
            default:
                print("⚠️  未知参数: \(arg)")
                printHelp()
                exit(1)
            }
            
            i += 1
        }
        
        return args
    }
    
    static func printHelp() {
        print("""
        
        ═══════════════════════════════════════════════════════════════════════
        🚀 Bitcoin Address Collision Search - Apple Silicon GPU Accelerated
        ═══════════════════════════════════════════════════════════════════════
        
        使用方法:
          ./BTCCollisionSearch [选项]
        
        选项:
          -s, --start <hex>      起始私钥 (十六进制，支持简短格式)
                                 示例: -s 1
                                       -s 0x1
                                       -s ff
                                       -s 0000...0001 (完整 64 位)
          
          -t, --target <addr>    目标比特币地址 (Base58 格式)
                                 示例: -t 1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa
          
          -r, --random           使用随机起始私钥
          
          -b, --benchmark        运行性能基准测试
          
          -h, --help             显示此帮助信息
        
        示例:
          # 从私钥 1 开始搜索（简短格式）
          ./BTCCollisionSearch -s 1 -t 1BgGZ9tcN4rm9KBzDn7KprQz87SZ26SAMH
          
          # 从完整格式私钥开始搜索
          ./BTCCollisionSearch -s 0000000000000000000000000000000000000000000000000000000000000001 \\
                               -t 1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa
          
          # 随机搜索
          ./BTCCollisionSearch -r -t 1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa
          
          # 性能测试
          ./BTCCollisionSearch -b
        
        注意:
          * 此程序仅供学习和研究目的使用
          * 比特币地址空间极其庞大 (2^160)，碰撞成功的概率接近于零
          * 请不要用于非法用途
        
        ═══════════════════════════════════════════════════════════════════════
        """)
    }
}

// ============================================================================
// 主程序
// ============================================================================

func main() {
    printBanner()
    
    let args = CommandLineArgs.parse()
    
    // 基准测试模式
    if args.benchmark {
        runBenchmark()
        return
    }
    
    // 验证参数
    guard let targetAddress = args.targetAddress else {
        print("❌ 错误: 必须指定目标地址 (-t)")
        print("使用 -h 查看帮助")
        exit(1)
    }
    
    // 解析目标地址的 Hash160
    guard let targetHash160 = BitcoinAddress.toHash160(targetAddress) else {
        print("❌ 错误: 无效的比特币地址: \(targetAddress)")
        exit(1)
    }
    
    print("✓ 目标地址: \(targetAddress)")
    print("  Hash160: \(targetHash160.map { String(format: "%02x", $0) }.joined())")
    
    // 确定起始私钥
    var startKey: [UInt32]
    if args.randomSearch {
        startKey = generateRandomKey()
        print("✓ 使用随机起始私钥: \(formatBigNumber(startKey))")
    } else if let startKeyHex = args.startKey {
        guard let key = parsePrivateKey(startKeyHex) else {
            print("❌ 错误: 无效的私钥格式 (需要64位十六进制字符串)")
            exit(1)
        }
        startKey = key
        print("✓ 起始私钥: \(startKeyHex)")
    } else {
        // 默认从 1 开始
        startKey = [1, 0, 0, 0, 0, 0, 0, 0]
        print("✓ 使用默认起始私钥: 0000000000000000000000000000000000000000000000000000000000000001")
    }
    
    // 创建搜索配置
    let config = SearchConfig(
        startKey: startKey,
        targetHash160: Array(targetHash160)
    )
    
    // 初始化搜索协调器
    do {
        let coordinator = try SearchCoordinator(config: config)
        
        // 设置回调
        coordinator.onProgress = { hashRate, status in
            // 进度回调已经在 SearchCoordinator 内部处理
        }
        
        coordinator.onResult = { result, elapsed in
            handleSearchResult(result, targetAddress: targetAddress, elapsed: elapsed)
        }
        
        // 注册 Ctrl+C 信号处理
        signal(SIGINT) { _ in
            print("\n\n⚠️  收到中断信号，正在停止搜索...")
            exit(0)
        }
        
        // 开始搜索
        coordinator.startSearch()
        
        // 保持主线程运行
        RunLoop.main.run()
        
    } catch {
        print("❌ 初始化失败: \(error.localizedDescription)")
        exit(1)
    }
}

// ============================================================================
// 工具函数
// ============================================================================

func printBanner() {
    print("""
    
    ╔═══════════════════════════════════════════════════════════════════════╗
    ║                                                                       ║
    ║          🚀 Bitcoin Address Collision Search v1.0                    ║
    ║                                                                       ║
    ║             Apple Silicon GPU Accelerated Edition                    ║
    ║               Powered by Metal Performance Shaders                   ║
    ║                                                                       ║
    ╚═══════════════════════════════════════════════════════════════════════╝
    
    """)
}

func generateRandomKey() -> [UInt32] {
    var key = [UInt32](repeating: 0, count: 8)
    for i in 0..<8 {
        key[i] = arc4random()
    }
    return key
}

func parsePrivateKey(_ hex: String) -> [UInt32]? {
    var cleanHex = hex.replacingOccurrences(of: "0x", with: "").replacingOccurrences(of: "0X", with: "")
    
    // 去除前导零（但保留至少一个零）
    while cleanHex.count > 1 && cleanHex.first == "0" {
        cleanHex.removeFirst()
    }
    
    // 检查是否为有效的十六进制字符串
    guard cleanHex.count > 0 && cleanHex.count <= 64 else {
        return nil
    }
    
    // 验证所有字符都是十六进制
    let hexCharacters = CharacterSet(charactersIn: "0123456789abcdefABCDEF")
    guard cleanHex.unicodeScalars.allSatisfy({ hexCharacters.contains($0) }) else {
        return nil
    }
    
    // 左侧补零到 64 位
    let paddedHex = String(repeating: "0", count: 64 - cleanHex.count) + cleanHex
    
    var key = [UInt32](repeating: 0, count: 8)
    for i in 0..<8 {
        let start = paddedHex.index(paddedHex.startIndex, offsetBy: i * 8)
        let end = paddedHex.index(start, offsetBy: 8)
        let chunk = String(paddedHex[start..<end])
        
        guard let value = UInt32(chunk, radix: 16) else {
            return nil
        }
        
        // 大端序存储 (高位在后)
        key[7 - i] = value
    }
    
    return key
}

func formatBigNumber(_ num: [UInt32]) -> String {
    return num.reversed().map { String(format: "%08x", $0) }.joined()
}

func handleSearchResult(_ result: SearchResult, targetAddress: String, elapsed: Double) {
    print("\n")
    print("╔═══════════════════════════════════════════════════════════════════════╗")
    print("║                         🎉 找到匹配地址！                             ║")
    print("╚═══════════════════════════════════════════════════════════════════════╝")
    print()
    print("目标地址:  \(targetAddress)")
    print("私钥 (Hex): \(formatBigNumber(result.privateKey))")
    print()
    print("公钥坐标:")
    print("  X: \(formatBigNumber(result.publicKeyX))")
    print("  Y: \(formatBigNumber(result.publicKeyY))")
    print()
    print("Hash160: \(result.hash160.map { String(format: "%02x", $0) }.joined())")
    print()
    print("搜索耗时: \(String(format: "%.2f", elapsed)) 秒")
    print()
    print("═══════════════════════════════════════════════════════════════════════")
    
    // 保存结果到文件
    saveResultToFile(result, targetAddress: targetAddress)
    
    // 退出程序
    exit(0)
}

func saveResultToFile(_ result: SearchResult, targetAddress: String) {
    let timestamp = ISO8601DateFormatter().string(from: Date())
    let filename = "collision_found_\(timestamp.replacingOccurrences(of: ":", with: "-")).txt"
    
    let content = """
    Bitcoin Address Collision Found
    ═══════════════════════════════════════════════════════════════════════
    
    Timestamp: \(timestamp)
    
    Target Address: \(targetAddress)
    
    Private Key (Hex):
    \(formatBigNumber(result.privateKey))
    
    Public Key:
      X: \(formatBigNumber(result.publicKeyX))
      Y: \(formatBigNumber(result.publicKeyY))
    
    Hash160:
    \(result.hash160.map { String(format: "%02x", $0) }.joined())
    
    ═══════════════════════════════════════════════════════════════════════
    WARNING: This information is highly sensitive. Keep it secure!
    """
    
    do {
        try content.write(toFile: filename, atomically: true, encoding: .utf8)
        print("💾 结果已保存到文件: \(filename)")
    } catch {
        print("⚠️  无法保存结果到文件: \(error.localizedDescription)")
    }
}

// ============================================================================
// 性能基准测试
// ============================================================================

func runBenchmark() {
    print("🔥 运行性能基准测试...\n")
    
    // 创建一个测试用的配置
    let testKey: [UInt32] = [1, 0, 0, 0, 0, 0, 0, 0]
    let testHash: [UInt8] = [UInt8](repeating: 0xFF, count: 20)  // 不可能匹配的哈希
    
    let config = SearchConfig(startKey: testKey, targetHash160: testHash)
    
    do {
        let coordinator = try SearchCoordinator(config: config)
        
        print("开始 10 秒基准测试...")
        print("═══════════════════════════════════════════════════════════════════════")
        
        var benchmarkComplete = false
        
        coordinator.onProgress = { hashRate, status in
            print("⚡️ \(status)")
        }
        
        // 10 秒后停止
        DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) {
            coordinator.stopSearch()
            benchmarkComplete = true
        }
        
        coordinator.startSearch()
        
        // 等待基准测试完成
        while !benchmarkComplete {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        }
        
        print("\n✅ 基准测试完成")
        
    } catch {
        print("❌ 基准测试失败: \(error.localizedDescription)")
    }
    
    exit(0)
}

// ============================================================================
// 启动主程序
// ============================================================================

main()
