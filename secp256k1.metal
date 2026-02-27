//
//  secp256k1.metal
//  Bitcoin Address Collision Search - Apple Silicon GPU Optimized
//
//  高性能 256-bit 大数运算与 secp256k1 椭圆曲线实现
//

#include <metal_stdlib>
using namespace metal;

// ============================================================================
// 常量定义 - secp256k1 曲线参数
// ============================================================================

// secp256k1 素数 P = 2^256 - 2^32 - 977
constant uint32_t SECP256K1_P[8] = {
    0xFFFFFC2F, 0xFFFFFFFE, 0xFFFFFFFF, 0xFFFFFFFF,
    0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF
};

// secp256k1 阶 N = FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141
constant uint32_t SECP256K1_N[8] = {
    0xD0364141, 0xBFD25E8C, 0xAF48A03B, 0xBAAEDCE6,
    0xFFFFFFFE, 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF
};

// secp256k1 生成元 G 的坐标 (Affine)
constant uint32_t SECP256K1_G_X[8] = {
    0x16F81798, 0x59F2815B, 0x2DCE28D9, 0x029BFCDB,
    0xCE870B07, 0x55A06295, 0xF9DCBBAC, 0x79BE667E
};

constant uint32_t SECP256K1_G_Y[8] = {
    0xFB10D4B8, 0x9C47D08F, 0xA6855419, 0xFD17B448,
    0x0E1108A8, 0x5DA4FBFC, 0x26A3C465, 0x483ADA77
};

// ============================================================================
// 大数基础运算 (uint32_t[8] 表示 256-bit)
// ============================================================================

// 比较两个大数: a > b 返回 1, a == b 返回 0, a < b 返回 -1
inline int bignum_compare(constant uint32_t *a, constant uint32_t *b) {
    for (int i = 7; i >= 0; i--) {
        if (a[i] > b[i]) return 1;
        if (a[i] < b[i]) return -1;
    }
    return 0;
}

inline int bignum_compare_mem(thread uint32_t *a, constant uint32_t *b) {
    for (int i = 7; i >= 0; i--) {
        if (a[i] > b[i]) return 1;
        if (a[i] < b[i]) return -1;
    }
    return 0;
}

inline int bignum_compare_both(thread uint32_t *a, thread uint32_t *b) {
    for (int i = 7; i >= 0; i--) {
        if (a[i] > b[i]) return 1;
        if (a[i] < b[i]) return -1;
    }
    return 0;
}

// 大数加法: result = a + b (无模运算)
inline bool bignum_add(thread uint32_t *result, thread uint32_t *a, thread uint32_t *b) {
    uint64_t carry = 0;
    for (int i = 0; i < 8; i++) {
        uint64_t sum = (uint64_t)a[i] + (uint64_t)b[i] + carry;
        result[i] = (uint32_t)sum;
        carry = sum >> 32;
    }
    return carry != 0; // 返回是否有溢出
}

// 大数减法: result = a - b (假设 a >= b)
inline bool bignum_sub(thread uint32_t *result, thread uint32_t *a, thread uint32_t *b) {
    uint64_t borrow = 0;
    for (int i = 0; i < 8; i++) {
        uint64_t diff = (uint64_t)a[i] - (uint64_t)b[i] - borrow;
        result[i] = (uint32_t)diff;
        borrow = (diff >> 63) & 1;
    }
    return borrow != 0;
}

// 大数减法重载: result = a - b (constant 版本)
inline bool bignum_sub_const(thread uint32_t *result, thread uint32_t *a, constant uint32_t *b) {
    uint64_t borrow = 0;
    for (int i = 0; i < 8; i++) {
        uint64_t diff = (uint64_t)a[i] - (uint64_t)b[i] - borrow;
        result[i] = (uint32_t)diff;
        borrow = (diff >> 63) & 1;
    }
    return borrow != 0;
}

// 大数加法重载: result = a + b (constant 版本)
inline bool bignum_add_const(thread uint32_t *result, thread uint32_t *a, constant uint32_t *b) {
    uint64_t carry = 0;
    for (int i = 0; i < 8; i++) {
        uint64_t sum = (uint64_t)a[i] + (uint64_t)b[i] + carry;
        result[i] = (uint32_t)sum;
        carry = sum >> 32;
    }
    return carry != 0;
}

// 模 P 加法: result = (a + b) mod P (secp256k1)
inline void bignum_mod_add(thread uint32_t *result, thread uint32_t *a, thread uint32_t *b) {
    uint32_t temp[8];
    bool overflow = bignum_add(temp, a, b);
    
    // 如果结果 >= P，减去 P
    if (overflow || bignum_compare_mem(temp, SECP256K1_P) >= 0) {
        bignum_sub_const(result, temp, SECP256K1_P);
    } else {
        for (int i = 0; i < 8; i++) result[i] = temp[i];
    }
}

// 模 P 减法: result = (a - b) mod P
inline void bignum_mod_sub(thread uint32_t *result, thread uint32_t *a, thread uint32_t *b) {
    uint32_t temp[8];
    bool borrow = bignum_sub(temp, a, b);
    
    if (borrow) {
        // 如果 a < b, 添加 P
        bignum_add_const(result, temp, SECP256K1_P);
    } else {
        for (int i = 0; i < 8; i++) result[i] = temp[i];
    }
}

// 模 P 乘法: result = (a * b) mod P (简化版，适用于 GPU)
inline void bignum_mod_mul(thread uint32_t *result, thread uint32_t *a, thread uint32_t *b) {
    uint32_t product[16] = {0};
    
    // 256-bit x 256-bit = 512-bit 乘法
    for (int i = 0; i < 8; i++) {
        uint64_t carry = 0;
        for (int j = 0; j < 8; j++) {
            uint64_t prod = (uint64_t)a[i] * (uint64_t)b[j] + (uint64_t)product[i + j] + carry;
            product[i + j] = (uint32_t)prod;
            carry = prod >> 32;
        }
        if (i + 8 < 16) {
            product[i + 8] = (uint32_t)carry;
        }
    }
    
    // 简单迭代归约: 反复应用 2^256 ≡ 2^32 + 977 (mod P)
    // 直到高位全为 0
    for (int iteration = 0; iteration < 64; iteration++) {
        // 找到最高的非零 word  
        int highest = -1;
        for (int i = 15; i >= 8; i--) {
            if (product[i] != 0) {
                highest = i;
                break;
            }
        }
        
        if (highest < 8) break;  // 所有高位都是 0
        
        // 处理 product[highest]
        uint64_t hi = product[highest];
        product[highest] = 0;
        
        // hi * 2^(32*highest) mod P
        // = hi * 2^(32*(highest-8)) * 2^256 mod P
        // = hi * 2^(32*(highest-8)) * (2^32 + 977) mod P
        
        int shift = highest - 8;
        
        // 第一部分: hi * 977 * 2^(32*shift)
        uint64_t val = hi * 977;
        uint64_t carry = val;
        for (int i = shift; i < 16 && carry > 0; i++) {
            carry += (uint64_t)product[i];
            product[i] = (uint32_t)carry;
            carry >>= 32;
        }
        
        // 第二部分: hi * 2^32 * 2^(32*shift) = hi * 2^(32*(shift+1))
        carry = hi;
        for (int i = shift + 1; i < 16 && carry > 0; i++) {
            carry += (uint64_t)product[i];
            product[i] = (uint32_t)carry;
            carry >>= 32;
        }
    }
    
    // 复制低 256 位
    for (int i = 0; i < 8; i++) {
        result[i] = product[i];
    }
    
    // 最终范围归约
    while (bignum_compare_mem(result, SECP256K1_P) >= 0) {
        bignum_sub_const(result, result, SECP256K1_P);
    }
}

// 模 P 平方: result = (a * a) mod P
inline void bignum_mod_square(thread uint32_t *result, thread uint32_t *a) {
    bignum_mod_mul(result, a, a);
}

// 模逆运算 (使用费马小定理): result = a^(-1) mod P
// 因为 P 是素数，a^(-1) = a^(P-2) mod P
inline void bignum_mod_inverse(thread uint32_t *result, thread uint32_t *a) {
    // P - 2 = FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFC2D
    uint32_t exp[8] = {
        0xFFFFFC2D, 0xFFFFFFFE, 0xFFFFFFFF, 0xFFFFFFFF,
        0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF, 0xFFFFFFFF
    };
    
    uint32_t base[8];
    for (int i = 0; i < 8; i++) {
        base[i] = a[i];
        result[i] = (i == 0) ? 1 : 0; // result = 1
    }
    
    // 二进制幂模算法
    for (int i = 0; i < 256; i++) {
        int word = i / 32;
        int bit = i % 32;
        
        if ((exp[word] >> bit) & 1) {
            bignum_mod_mul(result, result, base);
        }
        bignum_mod_square(base, base);
    }
}

// ============================================================================
// Jacobian 坐标系椭圆曲线点运算
// ============================================================================

struct JacobianPoint {
    uint32_t x[8];
    uint32_t y[8];
    uint32_t z[8];
};

// 将 Affine 坐标转换为 Jacobian 坐标
inline void affine_to_jacobian(thread JacobianPoint *result, constant uint32_t *x, constant uint32_t *y) {
    for (int i = 0; i < 8; i++) {
        result->x[i] = x[i];
        result->y[i] = y[i];
        result->z[i] = (i == 0) ? 1 : 0; // z = 1
    }
}

// Jacobian 坐标系下的倍点运算: result = 2 * point
// 公式: https://en.wikibooks.org/wiki/Cryptography/Prime_Curve/Jacobian_Coordinates
inline void point_double_jacobian(thread JacobianPoint *result, thread JacobianPoint *point) {
    uint32_t s[8], m[8], t[8];
    uint32_t two_y[8], two_y_squared[8];
    uint32_t x_squared[8], three_x_squared[8];
    uint32_t z_squared[8], z_fourth[8];
    
    // S = 4 * X * Y^2
    bignum_mod_square(two_y, point->y);
    bignum_mod_mul(s, point->x, two_y);
    bignum_mod_add(s, s, s); // 2 * X * Y^2
    bignum_mod_add(s, s, s); // 4 * X * Y^2
    
    // M = 3 * X^2 (a = 0 for secp256k1)
    bignum_mod_square(x_squared, point->x);
    bignum_mod_add(m, x_squared, x_squared);
    bignum_mod_add(m, m, x_squared); // 3 * X^2
    
    // X' = M^2 - 2*S
    bignum_mod_square(result->x, m);
    bignum_mod_sub(result->x, result->x, s);
    bignum_mod_sub(result->x, result->x, s);
    
    // Y' = M * (S - X') - 8 * Y^4
    bignum_mod_sub(t, s, result->x);
    bignum_mod_mul(result->y, m, t);
    bignum_mod_square(two_y_squared, two_y); // Y^4
    bignum_mod_add(t, two_y_squared, two_y_squared); // 2 * Y^4
    bignum_mod_add(t, t, t); // 4 * Y^4
    bignum_mod_add(t, t, t); // 8 * Y^4
    bignum_mod_sub(result->y, result->y, t);
    
    // Z' = 2 * Y * Z
    bignum_mod_mul(result->z, point->y, point->z);
    bignum_mod_add(result->z, result->z, result->z);
}

// Jacobian 坐标系下的点加法: result = point1 + point2
inline void point_add_jacobian(thread JacobianPoint *result, thread JacobianPoint *p1, thread JacobianPoint *p2) {
    uint32_t u1[8], u2[8], s1[8], s2[8], h[8], r[8];
    uint32_t h_squared[8], h_cubed[8];
    uint32_t z1_squared[8], z2_squared[8];
    uint32_t temp[8];
    
    // U1 = X1 * Z2^2
    bignum_mod_square(z2_squared, p2->z);
    bignum_mod_mul(u1, p1->x, z2_squared);
    
    // U2 = X2 * Z1^2
    bignum_mod_square(z1_squared, p1->z);
    bignum_mod_mul(u2, p2->x, z1_squared);
    
    // S1 = Y1 * Z2^3
    bignum_mod_mul(temp, z2_squared, p2->z);
    bignum_mod_mul(s1, p1->y, temp);
    
    // S2 = Y2 * Z1^3
    bignum_mod_mul(temp, z1_squared, p1->z);
    bignum_mod_mul(s2, p2->y, temp);
    
    // H = U2 - U1
    bignum_mod_sub(h, u2, u1);
    
    // R = S2 - S1
    bignum_mod_sub(r, s2, s1);
    
    // 检查是否为同一点（H = 0 且 R = 0）→ 需要 point_double
    // 检查是否为相反点（H = 0 且 R != 0）→ 结果是无穷远点
    bool h_is_zero = true;
    bool r_is_zero = true;
    for (int i = 0; i < 8; i++) {
        if (h[i] != 0) h_is_zero = false;
        if (r[i] != 0) r_is_zero = false;
    }
    
    if (h_is_zero) {
        if (r_is_zero) {
            // 两点相同，使用 point_double
            point_double_jacobian(result, p1);
        } else {
            // 两点相反，结果是无穷远点
            for (int i = 0; i < 8; i++) {
                result->x[i] = 0;
                result->y[i] = 0;
                result->z[i] = 0;
            }
        }
        return;
    }
    
    // X3 = R^2 - H^3 - 2 * U1 * H^2
    bignum_mod_square(h_squared, h);
    bignum_mod_mul(h_cubed, h_squared, h);
    bignum_mod_square(result->x, r);
    bignum_mod_sub(result->x, result->x, h_cubed);
    bignum_mod_mul(temp, u1, h_squared);
    bignum_mod_sub(result->x, result->x, temp);
    bignum_mod_sub(result->x, result->x, temp);
    
    // Y3 = R * (U1 * H^2 - X3) - S1 * H^3
    bignum_mod_sub(temp, temp, result->x);
    bignum_mod_mul(result->y, r, temp);
    bignum_mod_mul(temp, s1, h_cubed);
    bignum_mod_sub(result->y, result->y, temp);
    
    // Z3 = H * Z1 * Z2
    bignum_mod_mul(result->z, h, p1->z);
    bignum_mod_mul(result->z, result->z, p2->z);
}

// 将 Jacobian 坐标转换为 Affine 坐标
inline void jacobian_to_affine(thread uint32_t *x_out, thread uint32_t *y_out, thread JacobianPoint *point) {
    uint32_t z_inv[8], z_inv_squared[8], z_inv_cubed[8];
    
    // 计算 Z^(-1)
    bignum_mod_inverse(z_inv, point->z);
    
    // X = X / Z^2
    bignum_mod_square(z_inv_squared, z_inv);
    bignum_mod_mul(x_out, point->x, z_inv_squared);
    
    // Y = Y / Z^3
    bignum_mod_mul(z_inv_cubed, z_inv_squared, z_inv);
    bignum_mod_mul(y_out, point->y, z_inv_cubed);
}

// ============================================================================
// 标量乘法: result = k * G (使用二进制展开法)
// ============================================================================

inline void scalar_mult_generator(thread uint32_t *result_x, thread uint32_t *result_y, thread uint32_t *scalar) {
    JacobianPoint result_point;
    JacobianPoint temp_point;
    JacobianPoint base_point;
    
    // 初始化为无穷远点 (Z = 0)
    for (int i = 0; i < 8; i++) {
        result_point.x[i] = 0;
        result_point.y[i] = 0;
        result_point.z[i] = 0;
    }
    
    // 基点 G (Jacobian 坐标)
    affine_to_jacobian(&base_point, SECP256K1_G_X, SECP256K1_G_Y);
    
    bool is_infinity = true;
    
    // 二进制展开法（原始版本）
    for (int i = 0; i < 256; i++) {
        int word = i / 32;
        int bit = i % 32;
        
        if ((scalar[word] >> bit) & 1) {
            if (is_infinity) {
                result_point = base_point;
                is_infinity = false;
            } else {
                point_add_jacobian(&temp_point, &result_point, &base_point);
                result_point = temp_point;
            }
        }
        
        if (i < 255) {
            point_double_jacobian(&temp_point, &base_point);
            base_point = temp_point;
        }
    }
    
    // 转换为 Affine 坐标
    if (!is_infinity) {
        jacobian_to_affine(result_x, result_y, &result_point);
    }
}

// ============================================================================
// SHA-256 哈希函数 (用于公钥压缩和地址生成)
// ============================================================================

// SHA-256 常量
constant uint32_t SHA256_K[64] = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
};

#define ROTR(x, n) (((x) >> (n)) | ((x) << (32 - (n))))
#define CH(x, y, z) (((x) & (y)) ^ (~(x) & (z)))
#define MAJ(x, y, z) (((x) & (y)) ^ ((x) & (z)) ^ ((y) & (z)))
#define EP0(x) (ROTR(x, 2) ^ ROTR(x, 13) ^ ROTR(x, 22))
#define EP1(x) (ROTR(x, 6) ^ ROTR(x, 11) ^ ROTR(x, 25))
#define SIG0(x) (ROTR(x, 7) ^ ROTR(x, 18) ^ ((x) >> 3))
#define SIG1(x) (ROTR(x, 17) ^ ROTR(x, 19) ^ ((x) >> 10))

inline void sha256_transform(thread uint32_t *state, thread uint8_t *data) {
    uint32_t w[64];
    uint32_t a, b, c, d, e, f, g, h, t1, t2;
    
    // 准备消息调度
    for (int i = 0; i < 16; i++) {
        w[i] = ((uint32_t)data[i * 4] << 24) |
               ((uint32_t)data[i * 4 + 1] << 16) |
               ((uint32_t)data[i * 4 + 2] << 8) |
               ((uint32_t)data[i * 4 + 3]);
    }
    
    for (int i = 16; i < 64; i++) {
        w[i] = SIG1(w[i - 2]) + w[i - 7] + SIG0(w[i - 15]) + w[i - 16];
    }
    
    // 初始化工作变量
    a = state[0]; b = state[1]; c = state[2]; d = state[3];
    e = state[4]; f = state[5]; g = state[6]; h = state[7];
    
    // 主循环
    for (int i = 0; i < 64; i++) {
        t1 = h + EP1(e) + CH(e, f, g) + SHA256_K[i] + w[i];
        t2 = EP0(a) + MAJ(a, b, c);
        h = g; g = f; f = e; e = d + t1;
        d = c; c = b; b = a; a = t1 + t2;
    }
    
    // 更新哈希值
    state[0] += a; state[1] += b; state[2] += c; state[3] += d;
    state[4] += e; state[5] += f; state[6] += g; state[7] += h;
}

inline void sha256_hash(thread uint8_t *output, thread uint8_t *input, uint32_t length) {
    uint32_t state[8] = {
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
        0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19
    };
    
    uint8_t block[64];
    uint32_t i = 0;
    
    // 处理完整块
    while (i + 64 <= length) {
        for (int j = 0; j < 64; j++) block[j] = input[i + j];
        sha256_transform(state, block);
        i += 64;
    }
    
    // 填充最后一块
    uint32_t remaining = length - i;
    for (uint32_t j = 0; j < remaining; j++) block[j] = input[i + j];
    block[remaining] = 0x80;
    
    if (remaining >= 56) {
        for (uint32_t j = remaining + 1; j < 64; j++) block[j] = 0;
        sha256_transform(state, block);
        for (int j = 0; j < 56; j++) block[j] = 0;
    } else {
        for (uint32_t j = remaining + 1; j < 56; j++) block[j] = 0;
    }
    
    // 添加长度
    uint64_t bit_length = (uint64_t)length * 8;
    for (int j = 0; j < 8; j++) {
        block[63 - j] = (uint8_t)(bit_length >> (j * 8));
    }
    sha256_transform(state, block);
    
    // 输出结果
    for (int i = 0; i < 8; i++) {
        output[i * 4] = (state[i] >> 24) & 0xFF;
        output[i * 4 + 1] = (state[i] >> 16) & 0xFF;
        output[i * 4 + 2] = (state[i] >> 8) & 0xFF;
        output[i * 4 + 3] = state[i] & 0xFF;
    }
}

// RIPEMD-160 完整实现
inline uint32_t ripemd160_f(int j, uint32_t x, uint32_t y, uint32_t z) {
    if (j < 16) return x ^ y ^ z;
    else if (j < 32) return (x & y) | (~x & z);
    else if (j < 48) return (x | ~y) ^ z;
    else if (j < 64) return (x & z) | (y & ~z);
    else return x ^ (y | ~z);
}

inline uint32_t ripemd160_K(int j) {
    if (j < 16) return 0x00000000;
    else if (j < 32) return 0x5A827999;
    else if (j < 48) return 0x6ED9EBA1;
    else if (j < 64) return 0x8F1BBCDC;
    else return 0xA953FD4E;
}

inline uint32_t ripemd160_KPrime(int j) {
    if (j < 16) return 0x50A28BE6;
    else if (j < 32) return 0x5C4DD124;
    else if (j < 48) return 0x6D703EF3;
    else if (j < 64) return 0x7A6D76E9;
    else return 0x00000000;
}

#define ROTL(x, n) (((x) << (n)) | ((x) >> (32 - (n))))

// RIPEMD-160 选择数组（全局常量）
constant int RIPEMD_R[80] = {
    0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,
    7,4,13,1,10,6,15,3,12,0,9,5,2,14,11,8,
    3,10,14,4,9,15,8,1,2,7,0,6,13,11,5,12,
    1,9,11,10,0,8,12,4,13,3,7,15,14,5,6,2,
    4,0,5,9,7,12,2,10,14,1,3,8,11,6,15,13
};

constant int RIPEMD_R_PRIME[80] = {
    5,14,7,0,9,2,11,4,13,6,15,8,1,10,3,12,
    6,11,3,7,0,13,5,10,14,15,8,12,4,9,1,2,
    15,5,1,3,7,14,6,9,11,8,12,2,10,0,4,13,
    8,6,4,1,3,11,15,0,5,12,2,13,9,7,10,14,
    12,15,10,4,1,5,8,7,6,2,13,14,0,3,9,11
};

constant int RIPEMD_S[80] = {
    11,14,15,12,5,8,7,9,11,13,14,15,6,7,9,8,
    7,6,8,13,11,9,7,15,7,12,15,9,11,7,13,12,
    11,13,6,7,14,9,13,15,14,8,13,6,5,12,7,5,
    11,12,14,15,14,15,9,8,9,14,5,6,8,6,5,12,
    9,15,5,11,6,8,13,12,5,12,13,14,11,8,5,6
};

constant int RIPEMD_S_PRIME[80] = {
    8,9,9,11,13,15,15,5,7,7,8,11,14,14,12,6,
    9,13,15,7,12,8,9,11,7,7,12,7,6,15,13,11,
    9,7,15,11,8,6,6,14,12,13,5,14,13,13,7,5,
    15,5,8,11,14,14,6,14,6,9,12,9,12,5,15,8,
    8,5,12,9,12,5,14,6,8,13,6,5,15,13,11,11
};

inline void ripemd160_hash(thread uint8_t *output, thread uint8_t *input, uint32_t length) {
    uint32_t h0 = 0x67452301;
    uint32_t h1 = 0xEFCDAB89;
    uint32_t h2 = 0x98BADCFE;
    uint32_t h3 = 0x10325476;
    uint32_t h4 = 0xC3D2E1F0;
    
    // 填充消息
    uint8_t padded[128];
    uint32_t padded_len = length;
    
    for (uint32_t i = 0; i < length; i++) {
        padded[i] = input[i];
    }
    padded[length] = 0x80;
    padded_len++;
    
    while ((padded_len % 64) != 56) {
        padded[padded_len++] = 0x00;
    }
    
    // 添加长度（小端序）
    uint64_t bit_length = (uint64_t)length * 8;
    for (int i = 0; i < 8; i++) {
        padded[padded_len++] = (uint8_t)((bit_length >> (i * 8)) & 0xFF);
    }
    
    // 处理每个 64 字节块
    for (uint32_t chunk_start = 0; chunk_start < padded_len; chunk_start += 64) {
        uint32_t X[16];
        
        // 读取 16 个 32 位字（小端序）
        for (int i = 0; i < 16; i++) {
            uint32_t offset = chunk_start + i * 4;
            X[i] = (uint32_t)padded[offset] |
                   ((uint32_t)padded[offset + 1] << 8) |
                   ((uint32_t)padded[offset + 2] << 16) |
                   ((uint32_t)padded[offset + 3] << 24);
        }
        
        uint32_t A = h0, B = h1, C = h2, D = h3, E = h4;
        uint32_t APrime = h0, BPrime = h1, CPrime = h2, DPrime = h3, EPrime = h4;
        
        // 左线
        for (int j = 0; j < 80; j++) {
            uint32_t T = A + ripemd160_f(j, B, C, D) + X[RIPEMD_R[j]] + ripemd160_K(j);
            T = ROTL(T, RIPEMD_S[j]) + E;
            A = E;
            E = D;
            D = ROTL(C, 10);
            C = B;
            B = T;
        }
        
        // 右线
        for (int j = 0; j < 80; j++) {
            uint32_t T = APrime + ripemd160_f(79 - j, BPrime, CPrime, DPrime) + X[RIPEMD_R_PRIME[j]] + ripemd160_KPrime(j);
            T = ROTL(T, RIPEMD_S_PRIME[j]) + EPrime;
            APrime = EPrime;
            EPrime = DPrime;
            DPrime = ROTL(CPrime, 10);
            CPrime = BPrime;
            BPrime = T;
        }
        
        // 更新哈希值
        uint32_t T = h1 + C + DPrime;
        h1 = h2 + D + EPrime;
        h2 = h3 + E + APrime;
        h3 = h4 + A + BPrime;
        h4 = h0 + B + CPrime;
        h0 = T;
    }
    
    // 输出结果（小端序）
    output[0] = h0 & 0xFF; output[1] = (h0 >> 8) & 0xFF;
    output[2] = (h0 >> 16) & 0xFF; output[3] = (h0 >> 24) & 0xFF;
    
    output[4] = h1 & 0xFF; output[5] = (h1 >> 8) & 0xFF;
    output[6] = (h1 >> 16) & 0xFF; output[7] = (h1 >> 24) & 0xFF;
    
    output[8] = h2 & 0xFF; output[9] = (h2 >> 8) & 0xFF;
    output[10] = (h2 >> 16) & 0xFF; output[11] = (h2 >> 24) & 0xFF;
    
    output[12] = h3 & 0xFF; output[13] = (h3 >> 8) & 0xFF;
    output[14] = (h3 >> 16) & 0xFF; output[15] = (h3 >> 24) & 0xFF;
    
    output[16] = h4 & 0xFF; output[17] = (h4 >> 8) & 0xFF;
    output[18] = (h4 >> 16) & 0xFF; output[19] = (h4 >> 24) & 0xFF;
}

// ============================================================================
// 主搜索内核
// ============================================================================

struct SearchResult {
    atomic_uint found;       // 是否找到匹配 (原子标志)
    uint32_t private_key[8]; // 匹配的私钥
    uint32_t public_key_x[8];// 对应的公钥 X 坐标
    uint32_t public_key_y[8];// 对应的公钥 Y 坐标
    uint8_t hash160[20];     // 地址的 Hash160
};

kernel void search_collision(
    constant uint32_t *start_key [[buffer(0)]],      // 起始私钥 (uint32_t[8])
    constant uint8_t *target_hash160 [[buffer(1)]],  // 目标地址的 Hash160 (20 bytes)
    device SearchResult *result [[buffer(2)]],       // 结果输出
    device atomic_uint *counter [[buffer(3)]],       // 已搜索计数器
    constant uint32_t &batch_size [[buffer(4)]],     // 每个线程处理的批次大小
    uint3 global_id [[thread_position_in_grid]])
{
    // 计算当前线程的私钥偏移
    uint64_t thread_offset = (uint64_t)global_id.x * (uint64_t)batch_size;
    
    uint32_t private_key[8];
    for (int i = 0; i < 8; i++) {
        private_key[i] = start_key[i];
    }
    
    // 添加线程偏移到私钥
    uint64_t carry = thread_offset;
    for (int i = 0; i < 8 && carry > 0; i++) {
        uint64_t sum = (uint64_t)private_key[i] + carry;
        private_key[i] = (uint32_t)sum;
        carry = sum >> 32;
    }
    
    // 批处理循环
    for (uint32_t batch = 0; batch < batch_size; batch++) {
        // 检查是否已找到结果
        if (atomic_load_explicit(&result->found, memory_order_relaxed) == 1) {
            return;
        }
        
        // 1. 生成公钥: PublicKey = PrivateKey * G
        uint32_t pub_x[8], pub_y[8];
        scalar_mult_generator(pub_x, pub_y, private_key);
        
        // 2. 压缩公钥格式: 0x02/0x03 + X 坐标 (33 bytes)
        uint8_t compressed_pubkey[33];
        compressed_pubkey[0] = (pub_y[0] & 1) ? 0x03 : 0x02;
        for (int i = 0; i < 8; i++) {
            compressed_pubkey[1 + i * 4] = (pub_x[7 - i] >> 24) & 0xFF;
            compressed_pubkey[2 + i * 4] = (pub_x[7 - i] >> 16) & 0xFF;
            compressed_pubkey[3 + i * 4] = (pub_x[7 - i] >> 8) & 0xFF;
            compressed_pubkey[4 + i * 4] = pub_x[7 - i] & 0xFF;
        }
        
        // 3. 计算 SHA-256(公钥)
        uint8_t sha256_result[32];
        sha256_hash(sha256_result, compressed_pubkey, 33);
        
        // 4. 计算 RIPEMD-160(SHA-256(公钥)) = Hash160
        uint8_t hash160[20];
        ripemd160_hash(hash160, sha256_result, 32);
        
        // 5. 比对目标地址
        bool match = true;
        for (int i = 0; i < 20; i++) {
            if (hash160[i] != target_hash160[i]) {
                match = false;
                break;
            }
        }
        
        // 6. 如果匹配，原子地标记并保存结果
        if (match) {
            uint32_t expected = 0;
            if (atomic_compare_exchange_weak_explicit(&result->found, &expected, 1,
                memory_order_relaxed, memory_order_relaxed)) {
                // 第一个找到的线程保存结果
                for (int i = 0; i < 8; i++) {
                    result->private_key[i] = private_key[i];
                    result->public_key_x[i] = pub_x[i];
                    result->public_key_y[i] = pub_y[i];
                }
                for (int i = 0; i < 20; i++) {
                    result->hash160[i] = hash160[i];
                }
            }
            return;
        }
        
        // 7. 递增私钥 (大数加 1)
        uint64_t carry_inc = 1;
        for (int i = 0; i < 8 && carry_inc > 0; i++) {
            uint64_t sum = (uint64_t)private_key[i] + carry_inc;
            private_key[i] = (uint32_t)sum;
            carry_inc = sum >> 32;
        }
        
        // 8. 更新全局计数器
        atomic_fetch_add_explicit(counter, 1, memory_order_relaxed);
    }
}

// ============================================================================
// 性能测试内核 (用于基准测试)
// ============================================================================

kernel void benchmark_scalar_mult(
    constant uint32_t *input_scalars [[buffer(0)]],
    device uint32_t *output_points [[buffer(1)]],
    uint global_id [[thread_position_in_grid]])
{
    uint32_t scalar[8];
    for (int i = 0; i < 8; i++) {
        scalar[i] = input_scalars[global_id * 8 + i];
    }
    
    uint32_t result_x[8], result_y[8];
    scalar_mult_generator(result_x, result_y, scalar);
    
    for (int i = 0; i < 8; i++) {
        output_points[global_id * 16 + i] = result_x[i];
        output_points[global_id * 16 + 8 + i] = result_y[i];
    }
}
// ============================================================================
// 调试内核 - 输出单个私钥的完整计算过程
// ============================================================================

struct DebugOutput {
    uint32_t private_key[8];
    uint32_t public_key_x[8];
    uint32_t public_key_y[8];
    uint8_t compressed_pubkey[33];
    uint8_t sha256_result[32];
    uint8_t hash160[20];
};

kernel void debug_single_key(
    constant uint32_t *input_private_key [[buffer(0)]],
    device DebugOutput *output [[buffer(1)]],
    uint global_id [[thread_position_in_grid]])
{
    // 1. 复制私钥
    uint32_t private_key[8];
    for (int i = 0; i < 8; i++) {
        private_key[i] = input_private_key[i];
        output->private_key[i] = private_key[i];
    }
    
    // 2. 生成公钥
    uint32_t pub_x[8], pub_y[8];
    scalar_mult_generator(pub_x, pub_y, private_key);
    
    for (int i = 0; i < 8; i++) {
        output->public_key_x[i] = pub_x[i];
        output->public_key_y[i] = pub_y[i];
    }
    
    // 3. 压缩公钥
    uint8_t compressed_pubkey[33];
    compressed_pubkey[0] = (pub_y[0] & 1) ? 0x03 : 0x02;
    for (int i = 0; i < 8; i++) {
        compressed_pubkey[1 + i * 4] = (pub_x[7 - i] >> 24) & 0xFF;
        compressed_pubkey[2 + i * 4] = (pub_x[7 - i] >> 16) & 0xFF;
        compressed_pubkey[3 + i * 4] = (pub_x[7 - i] >> 8) & 0xFF;
        compressed_pubkey[4 + i * 4] = pub_x[7 - i] & 0xFF;
    }
    
    for (int i = 0; i < 33; i++) {
        output->compressed_pubkey[i] = compressed_pubkey[i];
    }
    
    // 4. SHA-256
    uint8_t sha256_result[32];
    sha256_hash(sha256_result, compressed_pubkey, 33);
    
    for (int i = 0; i < 32; i++) {
        output->sha256_result[i] = sha256_result[i];
    }
    
    // 5. RIPEMD-160
    uint8_t hash160[20];
    ripemd160_hash(hash160, sha256_result, 32);
    
    for (int i = 0; i < 20; i++) {
        output->hash160[i] = hash160[i];
    }
}