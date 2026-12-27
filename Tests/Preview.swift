import AppKit
import SwiftUI
@main struct Preview {
 static let batteries:[UnitKind:Int]=[.keyboard:85,.mouse:75]
 static func draw<V:View>(_ v:V, _ size:NSSize, _ name:String, dark:Bool=false) {
    let win=NSWindow(contentRect:NSRect(origin:.zero,size:size),styleMask:[.borderless],backing:.buffered,defer:false)
    win.appearance=NSAppearance(named:dark ? .darkAqua:.aqua)
    let view=NSHostingView(rootView:v)
    win.contentView=view
    let actual = name=="rules" || name.hasPrefix("transfer") || name.hasPrefix("tray") || name.hasPrefix("key-") ? view.fittingSize : size
    win.setContentSize(actual)
    view.frame=NSRect(origin:.zero,size:actual)
    view.layoutSubtreeIfNeeded()
    win.displayIfNeeded()
    let rep=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
    view.cacheDisplay(in:view.bounds,to:rep)
    try! rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build/\(name).png"))
 }
 static func main() throws {
    _=NSApplication.shared
    // Always use the simulated device layer and synthetic profiles for screenshots.
    let defaults=Tuning()
    for unit in UnitKind.allCases {
        var fields:[String:NSObject]=["id":NSNumber(value:unit.mask)]
        for (field,val) in defaults.items(unit) { fields[field]=val }
        KDTestSetDevice(unit.rawValue,fields)
    }
    var lib=Library(defaults)
    lib.addSuggestedRules()
    let d=Desk(lib,monitor:false)
    d.mouseAccess=true
    d.liveEnabled=true
    let power=ChargeMonitor()
    power.set(Preview.batteries,for:d.hardware)
    let tray=TrayView(desk:d,power:power){_ in}
    draw(tray,NSSize(width:350,height:490),"tray",dark:true)
    draw(tray,NSSize(width:350,height:490),"tray-light")
    draw(AppRulesSheet(desk:d,draft:d.rules).foregroundStyle(Color.ink).tint(Color.accent).background(DeskBackdrop(accent:d.library.accent)),NSSize(width:665,height:620),"rules")
    let snapshot=SettingsFile(lib,restore:true)
    let plan=ImportPlan(fileName:"Keyron-Settings.json",before:snapshot,after:snapshot)
    draw(TransferSheet(desk:d).foregroundStyle(Color.ink).background(DeskBackdrop(accent:d.library.accent)),NSSize(width:530,height:550),"transfer",dark:true)
    draw(TransferSheet(desk:d,plan:plan).foregroundStyle(Color.ink).background(DeskBackdrop(accent:d.library.accent)),NSSize(width:530,height:550),"transfer-preview")
    d.showHome=true
    draw(Root(desk:d),NSSize(width:1000,height:705),"home",dark:true)
    d.library.appearance = lib.accent == .mint ? nil:.mint
    draw(Root(desk:d),NSSize(width:900,height:682),"home-light")
    d.library.appearance=lib.appearance
    d.showHome=false
    d.mousePage = .pointer
    draw(Root(desk:d),NSSize(width:978,height:700),"mouse")
    d.mousePage = .scroll
    draw(Root(desk:d),NSSize(width:894,height:666),"scroll")
    d.mousePage = .buttons
    draw(Root(desk:d),NSSize(width:978,height:700),"buttons",dark:true)
    draw(Root(desk:d),NSSize(width:894,height:666),"buttons-light")
    d.unit = .keyboard
    draw(Root(desk:d),NSSize(width:978,height:700),"keyboard",dark:true)
    draw(Root(desk:d),NSSize(width:900,height:682),"keyboard-light")
    let key=ScoutKey.byCode[75]!
    for mode in KeyMode.allCases {
        var t=d.edit
        switch mode {
        case .key:break
        case .media:t.assign(key,to:MediaKey.play.usage)
        case .shortcut:t.assign(key,program:KeyProgram(steps:[KeyStep(chord:MouseShortcut())]))
        case .macro:t.assign(key,program:KeyProgram(name:"Скопировать всё",steps:[KeyStep(chord:MouseShortcut(0)),KeyStep(chord:MouseShortcut(8))]))
        }
        let v=KeyEditor(key:key,tuning:t){_ in}.foregroundStyle(Color.ink).background(DeskBackdrop(accent:d.library.accent)).tint(Color.accent)
        draw(v,NSSize(width:580,height:540),"key-"+mode.rawValue,dark:mode == .macro || mode == .key)
    }
 }
}
