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
    var custom:String?;var builtins:[String]?
    var rows:[Line]?;var profiles:[Profile]?;var message:String="正在连接本地内核…"
}
final class Model: ObservableObject {
    @Published var s=Overview()
    @Published var mine=SystemRoute.active
    @Published var managed=false
    @Published var subscriptionURL=""
    @Published var subscriptionName=""
    @Published var draft=""
    private var ready=false
    private var resetting=false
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
        guard let path=Bundle.main.url(forAuxiliaryExecutable:"KiteBridge") else {error="缺少本地管理程序";return}
        process.executableURL=path
        process.standardInput=input;process.standardOutput=output;process.standardError=FileHandle.nullDevice
        process.currentDirectoryURL=URL(fileURLWithPath:"/tmp")
        process.terminationHandler={ [weak self] _ in DispatchQueue.main.async {
            guard let self,!self.quitting else{return}
            self.s.online=false;self.waiting=false;self.s.busy=false;self.error="管理进程已停止，请重试启动"
            if self.managed {self.disableProxy()}
            self.s.profiles=nil;self.s.active=nil;self.resetting=false
        }}
        do{try process.run(); waiting=true; error=""}catch{self.error="内置管理程序启动失败，请重新安装应用";return}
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
                        if let snap {self.receive(snap)}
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
        guard process.isRunning else{ready=false;launch();return}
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
    func receive(_ snap:Overview) {
        let previous=s.active
        s=snap
        if !ready, let profiles=snap.profiles {
            ready=true
            managed=SystemRoute.owner != nil
            draft=snap.custom ?? ""
            if profiles.isEmpty {screen=1}
        }
        if previous != snap.active {query=""}
        guard snap.busy != true else{return}
        if task=="add", snap.active != nil, snap.active != originalID {
            subscriptionURL="";subscriptionName="";screen=0
        }
        if snap.profiles?.isEmpty==true && task=="remove" {screen=1}
        if managed && !online {disableProxy()}
        else if resetting && managed && online {applyProxy(true)}
        resetting=false
        task=""
    }
    private var originalID:String?
    func addSubscription(){
        let input=["title":subscriptionName,"url":subscriptionURL]
        guard let data=try? JSONEncoder().encode(input) else{return}
        originalID=s.active
        send("add",String(decoding:data,as:UTF8.self))
    }
    func resetNetwork(){
        guard !busy else{return}
        resetting=true
        send("reset")
    }
    func route(){
        if managed {disableProxy()}
        else if online && !busy && confirm("开启系统代理？","将当前网络的 HTTP、HTTPS、SOCKS 指向 127.0.0.1:17897。刷新网络时会将轻舟代理切换到当前主网络。退出时只关闭轻舟的代理。","开启"){
            applyProxy(true)
        }
    }
    func applyProxy(_ enable:Bool){
        do{try SystemRoute.write(enable:enable);error=""}catch{self.error=error.localizedDescription}
        mine=SystemRoute.active
        managed=SystemRoute.owner != nil
    }
    func disableProxy(){applyProxy(false)}
    func change(_ a:String,_ v:String){
        if mine && !confirm("切换当前网络线路？","新连接将使用所选线路，个别连接可能需要重连。","切换"){return}
        send(a,v)
    }
    func shutdown()->Bool{
        if managed {disableProxy();if managed{return false}}
        quitting=true;timer?.invalidate()
        if process.isRunning {send("quit");try? input.fileHandleForWriting.close()}
        return true
    }
}
