import SwiftUI

let ocean=Color(red:0.035,green:0.40,blue:0.84)
let sea=Color(red:0,green:0.58,blue:0.48)
let dim=Color.secondary
let paper=Color(nsColor:.controlBackgroundColor)
let surface=Color(nsColor:.windowBackgroundColor)
struct Mark:View {
    var body:some View {
        Image(systemName:"paperplane.fill").font(.system(size:21,weight:.semibold)).foregroundStyle(.white)
            .frame(width:42,height:42).background(LinearGradient(colors:[.cyan,ocean],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:13))
    }
}
struct StatusDot:View{
    let active:Bool
    var body:some View{Circle().fill(active ? sea:.orange).frame(width:8,height:8).padding(4).background((active ? sea:Color.orange).opacity(0.10),in:Circle())}
}
struct Flat:ButtonStyle {
    var accent=false
    func makeBody(configuration:Configuration)->some View{Face(config:configuration,accent:accent)}
    struct Face:View {
        let config:Configuration;let accent:Bool
        @Environment(\.isEnabled) var enabled
        var body:some View{config.label.font(.system(size:12,weight:.medium)).padding(.horizontal,12).frame(height:30)
            .foregroundStyle(accent ? Color.white:Color.primary)
            .background(accent ? ocean:Color.primary.opacity(0.065),in:RoundedRectangle(cornerRadius:8))
            .opacity(!enabled ? 0.42:config.isPressed ? 0.68:1)}
    }
}
struct MainScreen:View{
    @ObservedObject var m:Model
    var body:some View{
        HStack(spacing:0){
            sidebar.frame(width:185)
            Divider()
            VStack(spacing:0){
                top.padding(.bottom,16)
                if m.screen==0 {
                    if m.s.profiles?.isEmpty == true { welcome } else { dashboard }
                } else if m.screen==1 { subscriptions }
                else if m.screen==2 { ruleEditor }
                else { preferences }
                Spacer(minLength:0)
                footer
            }.padding(.horizontal,24).padding(.top,18).background(paper)
        }.frame(minWidth:936,minHeight:625).background(surface).tint(ocean)
    }
    var sidebar:some View{
        VStack(alignment:.leading,spacing:6){
            HStack(spacing:11){Mark();VStack(alignment:.leading,spacing:1){Text("轻舟").font(.title2.bold());Text("KITE PROXY").font(.system(size:9,weight:.semibold)).tracking(1.7).foregroundStyle(dim)}}.padding(.horizontal,7).padding(.bottom,27)
            ForEach(0..<4,id:\.self){idx in
                Button{m.screen=idx}label:{
                    HStack(spacing:11){Image(systemName:["square.grid.2x2","tray.full","list.bullet.rectangle","slider.horizontal.3"][idx]).frame(width:17)
                        Text(["节点概览","我的订阅","分流规则","连接设置"][idx]);Spacer()
                    }.font(.system(size:14,weight:.medium)).padding(.horizontal,13).frame(height:38)
                    .background(idx==m.screen ? ocean.opacity(0.12):Color.clear,in:RoundedRectangle(cornerRadius:9))
                    .foregroundStyle(idx==m.screen ? ocean:Color.primary).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Spacer()
            Group{
                Text("本地代理").font(.caption).foregroundStyle(dim)
                Text("127.0.0.1:17897").font(.system(size:12,design:.monospaced)).textSelection(.enabled)
                Divider().padding(.vertical,7)
                HStack{StatusDot(active:m.online);Text(m.online ? "内核运行中":"内核未就绪").font(.callout)}
                Text(m.managed ? (m.mine ? "系统代理已开启":"网络已变化，请刷新"):"系统代理未开启").font(.caption).foregroundStyle(dim)
            }.padding(.horizontal,8)
            Button {m.resetNetwork()} label: {
                Label("刷新网络",systemImage:"arrow.clockwise")
            }.buttonStyle(Flat()).disabled(m.busy || m.profile == nil)
             .help("重启内置内核，清除测速缓存并重新连接当前网络。现有连接会断开。")
             .padding(.top,7).padding(.leading,7)
            Button(m.managed ? "关闭系统代理" : m.online ? "开启系统代理" : m.profile == nil && m.s.profiles != nil ? "添加订阅" : "重试启动"){
                if m.online || m.managed {m.route()}
                else if m.s.profiles?.isEmpty == true {m.screen=1}
                else {m.send("start")}
            }.buttonStyle(Flat(accent:!m.managed)).disabled(m.busy && !m.managed).padding(.leading,7)
        }.padding(.horizontal,14).padding(.top,25).padding(.bottom,22)
    }
    var top:some View{
        HStack{
            VStack(alignment:.leading,spacing:4){
                Text(["节点概览","我的订阅","分流规则","连接设置"][m.screen]).font(.system(size:23,weight:.bold))
                Text("\(m.profile?.title ?? "本机")  ·  \(m.lines.count) 个节点  ·  \(m.profile?.rules ?? 0) 条规则").font(.callout).foregroundStyle(dim)
            }
            Spacer()
            Picker("代理模式",selection:Binding(get:{m.s.mode ?? "rule"},set:{m.change("mode",$0)})){
                Text("规则").tag("rule");Text("全局").tag("global");Text("直连").tag("direct")
            }.pickerStyle(.segmented).labelsHidden().frame(width:198).disabled(!m.online || m.busy)
        }
    }
    func metric(_ label:String,_ value:String)->some View {
        VStack(alignment:.leading,spacing:6){Text(label).font(.system(size:11)).foregroundStyle(.white.opacity(0.72));Text(value).font(.system(size:16,weight:.semibold,design:.rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)}
    }
    var banner:some View{
        ZStack{
            LinearGradient(colors:[Color(red:0.055,green:0.135,blue:0.28),Color(red:0.06,green:0.31,blue:0.54),Color(red:0.025,green:0.45,blue:0.56)],startPoint:.leading,endPoint:.trailing)
            Canvas { context,size in
                for n in 0..<22{
                    var p=Path()
                    let k=CGFloat(n)*4
                    p.move(to:CGPoint(x:size.width*0.39,y:size.height+30+k))
                    p.addCurve(to:CGPoint(x:size.width+10,y:12-k),control1:CGPoint(x:size.width*0.72,y:-70+k),control2:CGPoint(x:size.width*0.77,y:180+k))
                    context.stroke(p,with:.color(Color.cyan.opacity(0.15)),lineWidth:0.7)
                }
            }.accessibilityHidden(true)
            VStack(alignment:.leading,spacing:13){
                HStack{
                    Text(m.s.mode=="direct" ? "当前为直连模式":m.mine ? "正在使用":"轻舟所选节点").font(.system(size:12)).foregroundStyle(.white.opacity(0.8))
                    Spacer()
                    Button{m.send("single")}label:{Label("测当前节点",systemImage:"scope").font(.system(size:11,weight:.medium)).padding(.horizontal,10).padding(.vertical,6).background(.white.opacity(0.15),in:Capsule())}.buttonStyle(.plain).disabled(m.busy || !m.online)
                }
                HStack(alignment:.bottom,spacing:12){
                    VStack(alignment:.leading,spacing:4){
                        Text(m.current.map{"\($0.flag)  \($0.label)"} ?? "等待内核").font(.system(size:22,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.65)
                        Text((m.current?.kind ?? "MIHOMO")+"   ·   "+(m.current.map{String(format:"%.1f× 流量",$0.cost)} ?? "本地运行")).font(.system(size:11,weight:.medium)).foregroundStyle(.white.opacity(0.72))
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    metric("首字节",m.current?.latency ?? "—").frame(width:90,alignment:.leading)
                    metric("下载 MiB/s",m.current?.speed ?? "—").frame(width:90,alignment:.leading)
                    metric("综合评分",m.current?.score.map{String($0)} ?? "—").frame(width:68,alignment:.leading)
                }
            }.padding(.horizontal,20).padding(.bottom,5).foregroundStyle(.white)
        }.frame(height:126).clipShape(RoundedRectangle(cornerRadius:16))
    }
    var dashboard:some View{
        VStack(spacing:0){
            banner
            HStack(spacing:7){
                Image(systemName:"sparkles").foregroundStyle(ocean)
                if let w=m.winner {
                    Text("推荐  \(w.label)  ·  \(w.score ?? 0) 分").lineLimit(1)
                    if w.name != m.s.selected {Button("选用"){m.change("select",w.name)}.buttonStyle(.link).disabled(m.busy || !m.online)}
                }else{
                    Text(m.busy ? "正在处理，请稍候":"测速后推荐近期表现较好的节点，不自动切换").foregroundStyle(dim).lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer()
                if m.busy{ProgressView().controlSize(.small);if ["test","single"].contains(m.task){Button("停止测速"){m.send("cancel")}.buttonStyle(Flat())}}
                else{Button{m.send("test")}label:{Label("智能测速",systemImage:"speedometer")}.buttonStyle(Flat(accent:true)).disabled(!m.online).help("全部节点轻测，最多 6 个节点分别下载 1 MiB 样本")}
            }.font(.callout).frame(height:52)
            Divider()
            HStack(spacing:12){
                Text("节点列表").font(.system(size:15,weight:.semibold))
                Spacer()
                HStack(spacing:5){Image(systemName:"magnifyingglass").foregroundStyle(dim);TextField("搜索节点或协议",text:$m.query).textFieldStyle(.plain)
                    if !m.query.isEmpty{Button{m.query=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain)}
                }.padding(.horizontal,9).frame(width:186,height:28).background(Color.primary.opacity(0.045),in:RoundedRectangle(cornerRadius:8))
                Picker("排序",selection:$m.sort){
                    Text("综合优先").tag(0);Text("响应最快").tag(1);Text("下载最快").tag(2);Text("倍率最低").tag(3)
                }.labelsHidden().frame(width:107)
            }.frame(height:52)
            HStack(spacing:8){
                Text("地区与节点").frame(maxWidth:.infinity,alignment:.leading)
                ForEach(["倍率","首字节","MiB/s","GPT","评分","操作"],id:\.self){label in
                    Text(label).frame(width:width(label))
                }
            }.font(.caption).foregroundStyle(dim).padding(.horizontal,12).padding(.trailing,16).frame(height:30).background(Color.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:7))
            ScrollView{
                LazyVStack(spacing:1){
                    ForEach(m.visible){l in line(l)}
                    if m.visible.isEmpty {Text(m.lines.isEmpty ? m.s.message:"没有匹配的节点").foregroundStyle(dim).padding(.top,32)}
                }
            }
        }
    }
    func width(_ key:String)->CGFloat{["倍率":52,"首字节":82,"MiB/s":70,"GPT":60,"评分":54,"操作":85][key] ?? 60}
    func line(_ n:Line)->some View{
        let isOn=n.name==m.s.selected
        return HStack(spacing:8){
            Text(n.flag).font(.system(size:19))
            VStack(alignment:.leading,spacing:2){
                Text(n.label).font(.system(size:13,weight:.medium)).lineLimit(1)
                HStack(spacing:7){Text(n.kind);if let stamp=n.stamp{Text(Date(timeIntervalSince1970:stamp),style:.time);if !n.fresh{Text("已过期")}}}.font(.system(size:10)).foregroundStyle(dim)
            }.frame(maxWidth:.infinity,alignment:.leading)
            Text(String(format:"%g×",n.cost)).foregroundStyle(dim).frame(width:width("倍率"))
            Text(n.latency).frame(width:width("首字节")).foregroundStyle(n.ms==0 ? .orange:Color.primary)
            Text(n.speed).frame(width:width("MiB/s"))
            Text(n.ai.map{$0 ? "可达":"未确认"} ?? "—").frame(width:width("GPT")).foregroundStyle(n.ai==true ? sea:dim)
            Text(n.score.map{String($0)} ?? "—").fontWeight(.semibold).foregroundStyle((n.score ?? 0)>=75 ? sea:dim).frame(width:width("评分"))
            HStack(spacing:10){
                Button {m.send("single",n.name)}label:{Image(systemName:"speedometer")}.buttonStyle(.plain).foregroundStyle(dim).help("单独深测此节点，不切换主线路").disabled(m.busy || !m.online)
                if isOn {Text("已选").fontWeight(.medium).foregroundStyle(ocean)}
                else {Button("选择"){m.change("select",n.name)}.buttonStyle(.link).disabled(m.busy || !m.online)}
            }.frame(width:width("操作"))
        }.font(.system(size:12)).monospacedDigit().padding(.horizontal,12).frame(height:50)
         .background(isOn ? ocean.opacity(0.075):Color.clear,in:RoundedRectangle(cornerRadius:8))
         .overlay(alignment:.bottom){Divider().opacity(isOn ? 0:0.48)}
         .help(n.name+(n.attempts.map{"  ·  \(n.ok ?? 0)/\($0) 次成功  ·  极差 \(n.jitter ?? 0) ms"} ?? ""))
    }
    var footer:some View{
        VStack(spacing:0){
            Divider()
            HStack(spacing:6){Image(systemName:m.error.isEmpty ? "info.circle":"exclamationmark.triangle").foregroundStyle(m.error.isEmpty ? dim:.orange)
                Text(m.error.isEmpty ? (m.waiting ? "正在处理，请稍候…" : m.s.message):m.error).font(.callout).lineLimit(2).id(m.s.message+m.error)
                Spacer()
                Text("轻舟  0.2").font(.caption).foregroundStyle(dim)
            }.frame(minHeight:44)
        }
    }
    func date(_ t:Double)->String{t>0 ? Date(timeIntervalSince1970:t).formatted(date:.numeric,time:.omitted):"未提供"}
    var welcome:some View {
        VStack(spacing:16) {
            Mark()
            Text("添加第一个订阅").font(.title2.bold())
            Text("使用服务商提供的 HTTPS 地址，轻舟会解析节点和套餐信息。").foregroundStyle(dim)
            Button("前往我的订阅"){m.screen=1}.buttonStyle(Flat(accent:true))
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    var subscriptions:some View{
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                VStack(alignment:.leading,spacing:12) {
                    Label("添加订阅",systemImage:"link").font(.headline)
                    HStack {
                        TextField("订阅名称（选填）",text:$m.subscriptionName).frame(width:150)
                        SecureField("粘贴 HTTPS 订阅链接",text:$m.subscriptionURL)
                        Button("解析并启用"){m.addSubscription()}.buttonStyle(Flat(accent:true))
                            .disabled(m.subscriptionURL.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    }.textFieldStyle(.roundedBorder).controlSize(.large)
                    Text("直连服务商获取 YAML 或分享链接列表。启用后将使用本地分流规则，当前连接可能短暂中断。")
                        .font(.callout).foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
                }.padding(18).background(ocean.opacity(0.06),in:RoundedRectangle(cornerRadius:14))
                ForEach(m.s.profiles ?? []) { p in
                    VStack(alignment:.leading,spacing:12) {
                        HStack {
                            Text(p.title).font(.headline).lineLimit(1)
                            Text("\(p.count) 个节点").foregroundStyle(dim)
                            Spacer()
                            if m.s.active==p.id {
                                Text("当前").foregroundStyle(sea)
                                Button("更新订阅"){
                                    if m.confirm("更新当前订阅？","直连服务商刷新套餐和节点。原节点消失时会选择第一个可用节点。","更新"){m.send("refresh")}
                                }.buttonStyle(Flat())
                            } else {Button("启用订阅"){m.change("switch",p.id)}.buttonStyle(Flat())}
                            Button {
                                if m.confirm("移除该订阅？","删除本地订阅和测速记录。移除当前订阅将切换至剩余订阅，若无剩余则停止内核。","移除"){m.send("remove",p.id)}
                            } label:{Image(systemName:"trash")}.buttonStyle(.plain).foregroundStyle(dim).help("移除订阅")
                        }
                        if p.total>0 {ProgressView(value:min(1,p.used/p.total)).tint(sea)}
                        HStack {
                            Text(p.total>0 ? String(format:"已用 %.2f / %.1f GiB",p.used/1073741824,p.total/1073741824) : "套餐流量未提供")
                            Spacer()
                            Text("到期  "+date(p.expiry))
                            Text("更新  "+date(p.updated))
                        }.font(.callout).foregroundStyle(dim)
                    }.padding(18).background(surface,in:RoundedRectangle(cornerRadius:14))
                }
                Text("流量和到期日来自服务商上次返回的套餐信息。订阅地址和节点凭据保存在本机，请勿分享。").foregroundStyle(dim)
            }.disabled(m.busy || m.s.profiles == nil)
        }
    }
    var ruleEditor:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                HStack {
                    Label("自定义规则",systemImage:"pencil.line").font(.headline)
                    Text("所有订阅共用 · 从上到下首次匹配生效").font(.callout).foregroundStyle(dim)
                    Spacer()
                    Button("撤销编辑"){m.draft=m.s.custom ?? ""}.buttonStyle(Flat())
                    Button("保存并应用"){m.send("rules",m.draft)}.buttonStyle(Flat(accent:true))
                        .disabled(m.draft.utf8.count>32768)
                }.disabled(m.busy || m.s.custom == nil || m.draft==m.s.custom)
                Text("每行一条，格式为 类型,目标,策略。支持 DOMAIN、DOMAIN-SUFFIX、DOMAIN-KEYWORD、IP-CIDR 和 IP-CIDR6。")
                    .font(.callout).foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
                TextEditor(text:$m.draft).font(.system(size:13,design:.monospaced))
                    .scrollContentBackground(.hidden).padding(10).frame(height:136)
                    .background(surface,in:RoundedRectangle(cornerRadius:10))
                    .overlay(RoundedRectangle(cornerRadius:10).stroke(Color.secondary.opacity(0.22)))
                    .disabled(m.busy)
                HStack {
                    Text("插入示例").foregroundStyle(dim)
                    ForEach(["DIRECT","PROXY","REJECT"],id:\.self) { policy in
                        Button(["DIRECT":"直连","PROXY":"代理","REJECT":"拦截"][policy]!+" · "+policy) {
                            if !m.draft.isEmpty && !m.draft.hasSuffix("\n"){m.draft+="\n"}
                            m.draft+="DOMAIN-SUFFIX,example.com,"+policy
                        }.buttonStyle(Flat())
                    }
                }.disabled(m.busy)
                if m.draft.utf8.count>32768 {Text("规则超过 32 KiB").foregroundStyle(.orange)}
                Divider()
                Label("内置规则",systemImage:"list.bullet").font(.headline)
                Text("自定义规则优先。本机、局域网和 .cn 域名直连，其余使用所选节点。保存时会重载内核，仅规则模式生效。")
                    .font(.callout).foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)
                LazyVGrid(columns:[GridItem(.flexible(),alignment:.leading),GridItem(.flexible(),alignment:.leading)],spacing:8) {
                    ForEach(m.s.builtins ?? [],id:\.self) { line in
                        Text(line).font(.system(size:11,design:.monospaced)).textSelection(.enabled)
                    }
                }.padding(14).background(surface,in:RoundedRectangle(cornerRadius:12))
            }.padding(.bottom,14)
        }
    }
    var preferences:some View{
        ScrollView{
            VStack(alignment:.leading,spacing:16){
                section("network","连接验证","通过轻舟的 17897 端口向四个站点发送不带登录信息的 HTTPS 请求。显示首字节时间，HTTP 4xx 表示已连接但站点拒绝该请求。")
                HStack{Button("验证线路"){m.send("check")}.buttonStyle(Flat(accent:true)).disabled(!m.online || m.busy);Text(m.s.health ?? "").font(.callout).fixedSize(horizontal:false,vertical:true).id(m.s.health)}
                Divider()
                section("arrow.clockwise","刷新网络","切换 Wi-Fi、热点或唤醒后连接异常时，点击左侧或菜单栏的「刷新网络」。轻舟会断开旧连接、清除测速结果、重建内核并保留节点和模式。已开启系统代理时会重新应用到当前主网络。")
                section("shield.lefthalf.filled","系统代理","开启后使用本机 HTTP、HTTPS 和 SOCKS 代理。关闭或退出时只清理仍指向轻舟的设置。若当前网络启用了其他代理、PAC 或自动发现，轻舟不会覆盖。")
                section("gauge.with.dots.needle.50percent","如何解读测速","轻测为一次 HTTPS 首字节时间。每行测速图标可独立深测该节点。深测覆盖响应最快的 5 个候选和当前节点，取三次响应的中位数，分别测试 ChatGPT 首页和 1 MiB 样本下载。每轮最多约 6 MiB 下载样本，另计请求开销与套餐倍率。")
                Text("评分权重为请求成功率 40%、首字节 20%、响应波动 10%、样本下载 15%、GPT 可达性 15%。这是短时估计，非带宽上限或账号可用性。推荐结果保留 30 分钟。").font(.callout).foregroundStyle(dim)
                Divider()
                Text("仅监听本机  ·  TUN 关闭  ·  订阅与测试记录保存在本机").foregroundStyle(dim)
            }.frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    func section(_ icon:String,_ title:String,_ content:String)->some View{
        VStack(alignment:.leading,spacing:8){Label(title,systemImage:icon).font(.headline);Text(content).foregroundStyle(dim).lineSpacing(4).fixedSize(horizontal:false,vertical:true)}
    }
}
