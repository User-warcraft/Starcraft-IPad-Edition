import Foundation

/// 确定性状态指纹工具（测试专用）。
///
/// 背景：JSONEncoder.outputFormatting = .sortedKeys 对**整数键字典**（如
/// [EntityID: MovementState]）不保证键顺序稳定——Foundation 将数字键编码为
/// JSON object 字符串键时，排序行为依平台/版本而异。这会导致"状态相同但序列化
/// 字节不同"，破坏跨平台/跨次运行的指纹比较。
///
/// 解决：先用 JSONEncoder 编码，再用 JSONSerialization 读取为 Foundation 对象，
/// 对所有字典键递归排序后输出规范 JSON 字符串。这样指纹只取决于状态内容，
/// 与字典内部哈希顺序无关。
enum DeterministicFingerprint {
    static func data<T: Encodable>(of value: T) throws -> Data {
        let encoder = JSONEncoder()
        let raw = try encoder.encode(value)
        let obj = try JSONSerialization.jsonObject(with: raw, options: [])
        let canonical = canonicalize(obj)
        // .sortedKeys 对字符串键稳定；canonicalize 已递归排序所有层。
        let out = try JSONSerialization.data(withJSONObject: canonical, options: [.sortedKeys])
        return out
    }

    private static func canonicalize(_ value: Any) -> Any {
        switch value {
        case let dict as [String: Any]:
            var result: [String: Any] = [:]
            for key in dict.keys.sorted() {
                result[key] = canonicalize(dict[key]!)
            }
            return result
        case let array as [Any]:
            return array.map { canonicalize($0) }
        default:
            return value
        }
    }
}
