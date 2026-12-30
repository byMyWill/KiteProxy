import Foundation
import SystemConfiguration
import Security

struct Notice: LocalizedError {
    let message: String
    init(_ msg:String) { message=msg }
    var errorDescription:String? {message}
}

enum SystemRoute {
    static let port = 17897
    static let prefixes = ["HTTP", "HTTPS", "SOCKS"]
    // Keep only the service identifier. Never save or replay another client's proxy settings.
    static let marker = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/KiteProxy/network-service")
    static var owner: String? { try? String(contentsOf: marker, encoding: .utf8) }
    static var active: Bool {
        guard let d = SCDynamicStoreCopyProxies(nil) as? [String:Any] else { return false }
        return prefixes.allSatisfy { pointsHere(d, $0) }
    }
    static func pointsHere(_ d:[String:Any], _ key:String) -> Bool {
        (d[key+"Enable"] as? Int) == 1 && (d[key+"Proxy"] as? String) == "127.0.0.1"
            && (d[key+"Port"] as? Int) == port
    }
    static func settings(_ old:[String:Any], enable:Bool) throws -> [String:Any] {
        var next = old
        if enable {
            guard old["ProxyAutoConfigEnable"] as? Int != 1,
                  old["ProxyAutoDiscoveryEnable"] as? Int != 1,
                  !prefixes.contains(where: { old[$0+"Enable"] as? Int == 1 && !pointsHere(old, $0) })
            else { throw Notice("当前网络已有其他代理、PAC 或自动发现，未覆盖") }
        }
        for key in prefixes {
            if enable {
                next[key+"Enable"] = 1
                next[key+"Proxy"] = "127.0.0.1"
                next[key+"Port"] = port
            } else if pointsHere(old, key) {
                next[key+"Enable"] = 0
                next[key+"Proxy"] = nil
                next[key+"Port"] = nil
            }
        }
        return next
    }
    static func primary() throws -> String {
        guard let store = SCDynamicStoreCreate(nil,"KiteProxy" as CFString,nil,nil) else {
            throw Notice("无法读取当前网络")
        }
        for family in ["IPv4","IPv6"] {
            let key = "State:/Network/Global/" + family
            if let state = SCDynamicStoreCopyValue(store,key as CFString) as? [String:Any],
               let id = state["PrimaryService"] as? String { return id }
        }
        throw Notice("未找到主网络服务，请连接网络后重试")
    }
    static func write(enable: Bool) throws {
        let previous = owner
        let target = enable ? try primary() : nil
        if previous == nil && target == nil { return }
        var auth: AuthorizationRef?
        guard AuthorizationCreate(nil,nil,[],&auth) == errAuthorizationSuccess, let auth else {
            throw Notice("未能创建系统授权")
        }
        defer { AuthorizationFree(auth,[]) }
        guard let prefs = SCPreferencesCreateWithAuthorization(nil,"KiteProxy" as CFString,nil,auth),
              SCPreferencesLock(prefs,false) else { throw Notice("未获授权或网络设置正被使用") }
        defer { SCPreferencesUnlock(prefs) }
        var changes: [(SCNetworkProtocol,[String:Any],[String:Any])] = []
        for id in Set([previous,target].compactMap { $0 }) {
            guard let service = SCNetworkServiceCopy(prefs,id as CFString) else {
                if id != target { continue }
                throw Notice("当前网络服务不可用")
            }
            guard let proto = SCNetworkServiceCopyProtocol(service,kSCNetworkProtocolTypeProxies),
                  SCNetworkProtocolGetEnabled(proto) else { throw Notice("网络代理不可编辑") }
            let old = SCNetworkProtocolGetConfiguration(proto) as? [String:Any] ?? [:]
            let next = try settings(old,enable:id == target)
            changes.append((proto,old,next))
        }
        // Commit the old service's cleanup and new service's enablement together.
        for (proto,_,next) in changes {
            guard SCNetworkProtocolSetConfiguration(proto,next as CFDictionary) else {
                throw Notice("代理设置写入失败")
            }
        }
        if let target { try target.write(to:marker,atomically:true,encoding:.utf8) }
        guard SCPreferencesCommitChanges(prefs), SCPreferencesApplyChanges(prefs) else {
            for (proto,old,_) in changes { SCNetworkProtocolSetConfiguration(proto,old as CFDictionary) }
            if SCPreferencesCommitChanges(prefs), SCPreferencesApplyChanges(prefs), enable {
                if let previous { try previous.write(to:marker,atomically:true,encoding:.utf8) }
                else { try? FileManager.default.removeItem(at:marker) }
            }
            throw Notice("未能应用代理设置，请核对 macOS 网络授权和端口 17897")
        }
        if !enable { try FileManager.default.removeItem(at:marker) }
    }
}
