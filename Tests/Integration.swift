import Foundation
@main struct Tests {
    static func main() throws {
        #if DESK_TEST
        precondition(Disk.directory.lastPathComponent.hasPrefix("KeyronTests-"))
        defer {try? FileManager.default.removeItem(at:Disk.directory)}
        let base=Tuning()
        func connect(_ device:UnitKind){
            var v:[String:NSObject]=["id":NSNumber(value:device.mask)]
            for (f,n) in base.items(device){v[f]=n}
            KDTestSetDevice(device.rawValue,v)
        }
        connect(.mouse);connect(.keyboard)
        let firstLaunch=try Disk.openLibrary(suggestRulesOnCreate:true)
        precondition(firstLaunch.valid && firstLaunch.automation?.items.count==5)
        var customized=firstLaunch
        customized.automation=nil
        customized.profiles[0].name="Custom"
        try Disk.save(customized)
        let reopened=try Disk.openLibrary(suggestRulesOnCreate:true)
        precondition(reopened==customized)
        try FileManager.default.removeItem(at:Disk.file)
        print("PASS first launch from DMG initializes rules once and preserves existing settings")
        var highWheel=base
        highWheel.wheel=196608
        var highLibrary=Library(highWheel)
        highLibrary.addSuggestedRules()
        precondition(highLibrary.valid && highLibrary.baseline==highWheel)
        print("PASS valid presets even at maximum initial wheel speed")
        let lib=try Disk.openLibrary()
        let store=Desk(lib,monitor:false)
        precondition(!store.canApply)
        store.choose(lib.profiles[1].id)
        store.edit.pointer=90_000
        store.edit.mapping["57"]=41
        precondition(store.canApply && store.dirty)
        KDTestFail("mapping")
        store.apply()
        precondition(store.error != nil && Hardware().initial()==base)
        let restored=try Disk.load()
        precondition(restored == lib)
        print("PASS rollback after simulated macOS refusal, active profile unchanged")
        store.error=nil;store.apply()
        precondition(store.error==nil && store.isActive && !store.canApply)
        let reread=try Disk.load()
        precondition(reread.active.tuning==store.edit && Hardware().initial()==store.edit)
        print("PASS custom Caps-Esc mapping, pointer/scroll, repeat, commit and reload")
        let name="Studio"
        store.askName();store.proposedName=name;store.commitName()
        precondition(store.profile.name==name && store.library.profiles.count==4)
        store.askName(store.profile.id);store.proposedName="Studio 2";store.commitName()
        precondition(store.profile.name=="Studio 2" && store.edit==reread.active.tuning)
        store.askName();store.proposedName=" studio 2 ";precondition(!store.nameOK)
        print("PASS profile creation, copy, rename and duplicate validation")
        KDTestSetDevice("keyboard",nil)
        store.edit.mapping=[:];store.edit.pointer=72_000;store.edit.buttons=1;store.apply()
        precondition(store.error==nil && Hardware().same(.mouse,store.edit))
        connect(.keyboard)
        precondition(Driver.restore(mask:2)==0 && Hardware().same(.keyboard,store.edit))
        print("PASS disconnected keyboard, reapply on reconnect and clear key swap")
        try Disk.automatic(false)
        connect(.mouse)
        precondition(Driver.restore(mask:1)==0 && Hardware().same(.mouse,base))
        try Disk.automatic(true)
        precondition(Driver.restore(mask:1)==0 && Hardware().same(.mouse,store.edit))
        print("PASS enable and disable recovery")
        var other=base;other.mapping=["225":224]
        var row:[String:NSObject]=["id":NSNumber(value:2)]
        for (f,n) in other.items(.keyboard){row[f]=n}
        KDTestSetDevice("keyboard",row)
        precondition(Driver.restore(mask:2)==1 && Hardware().same(.keyboard,other))
        print("PASS preserve unknown remapping")
        var bad=base;bad.interval=0;precondition(!bad.valid())
        bad=base;bad.mapping=["999":999];precondition(!bad.valid())
        print("PASS reject invalid values")
        try RuleTests.run()
        try MouseTests.run();try ScoutTests.run();try QuickTests.run();try TransferTests.run();try GlassTests.run()
        #else
        fatalError("Run via test.sh")
        #endif
    }
}
