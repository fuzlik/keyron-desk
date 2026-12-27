import AppKit
import CoreGraphics

enum MouseTests {
    static func run() throws {
        var options=MouseOptions()
        var plain=MousePlan(options)
        precondition(!plain.enabled)
        let chrome=MousePlan(options,.browser)
        precondition(chrome.action(.back).action == .back && chrome.action(.forward).action == .forward && !chrome.wheel)
        let figma=MousePlan(options,.smooth)
        precondition(figma.smoothed && !figma.buttons && figma.wheel)
        options.smooth = .off
        options.set(.back,MouseBinding(.copy))
        options.set(.forward,MouseBinding(.standard))
        precondition(!MousePlan(options,.smooth).smoothed)
        precondition(MousePlan(options,.browser).action(.back).action == .copy)
        precondition(MousePlan(options,.browser).action(.forward).action == .standard)
        options.set(.back,MouseBinding(.inherit))
        precondition(MousePlan(options,.browser).action(.back).action == .back)
        print("PASS per-profile overrides and existing application effects")

        func wheel(_ pad:Bool,_ inverted:Bool,_ amount:Double=24,mods:Bool=false)->WheelInput {
            WheelInput(continuous:pad,gesture:pad,inverted:inverted,modified:mods,vertical:amount,horizontal:false)
        }
        for mouse in WheelDirection.allCases {
            for pad in WheelDirection.allCases {
                for natural in [true,false] {
                    var opts=MouseOptions()
                    opts.wheelDirection=mouse
                    opts.padDirection=pad
                    for isPad in [true,false] {
                        let mode=isPad ? pad : mouse
                        let result=wheel(isPad,natural).resolve(MousePlan(opts))
                        let flipped=(mode == .natural && !natural) || (mode == .traditional && natural)
                        precondition(result == (flipped ? .flip:.pass))
                    }
                }
            }
        }
        print("PASS 36 combinations of mouse / trackpad directions and system inversion")
        var opts=MouseOptions()
        opts.smooth = .on
        opts.set(.wheelUp,MouseBinding(.zoomIn))
        opts.set(.wheelDown,MouseBinding(.zoomOut))
        plain=MousePlan(opts)
        precondition(wheel(false,false).resolve(plain) == .perform(MouseBinding(.zoomIn)))
        precondition(wheel(false,true).resolve(plain) == .perform(MouseBinding(.zoomOut)))
        precondition(wheel(false,true,-24).resolve(plain) == .perform(MouseBinding(.zoomIn)))
        precondition(wheel(false,true,mods:true).resolve(plain) == .pass)
        precondition(wheel(true,false).resolve(plain) == .pass)
        precondition(wheel(true,true).resolve(plain) == .pass)
        precondition(WheelInput(continuous:true,gesture:false,inverted:false,modified:false,vertical:5,horizontal:false).resolve(plain) == .pass)
        precondition(wheel(false,false).resolve(figma) == .smooth(24))
        var ramp=SmoothQueue()
        for level in SmoothAmount.allCases {
            for steps in [-303, -7, 1, 23, 1000] {
                ramp.add(Double(steps))
                var total=0
                for _ in 0..<90 where ramp.pending != 0 {total += Int(ramp.next(level))}
                precondition(steps==total && ramp.pending==0)
            }
        }
        ramp.add(28);ramp.add(-15);precondition(ramp.pending == -15)
        print("PASS smooth distance, direction change, modifiers, no feedback into touchpad")
        let engine=MouseEffect()
        engine.inFocus={_ in true}
        var sent=[CGEvent]()
        engine.deliver={event in sent.append(event)}
        opts.set(.middle,MouseBinding(.custom,shortcut:MouseShortcut(8,[.control,.command])))
        opts.set(.back,MouseBinding(.disable))
        engine.prepare(MousePlan(opts,.browser),"test")
        func button(_ number:Int64, _ type:CGEventType, _ flags:CGEventFlags=[])->Bool {
            let e=CGEvent(mouseEventSource:nil,mouseType:type,mouseCursorPosition:.zero,mouseButton:.center)!
            e.setIntegerValueField(.mouseEventButtonNumber,value:number);e.flags=flags
            return engine.consume(type,e)
        }
        precondition(button(2,.otherMouseDown))
        precondition(button(2,.otherMouseUp))
        precondition(sent.count==2 && sent[0].getIntegerValueField(.keyboardEventKeycode)==8 && sent[0].flags.contains([.maskCommand,.maskControl]))
        precondition(sent[0].type == .keyDown && sent[1].type == .keyUp)
        precondition(button(3,.otherMouseDown) && button(3,.otherMouseUp))
        precondition(sent.count==2)
        precondition(button(4,.otherMouseDown) && button(4,.otherMouseUp))
        precondition(sent.count==4 && sent[2].getIntegerValueField(.keyboardEventKeycode)==30)
        precondition(!button(4,.otherMouseDown,[.maskShift]) && !button(5,.otherMouseDown))
        engine.inFocus={_ in false}
        precondition(!button(2,.otherMouseDown))
        engine.inFocus={_ in true}
        let scroll=CGEvent(scrollWheelEvent2Source:nil,units:.line,wheelCount:1,wheel1:2,wheel2:0,wheel3:0)!
        scroll.flags=[]
        let orig=MouseEffect.input(scroll)
        precondition(!orig.continuous && orig.vertical != 0)
        precondition(engine.consume(.scrollWheel,scroll) && sent.count==6)
        var inverse=MouseOptions();inverse.wheelDirection=orig.inverted ? .traditional:.natural
        engine.prepare(MousePlan(inverse),"test")
        let line=scroll.getIntegerValueField(.scrollWheelEventDeltaAxis1)
        precondition(!engine.consume(.scrollWheel,scroll))
        precondition(scroll.getIntegerValueField(.scrollWheelEventDeltaAxis1) == -line)
        precondition(MouseEffect.input(scroll).vertical == -orig.vertical)
        engine.prepare(figma,"test")
        precondition(engine.consume(.scrollWheel,scroll))
        scroll.setIntegerValueField(.eventSourceUserData,value:MouseEffect.tag)
        precondition(!engine.consume(.scrollWheel,scroll))
        engine.stop()
        print("PASS Quartz events in memory: side buttons, middle, wheel, key flags, focus, inversion, recursion guard")

        let initial=Tuning()
        var t=initial;t.mouse=opts;t.mouse.acceleration=false
        let livePointer=t.items(.mouse).first{$0.0=="pointer"}!.1 as! NSNumber
        precondition(livePointer.intValue == -1 && t.pointer==initial.pointer)
        let decoded=try JSONDecoder().decode(Tuning.self,from:JSONEncoder().encode(t))
        precondition(decoded==t && decoded.mouse.valid)
        let legacy=try JSONDecoder().decode(Tuning.self,from:JSONEncoder().encode(initial))
        precondition(legacy==initial)
        t.copy(.mouse,from:initial)
        precondition(t==initial)
        t.mouse.set(.back,MouseBinding(.custom,shortcut:MouseShortcut(5034)))
        precondition(!t.valid())
        var lib=Library(initial)
        lib.profiles[0].tuning=decoded
        precondition(lib.needsBackground)
        try Disk.save(lib)
        for unit in UnitKind.allCases {
            var fields:[String:NSObject]=["id":NSNumber(value:unit.mask)]
            for (f,n) in initial.items(unit){fields[f]=n}
            KDTestSetDevice(unit.rawValue,fields)
        }
        precondition(Driver.restore(mask:1)==0 && Hardware().same(.mouse,decoded))
        try Driver.transact(initial,previous:lib)
        precondition(Hardware().same(.mouse,initial))
        print("PASS unaccelerated HID service, original speed restored, reset, migration, persistence")
    }
}
