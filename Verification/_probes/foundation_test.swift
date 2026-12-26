import Foundation
struct Cfg: Codable { let tickHz: Int; let name: String }
let json = #"{"tickHz":30,"name":"probe"}"#.data(using: .utf8)!
let c = try! JSONDecoder().decode(Cfg.self, from: json)
print("FOUNDATION_OK tickHz=\(c.tickHz) name=\(c.name)")
