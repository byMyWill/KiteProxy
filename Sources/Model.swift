import SwiftUI
import AppKit
struct Line: Decodable,Identifiable {
    let name:String; let kind:String; let cost:Double
    var ms:Int?;var ok:Int?;var attempts:Int?;var rate:Double?;var ai:Bool?;var score:Int?;var stamp:Double?;var jitter:Int?
    var id:String{name}
    var label:String{
        let raw=name.components(separatedBy:"流量倍率").first ?? name
        return raw.replacingOccurrences(of:"^\\[[^\\]]+\\]",with:"",options:.regularExpression).trimmingCharacters(in:CharacterSet(charactersIn:"- "))
    }
    var fresh:Bool{Date().timeIntervalSince1970 - (stamp ?? 0) < 1800}
    var flag:String {
        for (s,v) in [("美国","🇺🇸"),("美西","🇺🇸"),("圣何塞","🇺🇸"),("洛杉矶","🇺🇸"),("荷兰","🇳🇱"),("香港","🇭🇰"),("新加坡","🇸🇬"),("日本","🇯🇵"),("德国","🇩🇪"),("英国","🇬🇧"),("韩国","🇰🇷"),("台湾","🇹🇼"),("澳大利亚","🇦🇺"),("爱沙尼亚","🇪🇪"),("法国","🇫🇷"),("加拿大","🇨🇦"),("印度","🇮🇳")] where name.contains(s){return v}
        return "🌐"
    }
    var latency:String{ms.map{$0>0 ? "\($0) ms":"超时"} ?? "—"}
    var speed:String{rate.map{$0>0 ? String(format:"%.2f",$0):"未确认"} ?? "—"}
}
struct Profile:Decodable,Identifiable {
    let id:String;let title:String;let count:Int;let rules:Int;let used:Double;let total:Double;let expiry:Double;let updated:Double
}
struct Overview:Decodable {
    var online:Bool?;var busy:Bool?;var mode:String?;var active:String?;var selected:String?;var health:String?
    var rows:[Line]?;var profiles:[Profile]?;var message:String="正在连接本地内核…"
}
final class Model: ObservableObject {
    @Published var s=Overview()
    @Published var mine=SystemRoute.active
    @Published var hasCopy=SystemRoute.hasCopy
    @Published var task=""
    @Published var query=""
    @Published var sort=0
    @Published var screen=0
    @Published var waiting=false
    @Published var error=""
    var process=Process(), input=Pipe(),output=Pipe()
    var timer:Timer?
    var quitting=false
    var online:Bool{s.online==true}
    var busy:Bool{waiting || s.busy==true}
    var lines:[Line]{s.rows ?? []}
    var current:Line?{lines.first{$0.name==s.selected}}
    var profile:Profile?{s.profiles?.first{$0.id==s.active}}
    var winner:Line?{lines.filter{$0.fresh && ($0.score ?? 0)>0 && $0.ai==true && ($0.rate ?? 0)>0}.max{($0.score ?? 0)<($1.score ?? 0)}}
    var visible:[Line]{
        let ls=lines.filter{query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.kind.localizedCaseInsensitiveContains(query)}
        func key(_ x:Line)->Double{
            if sort==1{return (x.ms ?? 0)>0 ? -Double(x.ms!) : -100000}
            if sort==2{return x.rate ?? -1}
            if sort==3{return -x.cost}
            if x.ms==0{return -500}
            if x.fresh && x.rate==0{return -0.1}
            if let score=x.score {return x.fresh ? Double(score)+100 : Double(score)}
            if x.name==s.selected{return 99}
            return x.ms.map{1/(1+Double($0))} ?? -1
        }
        return ls.sorted{key($0)>key($1)}
    }
    func launch(){
        if process.isRunning{return}
        process=Process();input=Pipe();output=Pipe()
        guard let path=Bundle.main.path(forResource:"bridge",ofType:"py") else {error="缺少本地管理程序";return}
        process.executableURL=URL(fileURLWithPath:"/usr/bin/python3");process.arguments=["-IBS",path]
        process.standardInput=input;process.standardOutput=output;process.standardError=FileHandle.nullDevice
        process.currentDirectoryURL=URL(fileURLWithPath:"/tmp")
        process.terminationHandler={ [weak self] _ in DispatchQueue.main.async {
            guard let self,!self.quitting else{return}
            self.s.online=false;self.waiting=false;self.s.busy=false;self.error="管理进程已停止，请重启应用或恢复代理"
            if SystemRoute.hasCopy {self.restore()}
        }}
        do{try process.run()}catch{self.error="未能启动本机 Python 3，请检查命令行工具";return}
        let stream=output.fileHandleForReading
        DispatchQueue.global(qos:.userInitiated).async{[weak self] in
            var buf=Data()
            while true {
                let more=stream.availableData
                if more.isEmpty{break}
                buf.append(more)
                while let end=buf.firstIndex(of:10){
                    let line=Data(buf[..<end]);buf.removeSubrange(...end)
                    let snap=try? JSONDecoder().decode(Overview.self,from:line)
                    DispatchQueue.main.async {
                        guard let self else{return}
                        self.waiting=false
                        if let snap {self.s=snap;if snap.online==false && snap.busy != true && SystemRoute.hasCopy {self.restore()}}
                        else{self.error="状态数据异常"}
                    }
                }
            }
        }
        timer?.invalidate()
        timer=Timer.scheduledTimer(withTimeInterval:4,repeats:true){[weak self] _ in
            guard let self else{return}
            let current=SystemRoute.active
            if self.mine != current {self.mine=current}
            self.objectWillChange.send()
        }
    }
    func send(_ action:String,_ value:String=""){
        guard process.isRunning else{if action=="start"{launch()};return}
        if busy && !["cancel","quit"].contains(action){return}
        if action != "quit" {waiting=true;error="";if action != "cancel" {task=action}}
        do{
            var d=try JSONEncoder().encode(["action":action,"value":value]);d.append(10)
            try input.fileHandleForWriting.write(contentsOf:d)
        }catch{self.error="无法发送请求";waiting=false}
    }
    func confirm(_ title:String,_ text:String,_ button:String)->Bool{
        let alert=NSAlert();alert.messageText=title;alert.informativeText=text;alert.addButton(withTitle:button);alert.addButton(withTitle:"取消")
        return alert.runModal() == .alertFirstButtonReturn
    }
    func route(){
        if hasCopy {
            if confirm("恢复原来的系统代理？","恢复接管前的网络设置。如果当时使用 Clash Verge，请确保它仍在运行。","恢复"){restore()}
        }else if online && !busy && confirm("让轻舟接管当前网络？","当前网络服务的 HTTP、HTTPS 和 SOCKS 代理将改为 127.0.0.1:17897。现有连接可能短暂重连。建议先验证线路并保留原客户端运行，退出轻舟时将尝试恢复原设置。","接管"){
            do{try SystemRoute.write(enable:true);error=""}catch{self.error=error.localizedDescription}
            mine=SystemRoute.active;hasCopy=SystemRoute.hasCopy
        }
    }
    func restore(){
        do{try SystemRoute.write(enable:false);error=""}catch{self.error=error.localizedDescription}
        mine=SystemRoute.active;hasCopy=SystemRoute.hasCopy
    }
    func change(_ a:String,_ v:String){
        if mine && !confirm("切换当前网络线路？","新连接将使用所选线路，个别连接可能需要重连。","切换"){return}
        send(a,v)
    }
    func shutdown()->Bool{
        if hasCopy {restore();if hasCopy{return false}}
        quitting=true;timer?.invalidate()
        if process.isRunning {send("quit");try? input.fileHandleForWriting.close()}
        return true
    }
}
