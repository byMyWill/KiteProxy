import Foundation
@main enum Checks {
    static func main(){
        let originals:[[String:Any]]=[[:],["HTTPEnable":0,"ExceptionsList":["internal.test"],"SupplementalMatchDomains":["test"]],["HTTPEnable":1,"HTTPProxy":"127.0.0.1","HTTPPort":7897,"HTTPSEnable":1,"HTTPSProxy":"127.0.0.1","HTTPSPort":7897,"SOCKSEnable":1,"SOCKSProxy":"127.0.0.1","SOCKSPort":7897]]
        for orig in originals{
            let d=SystemRoute.routed(orig)
            precondition(SystemRoute.ours(d))
            let restored=SystemRoute.restoreFields(current:d,before:orig)
            precondition(NSDictionary(dictionary:orig).isEqual(to:restored))
            var changed=d
            changed["HTTPProxy"]="changed.test"
            precondition(!SystemRoute.ours(changed))
        }
        print("3 proxy round-trip checks OK (in memory)")
    }
}
