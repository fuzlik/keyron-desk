import Foundation
enum TransferTests {
    static func rejects(_ line:Int = #line,_ work:()throws->Void) {
        do {try work();preconditionFailure("An invalid import was accepted at \(line)")} catch {}
    }
    static func run() throws {
        let fm=FileManager.default
        let url=fm.temporaryDirectory.appendingPathComponent("Keyron-\(UUID().uuidString).json")
        defer{try? fm.removeItem(at:url)}
        let base=Tuning()
        var lib=Library(base)
        lib.addSuggestedRules()
        try Disk.save(lib)
        try Disk.automatic(true)
        for u in UnitKind.allCases {
            var fields:[String:NSObject]=["id":NSNumber(value:u.mask)]
            for (field,val) in base.items(u){fields[field]=val}
            KDTestSetDevice(u.rawValue,fields)
        }
        let desk=Desk(lib,monitor:false)
        let before=try SettingsFile.snapshot()
        var incoming=lib
        incoming.profiles[0].tuning.pointer+=2500
        incoming.profiles[0].tuning.mouse.set(.middle,MouseBinding(.custom,shortcut:MouseShortcut(17)))
        incoming.profiles[0].tuning.mapping["57"]=41
        incoming.profiles[0].tuning.assign(ScoutKey.byCode[75]!,program:KeyProgram(name:"Тест",steps:[KeyStep(chord:MouseShortcut(0)),KeyStep(chord:MouseShortcut(8))]))
        incoming.menuBarEnabled=false
        incoming.removeProfile(incoming.profiles.last!.id)
        incoming.profiles.append(Profile(name:"Студия",symbol:"pencil",tuning:base))
        let after=SettingsFile(incoming,restore:false)
        try after.write(url)
        let read=try SettingsFile.read(url)
        precondition(read==after)
        let old=try SettingsFile.read(Disk.file)
        precondition(old==before)
        rejects{try after.write(Disk.file)}
        rejects{try after.write(url.deletingPathExtension())}
        print("PASS JSON round trip including mouse, key programs, rules and menu, legacy and protected locations")
        let encoder=JSONEncoder()
        func rejectData(_ data:Data,_ line:Int = #line){rejects(line){_=try SettingsFile.decode(data,defaultRestore:false)}}
        var top=try JSONSerialization.jsonObject(with:after.encode()) as! [String:Any]
        top["version"]=2
        rejectData(try JSONSerialization.data(withJSONObject:top))
        top["version"]=1;top["format"]="Other"
        rejectData(try JSONSerialization.data(withJSONObject:top))
        rejectData(Data([0x7b,0x7d]))
        rejectData(Data(repeating:1,count:SettingsFile.maxBytes+1))
        var invalid=lib
        invalid.automation?.items[0].profileID=UUID()
        rejectData(try encoder.encode(invalid))
        invalid=lib;invalid.profiles[1].name="  "+lib.profiles[0].name.uppercased()
        rejectData(try encoder.encode(invalid))
        invalid=lib;invalid.profiles[0].tuning.pointer=Int.max
        rejectData(try encoder.encode(invalid))
        invalid=incoming;invalid.profiles[0].tuning.programs["75"]!.steps[0].pause=10000
        rejectData(try encoder.encode(invalid))
        print("PASS reject invalid format/version, size, references, duplicate names, tuning, and macro timing")
        let plan=try desk.previewImport(url)
        precondition(plan.before==before && plan.after==after && plan.actions==1 && plan.removed.count==1 && !plan.removedRules.isEmpty)
        precondition(plan.profileStatus(incoming.profiles[0])=="Изменён" && plan.profileStatus(incoming.profiles.last!)=="Новый")
        precondition(!fm.fileExists(atPath:SettingsFile.backups.path))
        desk.edit.pointer+=5
        rejects{_=try desk.previewImport(url)}
        rejects{_=try desk.acceptImport(plan)}
        desk.edit=base
        desk.mouseEditorOpen=true
        rejects{_=try desk.acceptImport(plan)}
        desk.mouseEditorOpen=false
        try Disk.automatic(false)
        rejects{_=try desk.acceptImport(plan)}
        try Disk.automatic(true)
        precondition(desk.library==lib && Hardware().same(.mouse,base) && Hardware().same(.keyboard,base))
        print("PASS preview without side effects, protected drafts and stale preview rejection")
        KDTestFail("mapping")
        rejects{_=try desk.acceptImport(plan)}
        let state=try SettingsFile.snapshot()
        precondition(state==before && desk.library==lib && Hardware().same(.mouse,base) && Hardware().same(.keyboard,base))
        var notifications=0
        desk.onMenuChanged={notifications+=1};desk.onRulesChanged={notifications+=1}
        let backup=try desk.acceptImport(plan)
        let file=try SettingsFile.read(backup)
        let applied=try SettingsFile.snapshot()
        precondition(notifications==2 && file==before && applied==after && desk.library==incoming && !desk.dirty)
        precondition(Hardware().same(.mouse,desk.edit) && Hardware().same(.keyboard,desk.edit))
        let same=try desk.previewImport(url)
        precondition(same.unchanged)
        rejects{_=try desk.acceptImport(same)}
        let restore=try desk.previewImport(backup)
        let redo=try desk.acceptImport(restore)
        let redoFile=try SettingsFile.read(redo)
        let result=try SettingsFile.snapshot()
        precondition(redoFile==after && result==before && notifications==4 && desk.library==lib && !desk.dirty)
        precondition(Hardware().same(.mouse,base) && Hardware().same(.keyboard,base))
        print("PASS failed device transaction rolls back, verified backup before replacement, restore, menu/rules refresh")
    }
}
