import Foundation
enum QuickTests {
    static func run() throws {
        let reading=AccessoryCharge.parse("""
          -Other keyboard (id=123) 99%;
          -KEYRON Scout 5.0  (id=101)\t70%;
          -KRN WM-T08-1 (id=102)\t61%;
          -KEYRON Scout 5.0 Clone (id=34)\t10%;
        """)
        precondition(reading==[.keyboard:70,.mouse:61])
        precondition(AccessoryCharge.parse(" -KRN WM-T08-1 (id=99)\t0%;") == [.mouse:0])
        precondition(AccessoryCharge.parse("-KEYRON Scout 5.0 (id=9) 100 %; charging") == [.keyboard:100])
        for bad in ["-1%","102%","Unknown","25","--","2.1%"] {
            precondition(AccessoryCharge.parse("-KRN WM-T08-1 (id=44) "+bad).isEmpty)
        }
        let first="-KRN WM-T08-1 (id=1) 50%;"
        precondition(AccessoryCharge.parse(first+"\n-KRN WM-T08-1 (id=2) 28%;").isEmpty)
        let old=Hardware(["mouse":["id":5] as NSDictionary])
        let fresh=Hardware(["mouse":["id":8] as NSDictionary])
        precondition(old.charge(reading,for:.mouse,matching:old.accessoryIDs)==61)
        precondition(fresh.charge(reading,for:.mouse,matching:old.accessoryIDs)==nil)
        precondition(Hardware([:]).charge(reading,for:.mouse,matching:old.accessoryIDs)==nil)
        print("PASS accessory battery parsing, real name spacing, ambiguity, limits, missing device, reconnect invalidation")
        var lib=Library(Tuning())
        precondition(lib.showsMenu && lib.needsBackground)
        lib.menuBarEnabled=false
        precondition(!lib.showsMenu && !lib.needsBackground)
        lib.menuBarEnabled=nil
        lib.addSuggestedRules()
        try Disk.save(lib)
        func connect(_ unit:UnitKind, _ t:Tuning){
            var fields:[String:NSObject]=["id":NSNumber(value:unit.mask)]
            for (field,val) in t.items(unit){fields[field]=val}
            KDTestSetDevice(unit.rawValue,fields)
        }
        for u in UnitKind.allCases {connect(u,lib.active.tuning)}
        let desk=Desk(lib,monitor:false)
        var calls=0
        desk.onMenuChanged={calls+=1}
        try desk.setMenuEnabled(false)
        let hidden=try Disk.load()
        precondition(!hidden.showsMenu && hidden.needsBackground && calls==1)
        try desk.setMenuEnabled(true)
        let visible=try Disk.load()
        precondition(visible==lib && calls==2)
        print("PASS menu on by default, show/hide persistence independent of automation and login recovery")
        let design=lib.profiles[1],typing=lib.profiles[2]
        let rules=lib.automation
        desk.handleFocus("com.figma.Desktop")
        precondition(desk.library.activeID==design.id && desk.automaticProfiles)
        try desk.quickProfile(typing.id)
        precondition(desk.manualProfile && !desk.automaticProfiles && desk.selected==typing.id && !desk.dirty)
        desk.handleFocus("com.google.Chrome")
        precondition(desk.library.activeID==typing.id && desk.library.automation==rules && Hardware().same(.mouse,typing.tuning))
        try desk.resumeProfiles()
        precondition(desk.library.active.name=="Браузер" && desk.automaticProfiles && desk.currentRule=="Google Chrome")
        try desk.quickProfile(design.id)
        desk.handleFocus("org.sample.Else")
        try desk.resumeProfiles()
        precondition(desk.library.activeID==lib.activeID && desk.library.automation==rules)
        KDTestFail("wheel")
        do {try desk.quickProfile(typing.id);preconditionFailure()}catch{}
        precondition(desk.automaticProfiles && desk.library.activeID==lib.activeID && Hardware().same(.mouse,lib.active.tuning))
        print("PASS one-click manual profile, pin across focus, resume auto, fallback, switch failure rollback")
        let ref=desk.library.activeID
        let capacity=desk.pointerLimit
        precondition(capacity==250 && desk.pointerPercent==100)
        var changed=lib.active.tuning;changed.wheel+=500
        connect(.mouse,changed)
        try desk.quickSpeed(134,profileID:ref)
        let saved=try Disk.load()
        precondition(saved==desk.library && saved.automation==lib.automation && saved.baseline==lib.baseline)
        precondition(saved.profiles.dropFirst()==lib.profiles.dropFirst())
        precondition(desk.pointerPercent.rounded()==134 && !desk.dirty && desk.edit==saved.active.tuning)
        precondition(Hardware().initial().wheel==changed.wheel && Hardware().same(.keyboard,lib.active.tuning))
        KDTestFail("pointer")
        do{try desk.quickSpeed(90,profileID:ref);preconditionFailure()}catch{}
        precondition(desk.library==saved && Hardware().initial().pointer==saved.active.tuning.pointer)
        try desk.quickSpeed(300,profileID:ref);precondition(desk.pointerPercent.rounded()==250)
        try desk.quickSpeed(1,profileID:ref);precondition(desk.pointerPercent.rounded()==20)
        do{try desk.quickSpeed(.nan,profileID:ref);preconditionFailure()}catch{}
        do{try desk.quickSpeed(70,profileID:design.id);preconditionFailure()}catch{}
        desk.choose(design.id)
        try desk.quickSpeed(100,profileID:ref)
        precondition(desk.edit==design.tuning && !desk.dirty)
        print("PASS speed bounds, active profile only, stale drag rejection, clean edit state, hardware rollback, wheel unchanged")
        desk.edit.pointer+=150
        let draft=desk.edit
        do{try desk.quickProfile(typing.id);preconditionFailure()}catch{}
        do{try desk.quickSpeed(60,profileID:ref);preconditionFailure()}catch{}
        precondition(desk.edit==draft)
        desk.edit=design.tuning
        desk.overlay = .rules
        do{try desk.quickProfile(design.id);preconditionFailure()}catch{}
        desk.overlay=nil
        desk.mouseEditorOpen=true
        do{try desk.quickSpeed(124,profileID:ref);preconditionFailure()}catch{}
        desk.mouseEditorOpen=false
        KDTestSetDevice("mouse",nil);desk.refresh()
        do{try desk.quickSpeed(88,profileID:ref);preconditionFailure()}catch{}
        connect(.mouse,lib.active.tuning);desk.refresh()
        desk.choose(ref);desk.edit.mouse.acceleration=false;desk.apply()
        precondition(desk.error==nil && !desk.quickPointerAvailable)
        do{try desk.quickSpeed(98,profileID:ref);preconditionFailure()}catch{}
        precondition(Hardware().row(.mouse)?["pointer"] as? Int == -1)
        print("PASS guard unsaved drafts, sheets, missing mouse and hardware-only speed mode")
    }
}
