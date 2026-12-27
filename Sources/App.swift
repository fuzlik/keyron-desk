import SwiftUI
import AppKit
@main struct KeyronDesk {
    static func main() {
        if CommandLine.arguments.dropFirst().first == "--version" {
            print("Keyron Desk", Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown")
            return
        }
        let app=NSApplication.shared
        let delegate=Delegate()
        app.delegate=delegate
        app.setActivationPolicy(CommandLine.arguments.contains("--background") ? .accessory:.regular)
        withExtendedLifetime(delegate){app.run()}
    }
}
final class Delegate:NSObject,NSApplicationDelegate,NSWindowDelegate {
    var window:NSWindow!
    var desk:Desk!
    var focus:AppFocus?
    var tray:TrayController?
    func applicationDidFinishLaunching(_ notification:Notification) {
        do {desk=Desk(try Disk.openLibrary(suggestRulesOnCreate:true));desk.showHome=true}
        catch {
            let alert=NSAlert(error:error)
            alert.runModal();NSApp.terminate(nil);return
        }
        let menu=NSMenu()
        let main=NSMenu()
        let item=NSMenuItem()
        menu.addItem(item);menu.setSubmenu(main,for:item)
        let quick=main.addItem(withTitle:"Быстрые настройки",action:#selector(showTray),keyEquivalent:"k")
        quick.keyEquivalentModifierMask=[.command,.shift]
        quick.target=self
        main.addItem(withTitle:"Настройки…",action:#selector(showOptions),keyEquivalent:",").target=self
        main.addItem(.separator())
        main.addItem(withTitle:"Скрыть Keyron Desk",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        main.addItem(withTitle:"Завершить Keyron Desk",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let f=menu.addItem(withTitle:"Профиль",action:nil,keyEquivalent:"")
        let profile=NSMenu(title:"Профиль");menu.setSubmenu(profile,for:f)
        profile.addItem(withTitle:"Обзор устройств",action:#selector(showHome),keyEquivalent:"0").target=self
        profile.addItem(withTitle:"Новый профиль…",action:#selector(createProfile),keyEquivalent:"n").target=self
        profile.addItem(withTitle:"Применить",action:#selector(apply),keyEquivalent:"s").target=self
        profile.addItem(withTitle:"Перенос настроек…",action:#selector(showTransfer),keyEquivalent:"").target=self
        profile.addItem(.separator())
        profile.addItem(withTitle:"Закрыть окно",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        let e=menu.addItem(withTitle:"Правка",action:nil,keyEquivalent:"")
        let edit=NSMenu(title:"Правка");menu.setSubmenu(edit,for:e)
        for (name,key,selector) in [("Отменить","z","undo:"),("Повторить","Z","redo:"),("Вырезать","x","cut:"),("Копировать","c","copy:"),("Вставить","v","paste:"),("Выбрать всё","a","selectAll:")] {
            edit.addItem(withTitle:name,action:NSSelectorFromString(selector),keyEquivalent:key)
        }
        NSApp.mainMenu=menu
        window=DeskWindow(contentRect:NSRect(x:0,y:0,width:1070,height:728),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        (window as? DeskWindow)?.ownerDesk=desk
        window.title="Keyron Desk";window.titleVisibility = .hidden;window.titlebarAppearsTransparent=true
        window.isMovableByWindowBackground=true
        window.isReleasedWhenClosed=false
        window.contentView=NSHostingView(rootView:Root(desk:desk))
        window.minSize=NSSize(width:900,height:682)
        window.delegate=self
        window.center()
        window.setFrameAutosaveName("KeyronDeskWindow")
        tray=TrayController(desk:desk){[weak self] destination in self?.navigate(destination)}
        desk.onMenuChanged={ [weak self] in self?.tray?.sync() }
        desk.onShowMenu={ [weak self] in self?.showTray() }
        focus=AppFocus(desk)
        focus?.start()
        if !CommandLine.arguments.contains("--background") {showWindow()}
    }
    @objc func showTray(){
        if desk.library.showsMenu {tray?.toggle()} else {showOptions()}
    }
    func navigate(_ destination:TrayDestination) {
        if destination == .quit {NSApp.terminate(nil);return}
        showWindow()
        guard desk.overlay==nil, !desk.mouseEditorOpen, window.attachedSheet==nil else{return}
        switch destination {
        case .mouse:desk.openDevice(.mouse)
        case .keyboard:desk.openDevice(.keyboard)
        case .rules:desk.overlay = .rules
        case .options:desk.overlay = .settings
        case .main:desk.showHome=true
        case .quit:break
        }
    }
    func showWindow() {
        NSApp.setActivationPolicy(.regular)
        if window.isMiniaturized {window.deminiaturize(nil)}
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        desk.refresh()
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        showWindow()
        return false
    }
    func windowWillClose(_ notification:Notification) {
        if desk.library.needsBackground {NSApp.setActivationPolicy(.accessory)}

    }
    @objc func showHome(){navigate(.main)}
    @objc func createProfile(){if desk.overlay == nil { desk.askName() }}
    @objc func apply(){if desk.overlay == nil && desk.canApply {desk.apply()}}
    @objc func showTransfer(){if desk.overlay==nil && !desk.mouseEditorOpen {showWindow();desk.overlay = .transfer}}
    @objc func showOptions(){if desk.overlay == nil {desk.overlay = .settings}}
    func windowShouldClose(_ sender:NSWindow)->Bool {
        guard desk.dirty else{return true}
        let yes=desk.confirm("Закрыть без сохранения?","Изменения профиля «\(desk.profile.name)» будут потеряны.","Закрыть")
        if yes {desk.edit=desk.profile.tuning}
        return yes
    }
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        if let window, !windowShouldClose(window) {return .terminateCancel}
        return .terminateNow
    }
    func applicationWillTerminate(_ note:Notification) {tray?.remove();focus?.shutdown()}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {!(desk?.library.needsBackground ?? false)}
}
