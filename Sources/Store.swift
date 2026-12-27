import SwiftUI
import AppKit

enum Overlay: Identifiable {
    case editKey(ScoutKey), test, settings, name, rules, transfer
    var id:Int {switch self {case .editKey(let k):return 100+k.id;case .test:return 1;case .settings:return 2;case .name:return 3;case .rules:return 4;case .transfer:return 5}}
}
final class Desk:ObservableObject {
    @Published var library:Library {didSet { DeskAccent.current=library.accent }}
    @Published var showHome=false {didSet {if !showHome {live.clear()}}}
    @Published var liveEnabled = UserDefaults.standard.object(forKey:"KeyronLiveResponse") as? Bool ?? true {
        didSet {
            if !liveEnabled {live.clear()}
            #if !DESK_TEST
            UserDefaults.standard.set(liveEnabled,forKey:"KeyronLiveResponse")
            #endif
        }
    }
    let live=LiveResponse()
    func chooseAccent(_ value:DeskAccent) {
        guard library.accent != value else{return}
        var next=library;next.appearance=value == .ocean ? nil:value
        do {try persist(next)} catch {self.error=error.localizedDescription}
    }
    func openDevice(_ target:UnitKind) {
        unit=target;showHome=false
    }
    @Published var selected:UUID
    @Published var edit:Tuning
    @Published var unit:UnitKind = .mouse
    @Published var hardware=Hardware()
    @Published var overlay:Overlay?
    @Published var error:String?
    @Published var saved:String?
    @Published var proposedName=""
    @Published var autoProblem:String?
    @Published var keyProblem:String?
    @Published var currentRule:String?
    @Published var mouseAccess=false
    @Published var soleMouse=true
    @Published var mousePage:MousePage = .buttons
    @Published var manualProfile=false
    @Published var mouseEditorOpen=false
    var lastBundle:String?
    var onShowMenu:(()->Void)?
    var onMenuChanged:(()->Void)?
    var onRulesChanged:(()->Void)?
    var rules:AppRules {library.automation ?? AppRules(enabled:false,baseID:library.activeID,items:[])}
    func saveRules(_ value:AppRules) throws {
        var next=library
        next.automation=value
        if !value.enabled || !(value.items.contains{$0.profileID==next.activeID && $0.enabled}) {
            next.activeID=value.baseID
        }
        let follow=isActive && !dirty
        try persist(next,apply:next.activeID != library.activeID)
        manualProfile=false
        if follow {selected=library.activeID;edit=library.active.tuning}
        autoProblem=nil
        refresh()
        onRulesChanged?()
    }
    func handleFocus(_ bundle:String?) {
        if let bundle, !AppRules.ignored.contains(bundle) {lastBundle=bundle}
        guard !manualProfile, let rules=library.automation, rules.enabled else {currentRule=nil;return}
        let follow=isActive && !dirty && overlay==nil && !mouseEditorOpen
        do {
            let id=try Driver.foreground(bundle)
            guard library.profiles.contains(where:{$0.id==id}) else{throw Issue("Профили обновлены. Откройте приложение заново.")}
            if id != library.activeID {
                library.activeID=id
                if follow {selected=id;edit=library.active.tuning}
                saved=nil
                refresh()
            }
            if bundle != "local.keyron.desk" {
                currentRule=rules.items.first{$0.enabled && $0.bundle==bundle}?.name
            }
            autoProblem=nil
        } catch {autoProblem=error.localizedDescription}
    }
    var renameID:UUID?
    var timer:Timer?
    var toast:DispatchWorkItem?
    var profile:Profile {library.profiles.first{$0.id==selected} ?? library.active}
    var isActive:Bool {selected == library.activeID}
    var dirty:Bool {edit != profile.tuning}
    var outOfSync: Bool {hardware.online.contains{!hardware.same($0,library.active.tuning)}}
    var canApply:Bool {dirty || !isActive || outOfSync}
    init(_ initial:Library, monitor:Bool=true) {
        DeskAccent.current=initial.accent
        library=initial;selected=initial.activeID;edit=initial.active.tuning
        if monitor {
            timer=Timer.scheduledTimer(withTimeInterval:3.0,repeats:true){[weak self] _ in
                if NSApp.isActive {self?.refresh()}
            }
        }
    }
    func refresh() {
        let next=Hardware()
        if !(next.rows as NSDictionary).isEqual(hardware.rows as NSDictionary) {hardware=next}
    }
    func tell(_ s:String) {
        toast?.cancel()
        saved=s
        let work=DispatchWorkItem{[weak self] in self?.saved=nil}
        toast=work
        DispatchQueue.main.asyncAfter(deadline:.now()+3.0,execute:work)
    }
    func choose(_ id:UUID) {
        guard id != selected, let p=library.profiles.first(where:{$0.id==id}) else{return}
        if dirty && !confirm("Отменить изменения?","Есть несохранённые изменения в профиле «\(profile.name)».","Отменить изменения"){return}
        selected=id;edit=p.tuning;saved=nil
    }
    func confirm(_ title:String,_ message:String,_ action:String)->Bool {
        let alert=NSAlert();alert.messageText=title;alert.informativeText=message
        alert.addButton(withTitle:"Назад");alert.addButton(withTitle:action)
        return alert.runModal() == .alertSecondButtonReturn
    }
    func persist(_ next:Library,apply:Bool=false) throws {
        try Disk.locked {
            let current=try Disk.load()
            guard current==library else{throw Issue("Профили были изменены в другом окне. Откройте приложение заново.")}
            if apply { try Driver.transact(next.active.tuning,previous:current){try Disk.save(next)} }
            else { try Disk.save(next) }
        }
        library=next
    }
    func apply() {
        var next=library
        guard let i=next.profiles.firstIndex(where:{$0.id==selected}) else{return}
        next.profiles[i].tuning=edit;next.activeID=selected
        do {
            try persist(next,apply:true)
            currentRule=nil
            onRulesChanged?()
            refresh()
            if !edit.programs.isEmpty && !mouseAccess {tell("Сохранено. Для сочетаний нужен доступ")}
            else if edit.mouse.needsEvents && !mouseAccess {tell("Сохранено. Для кнопок и прокрутки нужен доступ")}
            else {tell(hardware.online.count == 2 ? "Профиль применён":(Disk.automatic ? "Сохранено. Ожидаю подключения":"Профиль сохранён"))}
        } catch {self.error=error.localizedDescription}
    }
    func askName(_ id:UUID?=nil) {
        renameID=id
        proposedName=library.profiles.first{$0.id==id}?.name ?? ""
        overlay = .name
    }
    var name:String {proposedName.trimmingCharacters(in:.whitespacesAndNewlines)}
    var nameOK:Bool {
        (1...28).contains(name.count) && !library.profiles.contains{$0.id != renameID && $0.name.caseInsensitiveCompare(name) == .orderedSame}
    }
    func commitName() {
        guard nameOK else{return}
        var next=library
        var newID:UUID?
        if let id=renameID, let i=next.profiles.firstIndex(where:{$0.id==id}){next.profiles[i].name=name}
        else {
            let p=Profile(name:name,symbol:"square.stack.3d.up",tuning:edit)
            next.profiles.append(p);newID=p.id
        }
        overlay=nil
        do {try persist(next);if let id=newID {selected=id};saved=nil}
        catch {self.error=error.localizedDescription}
    }
    func remove(_ p:Profile) {
        guard p.id != library.activeID,confirm("Удалить профиль «\(p.name)»?","Удалятся настройки профиля и связанные с ним правила.","Удалить") else{return}
        var next=library;next.removeProfile(p.id)
        do {try persist(next);if selected==p.id {selected=library.activeID; edit=profile.tuning};saved=nil}
        catch {self.error=error.localizedDescription}
    }
}

extension Desk {
    func previewImport(_ url:URL)throws->ImportPlan {
        guard !dirty,!mouseEditorOpen else{throw Issue("Сохрани или отмени изменения перед импортом.")}
        let snapshot=try SettingsFile.snapshot()
        guard snapshot.library==library else{throw Issue("Состав профилей изменился. Открой приложение заново.")}
        return ImportPlan(fileName:url.lastPathComponent,before:snapshot,after:try SettingsFile.read(url))
    }
    func acceptImport(_ plan:ImportPlan)throws->URL {
        guard !dirty,!mouseEditorOpen,library==plan.before.library else {
            throw Issue("Настройки изменились. Открой предпросмотр заново.")
        }
        let backup=try plan.after.install(replacing:plan.before)
        library=plan.after.library
        selected=library.activeID
        edit=library.active.tuning
        manualProfile=false;currentRule=nil;autoProblem=nil;keyProblem=nil
        refresh()
        onMenuChanged?()
        onRulesChanged?()
        tell("Настройки импортированы")
        return backup
    }
}
