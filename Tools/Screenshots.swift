// Render the production view using fictional data. Never launch a core or import a subscription.
import AppKit
import SwiftUI

@main struct Screenshots {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory:true)
        try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
        let now = Date().timeIntervalSince1970
        let demo: [(String,String,Double,Int,Double?,Int?)] = [
            ("日本 · 东京 01","TROJAN",1,241,11.35,96),
            ("美国 · 西雅图 02","VLESS",1.2,382,9.40,92),
            ("新加坡 · 中区 03","HYSTERIA2",0.8,275,8.76,89),
            ("韩国 · 首尔 01","TROJAN",1,346,6.51,87),
            ("德国 · 法兰克福 01","SS",1.5,533,5.19,79),
            ("英国 · 伦敦 02","ANYTLS",1,570,4.64,76),
            ("法国 · 巴黎 01","VLESS",1,619,nil,nil),
            ("加拿大 · 温哥华 01","TROJAN",1,667,nil,nil)
        ]
        let model = Model()
        model.mine=false;model.managed=false
        let rows = demo.map { d in
            Line(name:d.0,kind:d.1,cost:d.2,ms:d.3,ok:3,attempts:3,rate:d.4,ai:d.4 == nil ? nil:true,score:d.5,stamp:now-60,jitter:21)
        }
        model.s = Overview(online:true,busy:false,mode:"rule",active:"demo",selected:rows[1].name,health:"知乎 81ms   ·   菜鸟 46ms   ·   GitHub 517ms   ·   ChatGPT 693ms",rows:rows,profiles:[
            Profile(id:"demo",title:"日常网络",count:rows.count,rules:14,used:21474836480,total:107374182400,expiry:now+90*86400,updated:now-86400),
            Profile(id:"other",title:"备用线路",count:6,rules:14,used:8589934592,total:53687091200,expiry:now+180*86400,updated:now-86400)
        ],message:"演示数据  ·  未连接真实订阅")
        model.draft = "DOMAIN-SUFFIX,example.org,PROXY\nDOMAIN,ads.example.net,REJECT"
        model.s.custom = model.draft
        model.s.builtins = [
            "DOMAIN,localhost,DIRECT", "DOMAIN-SUFFIX,local,DIRECT",
            "IP-CIDR,127.0.0.0/8,DIRECT,no-resolve", "IP-CIDR,10.0.0.0/8,DIRECT,no-resolve",
            "IP-CIDR,172.16.0.0/12,DIRECT,no-resolve","IP-CIDR,192.168.0.0/16,DIRECT,no-resolve",
            "IP-CIDR,169.254.0.0/16,DIRECT,no-resolve","IP-CIDR6,::1/128,DIRECT,no-resolve",
            "IP-CIDR6,fc00::/7,DIRECT,no-resolve","IP-CIDR6,fe80::/10,DIRECT,no-resolve",
            "DOMAIN-SUFFIX,cn,DIRECT", "MATCH,PROXY"]
        for (page,filename) in ["overview","profiles","rules","settings"].enumerated() {
            model.screen=page
            // Leave space for all eight sample rows, including the last row's timestamp.
            let size = NSSize(width:1024,height:page == 0 ? 814 : 704)
            let w = NSWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:[.borderless],backing:.buffered,defer:false)
            w.appearance=NSAppearance(named:.aqua)
            w.isReleasedWhenClosed=false
            let v = NSHostingView(rootView:MainScreen(m:model))
            w.contentView=v
            w.setContentSize(size)
            v.frame=NSRect(origin:.zero,size:size)
            w.layoutIfNeeded()
            RunLoop.current.run(until:Date().addingTimeInterval(0.25))
            v.layoutSubtreeIfNeeded()
            v.displayIfNeeded()
            // Render at 2x even when the active display uses a 1x backing scale.
            guard let image = NSBitmapImageRep(bitmapDataPlanes:nil,
                pixelsWide:Int(size.width)*2, pixelsHigh:Int(size.height)*2,
                bitsPerSample:8, samplesPerPixel:4, hasAlpha:true, isPlanar:false,
                colorSpaceName:.deviceRGB, bytesPerRow:0, bitsPerPixel:0)
            else { fatalError("Bitmap not available") }
            image.size = size
            v.cacheDisplay(in:v.bounds,to:image)
            try image.representation(using:.png,properties:[:])!.write(to:out.appendingPathComponent(filename+".png"))
            w.close()
        }
    }
}
