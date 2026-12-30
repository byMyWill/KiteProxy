import Foundation
@main enum Checks {
    static func main() throws {
        let old:[String:Any] = ["ExceptionsList":["internal.test"], "HTTPEnable":0, "Other":3]
        let routed = try SystemRoute.settings(old,enable:true)
        precondition(SystemRoute.prefixes.allSatisfy {SystemRoute.pointsHere(routed, $0)})
        let off = try SystemRoute.settings(routed,enable:false)
        precondition(off["HTTPEnable"] as? Int == 0 && off["HTTPProxy"] == nil)
        precondition(off["ExceptionsList"] as? [String] == ["internal.test"] && off["Other"] as? Int == 3)
        var changed = routed
        changed["HTTPPort"] = 8888
        let partial = try SystemRoute.settings(changed,enable:false)
        precondition(partial["HTTPPort"] as? Int == 8888 && partial["HTTPEnable"] as? Int == 1)
        precondition(partial["SOCKSEnable"] as? Int == 0)
        for conflict in [changed,["ProxyAutoConfigEnable":1],["ProxyAutoDiscoveryEnable":1]] {
            do { _ = try SystemRoute.settings(conflict,enable:true); fatalError("Expected refusal") }
            catch is Notice {}
        }
        print("System proxy ownership, shutdown and conflicts OK (in memory)")
    }
}
