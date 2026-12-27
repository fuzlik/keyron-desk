import Foundation
import Darwin

enum UnitKind: String, CaseIterable {
    case mouse, keyboard
    var mask: Int { self == .mouse ? 1 : 2 }
    var name: String { self == .mouse ? "Мышь" : "Клавиатура" }
    var model: String { self == .mouse ? "KRN WM-T08-1" : "KEYRON Scout G953" }
    var icon: String { self == .mouse ? "computermouse" : "keyboard" }
}
let macSwap = ["226":227, "227":226, "230":231, "231":230]
let keyList: [(Int,String)] = [(226,"Левый Alt"),(227,"Win"),(230,"Правый Alt"),(231,"Правый Win"),(224,"Левый Ctrl"),(228,"Правый Ctrl"),(225,"Левый Shift"),(229,"Правый Shift"),(57,"Caps Lock"),(41,"Esc"),(42,"Backspace"),(76,"Delete"),(74,"Home"),(77,"End"),(75,"Page Up"),(78,"Page Down"),(80,"←"),(79,"→"),(82,"↑"),(81,"↓")]
func keyName(_ number: Int) -> String {
    [226:"⌥ Option",227:"⌘ Command",230:"⌥ Option (правый)",231:"⌘ Command (правый)",224:"⌃ Control",228:"⌃ Control (правый)",225:"⇧ Shift",229:"⇧ Shift (правый)"][number] ?? keyList.first{$0.0==number}?.1 ?? "Код \(number)"
}

struct Issue: LocalizedError {
    let errorDescription: String?
    init(_ text:String) {errorDescription=text}
}
struct Tuning: Codable, Equatable {
    var pointer = 45056
    var wheel = 20480
    var buttons = 2
    var interval = 83_333_333
    var delay = 1_133_333_333
    var mapping = macSwap
    var keyPrograms:[String:KeyProgram]?
    private var mouseOptions:MouseOptions?
    var mouse:MouseOptions {
        get {mouseOptions ?? MouseOptions()}
        set {mouseOptions = newValue == MouseOptions() ? nil : newValue}
    }
    var effectivePointer:Int {mouse.acceleration ? pointer : -1}
    func valid() -> Bool {
        return mouse.valid && (0...196608).contains(pointer) && (0...196608).contains(wheel) &&
          (0...2).contains(buttons) && (15_000_000...2_000_000_000).contains(interval) &&
          (100_000_000...3_000_000_000).contains(delay) &&
          keysValid
    }
    mutating func copy(_ unit:UnitKind, from v:Tuning) {
        if unit == .mouse {pointer=v.pointer; wheel=v.wheel; buttons=v.buttons; mouse=v.mouse}
        else {interval=v.interval; delay=v.delay; mapping=v.mapping; keyPrograms=v.keyPrograms}
    }
    func items(_ unit:UnitKind) -> [(String, NSObject)] {
        if unit == .mouse {return [("pointer",NSNumber(value:effectivePointer)),("wheel",NSNumber(value:wheel)),("buttons",NSNumber(value:buttons))]}
        return [("interval",NSNumber(value:interval)),("delay",NSNumber(value:delay)),("mapping",mapping as NSDictionary)]
    }
}
struct Profile: Codable, Equatable, Identifiable {
    var id=UUID()
    var name:String
    var symbol:String
    var tuning:Tuning
}
enum DeskAccent:String,Codable,CaseIterable {
    case ocean,iris,rose,amber,mint
    var name:String {
        switch self {case .ocean:return "Синий";case .iris:return "Фиолетовый";case .rose:return "Розовый";case .amber:return "Янтарный";case .mint:return "Мятный"}
    }
    static var current=DeskAccent.ocean
}
struct Library: Codable, Equatable {
    var appearance:DeskAccent?
    var accent:DeskAccent {appearance ?? .ocean}
    var baseline:Tuning
    var profiles:[Profile]
    var automation:AppRules?
    var menuBarEnabled:Bool?
    var showsMenu:Bool {menuBarEnabled ?? true}
    var needsBackground:Bool { showsMenu || automation?.enabled == true || active.tuning.mouse.needsEvents || !active.tuning.programs.isEmpty }
    var activeID:UUID
    var active:Profile {profiles.first{$0.id==activeID} ?? profiles[0]}
    init(_ baseline:Tuning) {
        self.baseline=baseline
        var design=baseline
        design.pointer=Int(Double(baseline.pointer)*0.8)
        design.wheel=Int(Double(baseline.wheel)*0.9)
        design.interval=50_000_000; design.delay=500_000_000
        var text=baseline
        text.interval=33_333_333; text.delay=416_666_667
        text.wheel=min(196608,Int(Double(baseline.wheel)*1.25))
        profiles=[Profile(name:"Основной",symbol:"slider.horizontal.3",tuning:baseline),
                  Profile(name:"Дизайн",symbol:"pen.tip",tuning:design),
                  Profile(name:"Текст",symbol:"text.cursor",tuning:text)]
        activeID=profiles[0].id
    }
    var valid:Bool {
        profiles.contains{$0.id==activeID} && Set(profiles.map{$0.id}).count==profiles.count &&
        (automation?.valid(Set(profiles.map{$0.id})) ?? true) && baseline.valid() && profiles.allSatisfy{ $0.tuning.valid() && !$0.name.isEmpty }
    }
}
struct Hardware {
    let rows: [String:NSDictionary]
    init(_ rows: [String:NSDictionary] = KDRead().mapValues{ $0 as NSDictionary }){ self.rows=rows }
    func row(_ unit:UnitKind) -> NSDictionary? { rows[unit.rawValue] }
    func connected(_ unit:UnitKind) -> Bool {row(unit)?["id"] != nil}
    var online:[UnitKind]{UnitKind.allCases.filter{connected($0)}}
    func initial() -> Tuning {
        var t=Tuning()
        if let m=row(.mouse) {
            if let value=m["pointer"] as? Int {
                if value == -1 {t.mouse.acceleration=false}
                else {t.pointer=value}
            }
            t.wheel=m["wheel"] as? Int ?? t.wheel
            t.buttons=m["buttons"] as? Int ?? t.buttons
        }
        if let k=row(.keyboard) {
            t.interval=k["interval"] as? Int ?? t.interval
            t.delay=k["delay"] as? Int ?? t.delay
            if let map=k["mapping"] as? [String:Int] { t.mapping=map }
        }
        return t
    }
    func same(_ unit:UnitKind,_ tune:Tuning)-> Bool {
        guard let r=row(unit) else{return false}
        return tune.items(unit).allSatisfy{ field,value in
            if field == "mapping", let map=r[field] as? [String:Int], map==tune.runtimeMap {return true}
            return value.isEqual(r[field])
        }
    }
}
enum Disk {
    #if DESK_TEST
    static let directory = FileManager.default.temporaryDirectory.appendingPathComponent("KeyronTests-" + UUID().uuidString)
    #else
    static let directory = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Keyron Desk", isDirectory:true)
    #endif
    static let manual=directory.appendingPathComponent("manual-only")
    static var automatic:Bool { !FileManager.default.fileExists(atPath:manual.path) }
    static func automatic(_ value:Bool) throws {
        try locked {try setRestoreLocked(value)}
    }
    static func setRestoreLocked(_ value:Bool)throws {
        if value==automatic {return}
        if value {try FileManager.default.removeItem(at:manual)}
        else {try Data().write(to:manual,options:.atomic)}
    }
    static let file=directory.appendingPathComponent("profiles.json")
    static func locked<T>(_ action:() throws -> T) throws -> T {
        try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let fd=open(directory.appendingPathComponent("profile.lock").path,O_CREAT|O_RDWR,0o600)
        guard fd >= 0 else {throw Issue("Папка профилей недоступна.")}
        defer {close(fd)}
        guard flock(fd,LOCK_EX)==0 else{throw Issue("Профиль занят. Попробуйте ещё раз.")}
        defer {flock(fd,LOCK_UN)}
        return try action()
    }
    static func load(_ url:URL=file)throws -> Library {
        let value=try JSONDecoder().decode(Library.self,from:Data(contentsOf:url))
        guard value.valid else{throw Issue("Проверьте файл profiles.json. Он не был изменён.")}
        return value
    }
    static func save(_ lib:Library,_ url:URL=file) throws {
        guard lib.valid else{throw Issue("Недопустимые параметры профиля.")}
        let encoder=JSONEncoder();encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
        try encoder.encode(lib).write(to:url,options:.atomic)
    }
    static func openLibrary(suggestRulesOnCreate:Bool=false) throws -> Library {
        try locked {
            if FileManager.default.fileExists(atPath:file.path){return try load()}
            var lib=Library(Hardware().initial())
            if suggestRulesOnCreate {lib.addSuggestedRules()}
            try save(lib)
            return lib
        }
    }
}
enum Driver {
    typealias Change = (String,NSNumber,String,NSObject,NSObject)
    static func transact(_ settings:Tuning, previous:Library, mask:Int=3, pointerOnly:Bool=false,
                         commit:() throws -> Void = {}) throws {
        guard settings.valid() else {throw Issue("Некорректные значения настроек.")}
        let h=Hardware()
        var changes=[Change]()
        for unit in UnitKind.allCases where mask & unit.mask != 0 {
            guard let rec=h.row(unit) else {
                if pointerOnly {throw Issue("Мышь отключена.")}
                continue
            }
            guard let id=rec["id"] as? NSNumber else {throw Issue("Подключены два одинаковых устройства. Отключите одно из них.")}
            for (field,new) in settings.items(unit) {
                if pointerOnly && field != "pointer" {continue}
                guard let old=rec[field] as? NSObject else {throw Issue("Недоступен параметр \(field) у \(unit.model).")}
                if old.isEqual(new){continue}
                if field=="mapping" {
                    let allowed=[[:],macSwap,previous.baseline.mapping,previous.active.tuning.mapping,previous.active.tuning.runtimeMap]
                    guard rec["custom"] == nil, let map=old as? [String:Int], allowed.contains(map) else {
                        throw Issue("На KEYRON есть другие назначения клавиш. Сохраните их или уберите перед применением профиля.")
                    }
                }
                changes.append((unit.rawValue,id,field,old,new))
            }
        }
        var written=[Change]()
        do {
            for c in changes {
                written.append(c)
                guard KDSet(c.0,c.1,c.2,c.4) else {throw Issue("macOS не приняла настройку «\(c.2)». Проверьте подключение устройства.")}
            }
            if !written.isEmpty {
                let fresh=Hardware()
                for c in written {
                    guard let info=fresh.rows[c.0],info["id"] as? NSNumber==c.1,c.4.isEqual(info[c.2]) else{throw Issue("Устройство отключилось при проверке. Повторите применение.")}
                }
            }
            try commit()
        } catch {
            var failed=false
            for c in written.reversed() {
                if !KDSet(c.0,c.1,c.2,c.3){failed=true}
            }
            if failed {throw Issue("Не удалось вернуть часть параметров. Проверьте подключение и повторите применение.")}
            throw error
        }
    }
    static func restore(mask:Int) -> Int32 {
        do {
            return try Disk.locked {
                guard Disk.automatic else{return 0}
                let lib=try Disk.load()
                var code:Int32=0
                for unit in UnitKind.allCases where mask == 0 || (unit.mask & mask != 0) {
                    do {try transact(lib.active.tuning, previous:lib, mask:unit.mask)}
                    catch {code=1}
                }
                return code
            }
        } catch {return 2}
    }
}
