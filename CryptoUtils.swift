//
//  CryptoUtils.swift
//  加密工具类 - SHA-256, RIPEMD-160, Base58 编解码
//

import Foundation
import CommonCrypto

// ============================================================================
// SHA-256 哈希
// ============================================================================

extension Data {
    /// 计算 SHA-256 哈希
    func sha256() -> Data {
        var hash = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        self.withUnsafeBytes { buffer in
            _ = CC_SHA256(buffer.baseAddress, CC_LONG(self.count), &hash)
        }
        return Data(hash)
    }
    
    /// 双重 SHA-256 (常用于比特币)
    func doubleSHA256() -> Data {
        return self.sha256().sha256()
    }
}

// ============================================================================
// RIPEMD-160 哈希
// ============================================================================

extension Data {
    /// 计算 RIPEMD-160 哈希
    /// 注意: macOS 自带的 CommonCrypto 不包含 RIPEMD-160，需要自行实现
    func ripemd160() -> Data {
        var hash = [UInt8](repeating: 0, count: 20)
        RIPEMD160(Array(self), &hash)
        return Data(hash)
    }
    
    /// 计算 Hash160: RIPEMD160(SHA256(data))
    func hash160() -> Data {
        return self.sha256().ripemd160()
    }
}

/// RIPEMD-160 实现 (基于参考算法)
func RIPEMD160(_ message: [UInt8], _ digest: inout [UInt8]) {
    var h0: UInt32 = 0x67452301
    var h1: UInt32 = 0xEFCDAB89
    var h2: UInt32 = 0x98BADCFE
    var h3: UInt32 = 0x10325476
    var h4: UInt32 = 0xC3D2E1F0
    
    // 计算填充后的消息长度
    let originalLength = message.count
    var paddedMessage = message
    paddedMessage.append(0x80)
    
    while (paddedMessage.count + 8) % 64 != 0 {
        paddedMessage.append(0)
    }
    
    // 添加长度（小端序）
    let bitLength = UInt64(originalLength * 8)
    for i in 0..<8 {
        paddedMessage.append(UInt8((bitLength >> (i * 8)) & 0xFF))
    }
    
    // 处理每个 512-bit 块
    for chunkStart in stride(from: 0, to: paddedMessage.count, by: 64) {
        var X = [UInt32](repeating: 0, count: 16)
        for i in 0..<16 {
            let offset = chunkStart + i * 4
            X[i] = UInt32(paddedMessage[offset]) |
                   (UInt32(paddedMessage[offset + 1]) << 8) |
                   (UInt32(paddedMessage[offset + 2]) << 16) |
                   (UInt32(paddedMessage[offset + 3]) << 24)
        }
        
        // Left line
        var AL = h0, BL = h1, CL = h2, DL = h3, EL = h4
        
        // Right line
        var AR = h0, BR = h1, CR = h2, DR = h3, ER = h4
        
        // 左线
        let zl: [Int] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
                         7, 4, 13, 1, 10, 6, 15, 3, 12, 0, 9, 5, 2, 14, 11, 8,
                         3, 10, 14, 4, 9, 15, 8, 1, 2, 7, 0, 6, 13, 11, 5, 12,
                         1, 9, 11, 10, 0, 8, 12, 4, 13, 3, 7, 15, 14, 5, 6, 2,
                         4, 0, 5, 9, 7, 12, 2, 10, 14, 1, 3, 8, 11, 6, 15, 13]
        
        let sl: [Int] = [11, 14, 15, 12, 5, 8, 7, 9, 11, 13, 14, 15, 6, 7, 9, 8,
                         7, 6, 8, 13, 11, 9, 7, 15, 7, 12, 15, 9, 11, 7, 13, 12,
                         11, 13, 6, 7, 14, 9, 13, 15, 14, 8, 13, 6, 5, 12, 7, 5,
                         11, 12, 14, 15, 14, 15, 9, 8, 9, 14, 5, 6, 8, 6, 5, 12,
                         9, 15, 5, 11, 6, 8, 13, 12, 5, 12, 13, 14, 11, 8, 5, 6]
        
        // 右线
        let zr: [Int] = [5, 14, 7, 0, 9, 2, 11, 4, 13, 6, 15, 8, 1, 10, 3, 12,
                         6, 11, 3, 7, 0, 13, 5, 10, 14, 15, 8, 12, 4, 9, 1, 2,
                         15, 5, 1, 3, 7, 14, 6, 9, 11, 8, 12, 2, 10, 0, 4, 13,
                         8, 6, 4, 1, 3, 11, 15, 0, 5, 12, 2, 13, 9, 7, 10, 14,
                         12, 15, 10, 4, 1, 5, 8, 7, 6, 2, 13, 14, 0, 3, 9, 11]
        
        let sr: [Int] = [8, 9, 9, 11, 13, 15, 15, 5, 7, 7, 8, 11, 14, 14, 12, 6,
                         9, 13, 15, 7, 12, 8, 9, 11, 7, 7, 12, 7, 6, 15, 13, 11,
                         9, 7, 15, 11, 8, 6, 6, 14, 12, 13, 5, 14, 13, 13, 7, 5,
                         15, 5, 8, 11, 14, 14, 6, 14, 6, 9, 12, 9, 12, 5, 15, 8,
                         8, 5, 12, 9, 12, 5, 14, 6, 8, 13, 6, 5, 15, 13, 11, 11]
        
        func f(_ j: Int, _ x: UInt32, _ y: UInt32, _ z: UInt32) -> UInt32 {
            switch j {
            case 0..<16: return x ^ y ^ z
            case 16..<32: return (x & y) | (~x & z)
            case 32..<48: return (x | ~y) ^ z
            case 48..<64: return (x & z) | (y & ~z)
            case 64..<80: return x ^ (y | ~z)
            default: return 0
            }
        }
        
        func K(_ j: Int) -> UInt32 {
            switch j {
            case 0..<16: return 0x00000000
            case 16..<32: return 0x5A827999
            case 32..<48: return 0x6ED9EBA1
            case 48..<64: return 0x8F1BBCDC
            case 64..<80: return 0xA953FD4E
            default: return 0
            }
        }
        
        func KR(_ j: Int) -> UInt32 {
            switch j {
            case 0..<16: return 0x50A28BE6
            case 16..<32: return 0x5C4DD124
            case 32..<48: return 0x6D703EF3
            case 48..<64: return 0x7A6D76E9
            case 64..<80: return 0x00000000
            default: return 0
            }
        }
        
        func rotateLeft(_ value: UInt32, _ amount: Int) -> UInt32 {
            return (value << amount) | (value >> (32 - amount))
        }
        
        // 80 轮主循环
        for j in 0..<80 {
            // 左线
            var T = AL &+ f(j, BL, CL, DL) &+ X[zl[j]] &+ K(j)
            T = rotateLeft(T, sl[j]) &+ EL
            AL = EL
            EL = DL
            DL = rotateLeft(CL, 10)
            CL = BL
            BL = T
            
            // 右线
            T = AR &+ f(79 - j, BR, CR, DR) &+ X[zr[j]] &+ KR(j)
            T = rotateLeft(T, sr[j]) &+ ER
            AR = ER
            ER = DR
            DR = rotateLeft(CR, 10)
            CR = BR
            BR = T
        }
        
        // 更新哈希值
        let T = h1 &+ CL &+ DR
        h1 = h2 &+ DL &+ ER
        h2 = h3 &+ EL &+ AR
        h3 = h4 &+ AL &+ BR
        h4 = h0 &+ BL &+ CR
        h0 = T
    }
    
    // 输出哈希值（小端序）
    func writeUInt32LE(_ value: UInt32, to array: inout [UInt8], at offset: Int) {
        array[offset] = UInt8(value & 0xFF)
        array[offset + 1] = UInt8((value >> 8) & 0xFF)
        array[offset + 2] = UInt8((value >> 16) & 0xFF)
        array[offset + 3] = UInt8((value >> 24) & 0xFF)
    }
    
    writeUInt32LE(h0, to: &digest, at: 0)
    writeUInt32LE(h1, to: &digest, at: 4)
    writeUInt32LE(h2, to: &digest, at: 8)
    writeUInt32LE(h3, to: &digest, at: 12)
    writeUInt32LE(h4, to: &digest, at: 16)
}

// ============================================================================
// Base58 编解码
// ============================================================================

class Base58 {
    private static let alphabet = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
    private static let alphabetMap: [Character: Int] = {
        var map = [Character: Int]()
        for (index, char) in alphabet.enumerated() {
            map[char] = index
        }
        return map
    }()
    
    /// Base58 编码
    static func encode(_ data: Data) -> String {
        guard !data.isEmpty else { return "" }
        
        let bytes = Array(data)
        
        // 计算前导零字节数
        var leadingZeros = 0
        for byte in bytes {
            if byte == 0 {
                leadingZeros += 1
            } else {
                break
            }
        }
        
        // 转换为大整数（Base-256 到 Base-58）
        var result = ""
        var num = BigUInt(data: data)
        
        while num > 0 {
            let (quotient, remainder) = num.quotientAndRemainder(dividingBy: 58)
            let index = alphabet.index(alphabet.startIndex, offsetBy: Int(remainder))
            result.append(alphabet[index])
            num = quotient
        }
        
        // 添加前导 '1' 对应前导零字节
        result.append(String(repeating: "1", count: leadingZeros))
        
        return String(result.reversed())
    }
    
    /// Base58 解码
    static func decode(_ string: String) -> Data? {
        guard !string.isEmpty else { return Data() }
        
        // 计算前导 '1' 的数量
        var leadingOnes = 0
        for char in string {
            if char == "1" {
                leadingOnes += 1
            } else {
                break
            }
        }
        
        // 转换为大整数
        var num = BigUInt(0)
        for char in string {
            guard let value = alphabetMap[char] else {
                return nil  // 非法字符
            }
            num = num * 58 + BigUInt(UInt64(value))
        }
        
        // 转换为字节数组
        var bytes = num.toData()
        
        // 添加前导零字节
        bytes.insert(contentsOf: [UInt8](repeating: 0, count: leadingOnes), at: 0)
        
        return Data(bytes)
    }
    
    /// Base58Check 编码 (带校验和)
    static func encodeCheck(_ data: Data) -> String {
        let checksum = data.doubleSHA256().prefix(4)
        var combined = data
        combined.append(checksum)
        return encode(combined)
    }
    
    /// Base58Check 解码 (验证校验和)
    static func decodeCheck(_ string: String) -> Data? {
        guard let decoded = decode(string), decoded.count >= 4 else {
            return nil
        }
        
        let payload = decoded.prefix(decoded.count - 4)
        let checksum = decoded.suffix(4)
        let expectedChecksum = payload.doubleSHA256().prefix(4)
        
        guard checksum == expectedChecksum else {
            return nil  // 校验和不匹配
        }
        
        return payload
    }
}

// ============================================================================
// 简单的大整数实现 (用于 Base58 编解码)
// ============================================================================

struct BigUInt {
    private var data: [UInt8]  // 大端序字节数组
    
    init(_ value: UInt64 = 0) {
        if value == 0 {
            self.data = []
        } else {
            var v = value
            var bytes = [UInt8]()
            while v > 0 {
                bytes.insert(UInt8(v & 0xFF), at: 0)
                v >>= 8
            }
            self.data = bytes
        }
    }
    
    init(data: Data) {
        self.data = []
        for byte in data {
            self = self * 256 + BigUInt(UInt64(byte))
        }
    }
    
    private init(bytes: [UInt8]) {
        // 移除前导零
        var trimmed = bytes
        while trimmed.first == 0 && trimmed.count > 1 {
            trimmed.removeFirst()
        }
        self.data = trimmed.isEmpty ? [] : trimmed
    }
    
    static func *(lhs: BigUInt, rhs: UInt64) -> BigUInt {
        if lhs.data.isEmpty || rhs == 0 {
            return BigUInt(bytes: [])
        }
        
        if rhs == 1 {
            return lhs
        }
        
        var result = [UInt64]()
        var carry: UInt64 = 0
        
        for byte in lhs.data.reversed() {
            let val = UInt64(byte) * rhs + carry
            result.insert(val & 0xFF, at: 0)
            carry = val >> 8
        }
        
        while carry > 0 {
            result.insert(carry & 0xFF, at: 0)
            carry >>= 8
        }
        
        return BigUInt(bytes: result.map { UInt8($0) })
    }
    
    static func +(lhs: BigUInt, rhs: BigUInt) -> BigUInt {
        if lhs.data.isEmpty { return rhs }
        if rhs.data.isEmpty { return lhs }
        
        let maxLen = max(lhs.data.count, rhs.data.count)
        var result = [UInt8]()
        var carry: UInt16 = 0
        
        for i in 0..<maxLen {
            let lVal = i < lhs.data.count ? UInt16(lhs.data[lhs.data.count - 1 - i]) : 0
            let rVal = i < rhs.data.count ? UInt16(rhs.data[rhs.data.count - 1 - i]) : 0
            let sum = lVal + rVal + carry
            result.insert(UInt8(sum & 0xFF), at: 0)
            carry = sum >> 8
        }
        
        if carry > 0 {
            result.insert(UInt8(carry), at: 0)
        }
        
        return BigUInt(bytes: result)
    }
    
    func quotientAndRemainder(dividingBy divisor: UInt64) -> (quotient: BigUInt, remainder: UInt64) {
        if data.isEmpty || divisor == 0 {
            return (BigUInt(bytes: []), 0)
        }
        
        if divisor == 1 {
            return (self, 0)
        }
        
        var quotient = [UInt8]()
        var remainder: UInt64 = 0
        
        for byte in data {
            remainder = (remainder << 8) | UInt64(byte)
            if remainder >= divisor {
                quotient.append(UInt8(remainder / divisor))
                remainder = remainder % divisor
            } else if !quotient.isEmpty {
                quotient.append(0)
            }
        }
        
        return (BigUInt(bytes: quotient), remainder)
    }
    
    func toData() -> [UInt8] {
        return data.isEmpty ? [0] : data
    }
    
    static func >(lhs: BigUInt, rhs: UInt64) -> Bool {
        if lhs.data.isEmpty { return false }
        if lhs.data.count > 8 { return true }
        
        // 转换为 UInt64 比较
        var val: UInt64 = 0
        for byte in lhs.data {
            val = (val << 8) | UInt64(byte)
        }
        return val > rhs
    }
    
    var isZero: Bool {
        return data.isEmpty || data.allSatisfy { $0 == 0 }
    }
}

// 不再需要 UInt128 结构

// ============================================================================
// 比特币地址工具
// ============================================================================

class BitcoinAddress {
    /// 从公钥生成比特币地址 (P2PKH 格式)
    static func fromPublicKey(_ publicKey: Data, testnet: Bool = false) -> String {
        // 1. 计算 Hash160
        let hash160 = publicKey.hash160()
        
        // 2. 添加版本字节 (Mainnet: 0x00, Testnet: 0x6F)
        var payload = Data([testnet ? 0x6F : 0x00])
        payload.append(hash160)
        
        // 3. Base58Check 编码
        return Base58.encodeCheck(payload)
    }
    
    /// 从地址解析 Hash160
    static func toHash160(_ address: String) -> Data? {
        guard let decoded = Base58.decodeCheck(address), decoded.count == 21 else {
            return nil
        }
        
        // 移除版本字节，返回 Hash160
        return decoded.suffix(20)
    }
    
    /// 验证地址格式
    static func isValid(_ address: String) -> Bool {
        return toHash160(address) != nil
    }
}
