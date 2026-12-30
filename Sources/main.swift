import AppKit
import SwiftUI
signal(SIGPIPE,SIG_IGN)
final class Delegate:NSObject,NSApplicationDelegate,NSMenuDelegate,NSWindowDelegate{
    let model=Model()
    var win:NSWindow!
    var tray:NSStatusItem!
    func applicationDidFinishLaunching(_ notification:Notification){
        win=NSWindow(contentRect:NSRect(x:0,y:0,width:1010,height:708),styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
        win.title="轻舟 · Kite Proxy"
        win.titlebarAppearsTransparent=true
        win.isReleasedWhenClosed=false
        win.delegate=self
        win.contentView=NSHostingView(rootView:MainScreen(m:model))
        win.setContentSize(NSSize(width:1010,height:708));win.center()
        tray=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        tray.button?.image=NSImage(systemSymbolName:"paperplane.fill",accessibilityDescription:"轻舟")
        tray.button?.toolTip="轻舟 · Kite Proxy"
        let menu=NSMenu()
        menu.delegate=self;tray.menu=menu
        let appmenu=NSMenu(),appItem=NSMenuItem()
        appmenu.addItem(appItem)
        let sub=NSMenu();appItem.submenu=sub
        sub.addItem(withTitle:"显示轻舟",action:#selector(show),keyEquivalent:"0").target=self
        sub.addItem(withTitle:"关闭窗口",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        sub.addItem(withTitle:"退出轻舟",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let edit=NSMenuItem();appmenu.addItem(edit)
        let em=NSMenu(title:"编辑");edit.submenu=em
        for (str,sel,key) in [("复制","copy:","c"),("粘贴","paste:","v"),("剪切","cut:","x"),("全选","selectAll:","a")]{em.addItem(withTitle:str,action:NSSelectorFromString(sel),keyEquivalent:key)}
        NSApp.mainMenu=appmenu
        show();model.launch()
    }
    func menuNeedsUpdate(_ menu:NSMenu){
        menu.removeAllItems()
        menu.addItem(withTitle:model.mine ? "轻舟 · 系统代理":"轻舟 · 独立运行",action:nil,keyEquivalent:"")
        menu.addItem(withTitle:model.current?.label ?? "未就绪",action:nil,keyEquivalent:"")
        menu.addItem(.separator())
        menu.addItem(withTitle:"显示窗口",action:#selector(show),keyEquivalent:"").target=self
        if model.online && !model.busy{menu.addItem(withTitle:"智能测速",action:#selector(test),keyEquivalent:"").target=self}
        if model.profile != nil && !model.busy {menu.addItem(withTitle:"刷新网络",action:#selector(refresh),keyEquivalent:"r").target=self}
        if model.managed || (model.online && !model.busy){menu.addItem(withTitle:model.managed ? "关闭系统代理":"开启系统代理…",action:#selector(route),keyEquivalent:"").target=self}
        menu.addItem(.separator())
        menu.addItem(withTitle:"退出轻舟",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
    }
    @objc func show(){NSApp.activate(ignoringOtherApps:true);win.makeKeyAndOrderFront(nil)}
    @objc func test(){show();model.screen=0;model.send("test")}
    @objc func refresh(){model.resetNetwork()}
    @objc func route(){show();model.route()}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{show();return true}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply{
        if model.shutdown(){return .terminateNow}
        show();return .terminateCancel
    }
}
let app=NSApplication.shared
let delegate=Delegate()
app.delegate=delegate
app.setActivationPolicy(.regular)
app.run()
