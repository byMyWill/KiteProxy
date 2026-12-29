import Foundation
import SystemConfiguration
import Security
import AppKit

struct Notice: LocalizedError {
    let message: String
    init(_ msg:String) { message=msg }
    var errorDescription:String? {message}
}

enum SystemRoute {
    static let base=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/KiteProxy")
    static let file=base.appendingPathComponent("restore.plist")
    static let port=17897
    static let prefixes=["HTTP","HTTPS","SOCKS"]
    static var hasCopy: Bool { FileManager.default.fileExists(atPath:file.path) }
    static var active:Bool {
        guard let d=SCDynamicStoreCopyProxies(nil) as? [String:Any] else{return false}
        return ours(d)
    }
    static func ours(_ d:[String:Any])->Bool {
        prefixes.allSatisfy { (d[$0+"Enable"] as? Int)==1 && (d[$0+"Proxy"] as? String)=="127.0.0.1" && (d[$0+"Port"] as? Int)==port }
    }
    static func routed(_ d:[String:Any])->[String:Any] {
        var v=d
        for k in prefixes {
            v[k+"Enable"]=1;v[k+"Proxy"]="127.0.0.1";v[k+"Port"]=port
        }
        if v["ExceptionsList"] == nil {v["ExceptionsList"]=["localhost","127.0.0.1","*.local","10.0.0.0/8","192.168.0.0/16","172.16.0.0/12"]}
        return v
    }
    static func restoreFields(current:[String:Any],before:[String:Any])->[String:Any] {
        var out=current
        let keys = prefixes.flatMap{p in ["Enable","Proxy","Port"].map{p+$0}}
        for k in keys {out[k]=before[k]}
        if before["ExceptionsList"]==nil, current["ExceptionsList"] as? [String] == routed(before)["ExceptionsList"] as? [String] {out["ExceptionsList"]=nil}
        return out
    }
    static func write(enable:Bool) throws {
        guard enable != hasCopy else{throw Notice("检测到待恢复设置，请先恢复原代理")}
        var auth:AuthorizationRef?
        guard AuthorizationCreate(nil,nil,[],&auth)==errAuthorizationSuccess,let auth else {throw Notice("未能创建系统授权")}
        defer {AuthorizationFree(auth,[])}
        guard let prefs=SCPreferencesCreateWithAuthorization(nil,"KiteProxy" as CFString,nil,auth),
              SCPreferencesLock(prefs,false) else{throw Notice("未获授权或网络设置正被使用")}
        defer{SCPreferencesUnlock(prefs)}
        var id:String
        var backup:[String:Any]=[:]
        if enable {
            guard let store=SCDynamicStoreCreate(nil,"KiteProxy" as CFString,nil,nil),
                  let ipv4=SCDynamicStoreCopyValue(store,"State:/Network/Global/IPv4" as CFString) as? [String:Any],
                  let service=ipv4["PrimaryService"] as? String else{throw Notice("未找到当前网络服务")}
            id=service
        } else {
            guard let saved=NSDictionary(contentsOf:file) as? [String:Any],let service=saved["id"] as? String,
                  let prev=saved["before"] as? [String:Any] else{throw Notice("未找到有效的恢复记录")}
            id=service;backup=prev
        }
        guard let service=SCNetworkServiceCopy(prefs,id as CFString),
              let proto=SCNetworkServiceCopyProtocol(service,kSCNetworkProtocolTypeProxies),SCNetworkProtocolGetEnabled(proto) else{throw Notice("该网络服务不可编辑")}
        let old=SCNetworkProtocolGetConfiguration(proto) as? [String:Any] ?? [:]
        if enable {
            guard !ours(old), (old["ProxyAutoConfigEnable"] as? Int) != 1, (old["ProxyAutoDiscoveryEnable"] as? Int) != 1 else{throw Notice("检测到 PAC、自动发现或已有轻舟代理，未覆盖")}
            let saved=["id":id,"before":old] as [String:Any]
            try PropertyListSerialization.data(fromPropertyList:saved,format:.binary,options:0).write(to:file,options:.atomic)
        } else if !ours(old) {
            let pointsHere=prefixes.contains {old[$0+"Proxy"] as? String == "127.0.0.1" && old[$0+"Port"] as? Int == port && old[$0+"Enable"] as? Int == 1}
            guard !pointsHere else{throw Notice("代理被外部部分更改，请先核对系统网络设置")}
            try FileManager.default.removeItem(at:file);return
        }
        let next=enable ? routed(old) : restoreFields(current:old,before:backup)
        guard SCNetworkProtocolSetConfiguration(proto,next as CFDictionary),SCPreferencesCommitChanges(prefs) else{
            if enable {try? FileManager.default.removeItem(at:file)}
            throw Notice("写入失败，请核对 macOS 网络授权")
        }
        if !SCPreferencesApplyChanges(prefs) {
            if SCNetworkProtocolSetConfiguration(proto,old as CFDictionary), SCPreferencesCommitChanges(prefs),SCPreferencesApplyChanges(prefs),enable {try? FileManager.default.removeItem(at:file)}
            throw Notice("系统未应用变更，请核对网络设置")
        }
        if !enable {try FileManager.default.removeItem(at:file)}
    }
}
