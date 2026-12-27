import Foundation
enum RuleTests {
 static func run() throws {
    func connect(_ unit:UnitKind, _ t:Tuning){
        var fields:[String:NSObject]=["id":NSNumber(value:unit.mask)]
        for (f,n) in t.items(unit){fields[f]=n}
        KDTestSetDevice(unit.rawValue,fields)
    }
    var lib=Library(Tuning())
    lib.activeID=lib.profiles[1].id
    let base=lib.active
    let oldProfiles=lib.profiles
    lib.addSuggestedRules()
    let seeded=lib
    lib.addSuggestedRules()
    precondition(lib==seeded && Array(lib.profiles.prefix(3))==oldProfiles)
    let rules=lib.automation!
    precondition(rules.baseID==base.id && rules.items.count==5 && lib.valid)
    for unit in UnitKind.allCases{connect(unit,base.tuning)}
    try Disk.save(lib)
    let d=Desk(lib,monitor:false)
    func check(_ bundle:String, _ name:String) throws {
        d.handleFocus(bundle)
        let disk=try Disk.load()
        precondition(d.autoProblem==nil && d.library==disk && disk.active.name==name)
        precondition(disk.active.tuning==Hardware().initial())
        precondition(disk.active.tuning.pointer==base.tuning.pointer)
    }
    try check("com.openai.codex","Код и текст")
    try check("com.apple.dock","Код и текст")
    try check("com.google.Chrome","Браузер")
    try check("ru.oneme.desktop","Общение")
    try check("ru.keepcoder.Telegram","Общение")
    try check("com.figma.Desktop","Дизайн")
    try check("ru.yandex.desktop.music","Дизайн")
    precondition(rules.effect(for:"com.google.Chrome") == .browser && rules.effect(for:"com.figma.Desktop") == .smooth && rules.effect(for:"org.else") == .none)
    print("PASS five application bindings, transient app filtering, effects and fallback")
    d.edit.delay=400_000_000
    try check("com.openai.codex","Код и текст")
    precondition(d.dirty && d.edit.delay==400_000_000 && d.selected==base.id)
    d.edit=base.tuning
    var manual=rules
    manual.enabled=false
    try d.saveRules(manual)
    try check("com.openai.codex","Дизайн")
    manual.enabled=true
    manual.items.removeAll{$0.bundle=="com.google.Chrome"}
    manual.items.append(BindingRule(bundle:"game.test",name:"Игра",profileID:lib.profiles[0].id))
    try d.saveRules(manual)
    d.handleFocus("game.test")
    precondition(d.library.activeID==lib.profiles[0].id && Hardware().initial()==lib.profiles[0].tuning)
    try check("com.google.Chrome","Дизайн")
    print("PASS protected edits, on/off, custom game assignment and rule removal")
    KDTestFail("wheel")
    d.handleFocus("com.openai.codex")
    let after=try Disk.load()
    precondition(d.autoProblem != nil && after.activeID==base.id && Hardware().initial()==base.tuning)
    KDTestSetDevice("keyboard",nil)
    d.handleFocus("ru.oneme.desktop")
    connect(.keyboard,base.tuning)
    precondition(Driver.restore(mask:2)==0 && Hardware().initial()==d.library.active.tuning)
    print("PASS automatic switching rollback and keyboard rejoin")
 }
}
