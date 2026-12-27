import Foundation

enum AppEffect:String,Codable,CaseIterable {
    case none,smooth,browser
    var title:String {
        switch self {case .none:return "Только профиль";case .smooth:return "Плавная прокрутка";case .browser:return "Назад и вперёд"}
    }
}
struct BindingRule: Codable, Equatable, Identifiable {
    var bundle:String
    var name:String
    var profileID:UUID
    var enabled=true
    var effect:AppEffect = .none
    var id:String { bundle }
}
struct AppRules: Codable, Equatable {
    var enabled:Bool
    var baseID:UUID
    var items:[BindingRule]
    func valid(_ ids:Set<UUID>)->Bool {
        ids.contains(baseID) && items.count<=250 && Set(items.map(\.bundle)).count==items.count &&
        items.allSatisfy{ ids.contains($0.profileID) && !$0.bundle.isEmpty && !$0.name.isEmpty }
    }
    func effect(for bundle:String?) -> AppEffect {
        guard enabled,let bundle else{return .none}
        return items.first{$0.enabled && $0.bundle==bundle}?.effect ?? .none
    }
    static let ignored:Set<String>=["local.keyron.desk","local.keyron.desk.agent","com.apple.dock","com.apple.controlcenter","com.apple.loginwindow","com.apple.notificationcenterui","com.apple.Spotlight","com.apple.WindowManager","com.apple.systemuiserver","com.apple.MenuBarAgent"]
    func target(_ bundle:String?, current:UUID) -> UUID {
        guard enabled,let bundle,!bundle.isEmpty else {return current}
        guard !Self.ignored.contains(bundle) else {return current}
        return items.first{$0.enabled && $0.bundle==bundle}?.profileID ?? baseID
    }
}
extension Library {
    mutating func addSuggestedRules() {
        guard automation == nil else{return}
        let base=active
        func unique(_ title:String) -> String {
            var n=1,varName=title
            while profiles.contains(where:{$0.name==varName}) {n+=1;varName=title+" \(n)"}
            return varName
        }
        let design=profiles.first{$0.name=="Дизайн"} ?? base
        var typing=base.tuning
        typing.interval=min(typing.interval,33_333_333)
        typing.delay=min(typing.delay,380_000_000)
        typing.wheel=min(196608,max(8192,Int(Double(baseline.wheel)*2.5)),Int((Double(typing.wheel)*1.18).rounded()))
        let code=Profile(name:unique("Код и текст"),symbol:"chevron.left.forwardslash.chevron.right",tuning:typing)
        profiles.append(code)
        var message=base.tuning
        message.delay=min(message.delay,430_000_000)
        let chats=Profile(name:unique("Общение"),symbol:"bubble.left.and.bubble.right",tuning:message)
        profiles.append(chats)
        var web=base.tuning
        web.wheel=min(196608,max(8192,Int(Double(baseline.wheel)*2.5)),Int((Double(web.wheel)*1.1).rounded()))
        let browser=Profile(name:unique("Браузер"),symbol:"globe",tuning:web)
        profiles.append(browser)
        automation=AppRules(enabled:true,baseID:base.id,items:[
          BindingRule(bundle:"com.figma.Desktop",name:"Figma",profileID:design.id,effect:.smooth),
          BindingRule(bundle:"com.openai.codex",name:"ChatGPT / Codex",profileID:code.id),
          BindingRule(bundle:"com.google.Chrome",name:"Google Chrome",profileID:browser.id,effect:.browser),
          BindingRule(bundle:"ru.oneme.desktop",name:"MAX",profileID:chats.id),
          BindingRule(bundle:"ru.keepcoder.Telegram",name:"Telegram",profileID:chats.id)
        ])
    }
    mutating func removeProfile(_ p:UUID) {
        guard p != activeID else {return}
        profiles.removeAll{$0.id==p}
        automation?.items.removeAll{$0.profileID==p}
        if automation?.baseID==p {automation?.baseID=activeID}
    }

}
extension Driver {
    // The only foreground information used is the bundle identifier. No window titles or history.
    @discardableResult
    static func foreground(_ bundle:String?, reconnect:Int=0) throws -> UUID {
        try Disk.locked {
            let prev=try Disk.load()
            var next=prev
            if let rules=prev.automation {next.activeID=rules.target(bundle,current:prev.activeID)}
            if next.activeID != prev.activeID {
                try transact(next.active.tuning,previous:prev){try Disk.save(next)}
            } else if reconnect != 0 && Disk.automatic {
                try transact(next.active.tuning,previous:prev,mask:reconnect)
            }
            return next.activeID
        }
    }
}
