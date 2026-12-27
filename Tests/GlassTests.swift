import AppKit
import Combine
import SceneKit
import simd
enum GlassTests {
    static func run() throws {
        _=NSApplication.shared
        let baseline=Tuning()
        var lib=Library(baseline)
        lib.addSuggestedRules()
        try Disk.save(lib)
        let desk=Desk(lib,monitor:false)
        let editing=desk.edit
        desk.edit.pointer+=530
        desk.showHome=true
        desk.chooseAccent(.iris)
        let saved=try Disk.load()
        let settings=try SettingsFile.snapshot()
        let read=try SettingsFile.decode(settings.encode(),defaultRestore:true)
        precondition(saved.appearance == .iris && saved.profiles==lib.profiles && saved.automation==lib.automation)
        precondition(desk.dirty && desk.edit.pointer==editing.pointer+530 && read.library==saved)
        desk.chooseAccent(.ocean)
        let original=try Disk.load()
        precondition(original==lib && DeskAccent.current == .ocean)
        print("PASS remembered palette, export/import, old files and unsaved tuning preserved")
        let scout=ProductScene(.keyboard)
        let mouse=ProductScene(.mouse)
        precondition(scout.model.targets.count==68 && mouse.model.targets.count==5)
        for k in ScoutKey.rows.joined() {
            precondition(scout.model.targets[.key(k.id)] != nil)
        }
        let codes=Set(LocalControl.keyboard.values)
        precondition(ScoutKey.rows.joined().allSatisfy{codes.contains($0.id)})
        precondition(LocalControl.key(0,tuning:baseline) == .key(4))
        precondition(LocalControl.key(55,tuning:baseline) == .key(226))
        precondition(LocalControl.key(58,tuning:baseline) == .key(227))
        precondition(LocalControl.key(126,tuning:baseline) == .key(82))
        precondition(LocalControl.key(9200,tuning:baseline)==nil)
        print("PASS all 68 key targets, logical codes, swapped modifiers and all 5 mouse controls")
        for stage in [scout,mouse] {
            stage.reduceMotion=true
            let initial=stage.model.root.simdOrientation
            stage.layout(CGSize(width:395,height:255))
            let oldScale=stage.lens.camera!.orthographicScale
            stage.turn(dx:43,dy:68)
            precondition(abs(simd_dot(initial,stage.model.root.simdOrientation))<0.98)
            let newScale=stage.lens.camera!.orthographicScale
            stage.zoom(1.3)
            precondition(stage.lens.camera!.orthographicScale<newScale)
            stage.reset(animated:false)
            precondition(abs(simd_dot(initial,stage.model.root.simdOrientation))>0.999)
            precondition(abs(stage.lens.camera!.orthographicScale-oldScale)<0.0001)
            stage.reduceMotion=false
        }
        print("PASS orbit and zoom on both models and return to the original angle")
        let live=desk.live
        var notifications=0
        let token=live.events.sink{c,down,tick in
            notifications+=1
            scout.respond(c,down,tick);mouse.respond(c,down,tick)
        }
        defer{token.cancel()}
        let key=scout.model.targets[.key(4)]![0]
        let side=mouse.model.targets[.button(3)]![0]
        let z=key.position.z,x=side.position.x
        let event=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:0,context:nil,characters:"",charactersIgnoringModifiers:"",isARepeat:false,keyCode:0)!
        live.receive(event,tuning:baseline)
        live.send(.button(3),down:true)
        precondition(key.position.z<z && side.position.x>x)
        desk.openDevice(.mouse)
        precondition(notifications==4 && key.position.z==z && side.position.x==x && !desk.showHome)
        desk.showHome=true;desk.liveEnabled=true
        live.send(.wheel,down:true,step:1)
        precondition(mouse.model.roller!.eulerAngles.x>0)
        desk.liveEnabled=false
        precondition(notifications==6)
        scout.reduceMotion=true
        scout.respond(.key(4),true,0)
        precondition(key.position.z==z)
        scout.respond(.key(4),false,0)
        let repeatKey=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:0,context:nil,characters:"",charactersIgnoringModifiers:"",isARepeat:true,keyCode:0)!
        live.receive(repeatKey,tuning:baseline)
        precondition(notifications==6)
        live.receive(event,tuning:baseline)
        live.receive(NSEvent.keyEvent(with:.keyUp,location:.zero,modifierFlags:[],timestamp:0,windowNumber:0,context:nil,characters:"",charactersIgnoringModifiers:"",isARepeat:false,keyCode:0)!,tuning:baseline)
        RunLoop.current.run(until: Date().addingTimeInterval(0.26))
        precondition(notifications==8)
        print("PASS key down/up animation with no character data, repeat suppression and release delay")
        print("PASS local input animation, wheel, reduced motion and immediate release on disable or navigation")
    }
}
