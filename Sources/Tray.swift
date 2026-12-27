import AppKit
import SwiftUI

enum TrayDestination {case main, mouse, keyboard, options, rules, quit}

final class ChargeMonitor:ObservableObject {
    @Published private(set) var readings:[UnitKind:Int]=[:]
    @Published private(set) var pending=false
    private var ids:[UnitKind:NSNumber]=[:]
    private var lastRead:Date?
    private var version=0
    private var timer:Timer?
    private let queue=DispatchQueue(label:"local.keyron.accessory-charge",qos:.utility)
    func set(_ sample:[UnitKind:Int],for hardware:Hardware){
        ids=hardware.accessoryIDs
        readings=sample
        lastRead=Date()
    }
    func percent(_ unit:UnitKind, on hardware:Hardware)->Int? {
        hardware.charge(readings,for:unit,matching:ids)
    }
    func start(_ desk:Desk) {
        stop()
        refresh(desk,force:true)
        let poll=Timer(timeInterval:3,repeats:true){[weak self,weak desk] _ in
            if let desk {self?.refresh(desk)}
        }
        poll.tolerance=0.4
        RunLoop.main.add(poll,forMode:.common)
        timer=poll
    }
    func stop(){
        timer?.invalidate();timer=nil
        version &+= 1
        pending=false
    }
    func refresh(_ desk:Desk,force:Bool=false) {
        desk.refresh()
        let current=desk.hardware.accessoryIDs
        let changed=current != ids
        if changed || (lastRead.map{Date().timeIntervalSince($0)>90} ?? false) {
            version &+= 1;pending=false
            readings=[:];ids=current;lastRead=nil
        }
        guard !current.isEmpty,!pending,force || changed || Date().timeIntervalSince(lastRead ?? .distantPast)>=30 else{return}
        pending=true
        let token=version
        queue.async { [weak self,weak desk] in
            let sample=AccessoryCharge.read()
            DispatchQueue.main.async { [weak self,weak desk] in
                guard let self,let desk,self.version==token else{return}
                self.pending=false
                desk.refresh()
                guard desk.hardware.accessoryIDs==current else {self.refresh(desk,force:true);return}
                self.set(sample,for:desk.hardware)
            }
        }
    }
    deinit {timer?.invalidate()}
}

private struct TrayIcon: View {
    let image:String
    var size:CGFloat=27
    @State private var hovered=false
    var body:some View {
        Image(systemName:image).font(.system(size:13,weight:.medium))
            .frame(width:size,height:size).foregroundStyle(hovered ? Color.blueInk:Color.muted)
            .background(hovered ? Color.soft:Color.clear,in:RoundedRectangle(cornerRadius:8))
            .contentShape(Rectangle()).onHover{hovered=$0}
    }
}
private struct TrayDevice:View {
    let unit:UnitKind
    let online:Bool
    let percentage:Int?
    let pending:Bool
    let action:()->Void
    @State private var over=false
    private var powerColor:Color {
        if let n=percentage {return n<=10 ? .red:n<=20 ? .orange:.good}
        return .muted
    }
    private var batteryText:String {
        if !online {return ""}
        if let n=percentage {return "\(n) %"}
        return pending ? "…":"Нет данных"
    }
    var body: some View {
        Button(action:action) {
            HStack(spacing:11){
                Image(systemName:unit.icon).font(.system(size:18,weight:.medium)).frame(width:31,height:32)
                    .foregroundStyle(online ? Color.blueInk:Color.muted)
                VStack(alignment:.leading,spacing:4){
                    Text(unit.model).font(.system(size:13,weight:.semibold)).lineLimit(1)
                    HStack(spacing:5) {
                        Circle().fill(online ? Color.good:Color.muted.opacity(0.55)).frame(width:6,height:6)
                        Text(online ? "Подключена":"Отключена").font(.system(size:11)).foregroundStyle(Color.muted)
                    }
                }
                Spacer(minLength:2)
                if online {
                    Text(batteryText).font(.system(size:12,weight:.medium)).monospacedDigit()
                        .foregroundStyle(percentage==nil ? Color.muted:Color.ink)
                    if let n=percentage {
                        HStack(spacing:1) {
                            ZStack(alignment:.leading){
                                RoundedRectangle(cornerRadius:3).strokeBorder(Color.muted.opacity(0.75),lineWidth:1).frame(width:24,height:12)
                                RoundedRectangle(cornerRadius:1.6).fill(powerColor).frame(width:20*CGFloat(n)/100,height:8).padding(.leading,2)
                            }
                            Capsule().fill(Color.muted.opacity(0.7)).frame(width:2,height:5)
                        }
                    }
                }
                Image(systemName:"chevron.right").font(.system(size:10,weight:.semibold)).foregroundStyle(Color.muted.opacity(over ? 1:0.6))
            }.padding(.horizontal,13).frame(height:54)
              .background(over ? Color.soft.opacity(0.6):Color.clear,in:RoundedRectangle(cornerRadius:12))
              .contentShape(Rectangle()).onHover{over=$0}
        }.buttonStyle(.plain)
        .accessibilityLabel(unit.model)
        .accessibilityValue(online ? "Подключена, заряд "+batteryText:"Отключена")
        .help("Открыть настройки · "+unit.name)
    }
}
private struct TrayProfile:View {
    let profile:Profile
    let active:Bool
    let click:()->Void
    @State private var over=false
    @Environment(\.isEnabled) private var enabled
    var body:some View {
        Button(action:click){
            HStack(spacing:7){
                Image(systemName:profile.symbol=="pen.tip" ? "pencil.and.outline":profile.symbol).font(.system(size:13,weight:.medium)).frame(width:17)
                Text(profile.name).font(.system(size:12.5,weight:active ? .semibold:.medium)).lineLimit(1)
                Spacer(minLength:0)
                if active {Image(systemName:"checkmark").font(.system(size:11,weight:.bold))}
            }.padding(.horizontal,10).frame(height:34).frame(maxWidth:.infinity)
              .foregroundStyle(active ? Color.blueInk:Color.ink)
              .background(active ? Color.soft:over ? Color.rail:Color.panel,in:RoundedRectangle(cornerRadius:10))
              .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(active ? Color.accent.opacity(0.55):Color.line,lineWidth:0.8))
              .contentShape(Rectangle()).onHover{over=$0}
        }.buttonStyle(.plain).opacity(enabled ? 1:0.6)
            .accessibilityLabel(profile.name).accessibilityAddTraits(active ? .isSelected:[])
            .help("Выбрать вручную · "+profile.name)
    }
}

struct TrayView: View {
    @ObservedObject var desk:Desk
    @ObservedObject var power:ChargeMonitor
    let route:(TrayDestination)->Void
    @State private var problem:String?
    @State private var dragID:UUID?
    @State private var dragValue:Double?
    private var percent:Double {dragValue ?? desk.pointerPercent.rounded()}
    private var profileRows:Int {max(1,min(3,(desk.library.profiles.count+1)/2))}
    private func attempt(_ operation:()throws->Void) {
        do {try operation();problem=nil}
        catch {problem=error.localizedDescription}
    }
    private var header:some View {
        HStack(spacing:10){
            Brand().id(desk.library.accent)
            Text("Keyron Desk").font(.system(size:17,weight:.bold)).tracking(-0.4)
            Spacer()
            Button{power.refresh(desk,force:true)}label:{TrayIcon(image:"arrow.clockwise")}.buttonStyle(.plain)
                .disabled(power.pending).help("Обновить статус и заряд").accessibilityLabel("Обновить заряд")
            Button{route(.options)}label:{TrayIcon(image:"gearshape")}.buttonStyle(.plain)
                .accessibilityLabel("Настройки").help("Настройки")
        }
    }
    private var devices:some View {
        Surface {
            ForEach([UnitKind.keyboard,.mouse],id:\.rawValue){u in
                TrayDevice(unit:u,online:desk.hardware.connected(u),percentage:power.percent(u,on:desk.hardware),pending:power.pending){
                    route(u == .keyboard ? .keyboard:.mouse)
                }
                if u == .keyboard {Divider().padding(.horizontal,13)}
            }
        }
    }
    private var profiles:some View {
        VStack(spacing:8) {
            HStack(spacing:8){
                Text("Профиль").font(.system(size:14,weight:.semibold))
                if desk.manualProfile {Text("Вручную").font(.system(size:11)).foregroundStyle(Color.muted)}
                Spacer()
                Button{
                    if !desk.rules.enabled {route(.rules)}
                    else if desk.automaticProfiles {attempt{try desk.quickProfile(desk.library.activeID)}}
                    else {attempt{try desk.resumeProfiles()}}
                }label:{
                    HStack(spacing:5){
                        Image(systemName:"arrow.triangle.2.circlepath").font(.system(size:11,weight:.semibold))
                        Text("Авто").font(.system(size:12,weight:.semibold))
                    }.padding(.horizontal,10).frame(height:24)
                        .foregroundStyle(desk.automaticProfiles ? Color.blueInk:Color.muted)
                        .background(desk.automaticProfiles ? Color.soft:Color.panel,in:Capsule())
                        .overlay(Capsule().strokeBorder(desk.automaticProfiles ? Color.clear:Color.line))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(desk.quickBlocked)
                    .accessibilityLabel("Автопрофили").accessibilityValue(desk.automaticProfiles ? "Включены":"Выключены")
                    .help(!desk.rules.enabled ? "Настроить автопрофили":desk.automaticProfiles ? "Оставить текущий профиль до включения «Авто» или перезапуска":"Вернуть выбор профиля по приложению")
            }
            ScrollView {
                LazyVGrid(columns:[GridItem(.flexible(),spacing:7),GridItem(.flexible())],spacing:7){
                    ForEach(desk.library.profiles){p in
                        TrayProfile(profile:p,active:desk.library.activeID==p.id){
                            attempt{try desk.quickProfile(p.id)}
                        }.disabled(desk.quickBlocked)
                    }
                }
            }.frame(height:CGFloat(41*profileRows-7)).scrollDisabled(desk.library.profiles.count<=6)
        }
    }
    private var cursorBinding:Binding<Double> {
        Binding(get:{min(desk.pointerLimit,max(20,percent))},set:{value in
            if dragID != nil {dragValue=value.rounded()}
            else {attempt{try desk.quickSpeed(value,profileID:desk.library.activeID)}}
        })
    }
    private func step(_ delta:Double)->some View {
        Button{attempt{try desk.quickSpeed(percent+delta,profileID:desk.library.activeID)}} label:{
            TrayIcon(image:delta<0 ? "minus":"plus",size:25)
                .background(Color.rail,in:Circle())
        }.buttonStyle(.plain).disabled(delta<0 ? percent<=20:percent>=desk.pointerLimit)
         .accessibilityLabel(delta<0 ? "Уменьшить скорость":"Увеличить скорость")
         .help(delta<0 ? "Уменьшить скорость на 5 пунктов":"Увеличить скорость на 5 пунктов")
    }
    private var speed:some View {
        Surface {
            VStack(alignment:.leading,spacing:9) {
                HStack(spacing:6){
                    Image(systemName:"cursorarrow.motionlines").foregroundStyle(Color.muted)
                    Text("Скорость мыши").font(.system(size:13,weight:.semibold))
                    Spacer()
                    if desk.library.active.tuning.mouse.acceleration {
                        Text("\(Int(percent)) %").font(.system(size:13,weight:.semibold)).monospacedDigit()
                            .foregroundStyle(Color.blueInk)
                    }
                }
                if !desk.library.active.tuning.mouse.acceleration {
                    Text("Ускорение выключено. Скорость задаёт датчик мыши.").font(.system(size:12)).foregroundStyle(Color.muted).fixedSize(horizontal:false,vertical:true)
                } else {
                    HStack(spacing:9) {
                        step(-5)
                        Slider(value:cursorBinding,in:20...desk.pointerLimit,onEditingChanged:{moving in
                            if moving {dragID=desk.library.activeID}
                            else {
                                if let id=dragID,let v=dragValue {attempt{try desk.quickSpeed(v,profileID:id)}}
                                dragID=nil;dragValue=nil
                            }
                        }).labelsHidden().accessibilityLabel("Скорость мыши").accessibilityValue("\(Int(percent)) %")
                        step(5)
                    }.disabled(!desk.quickPointerAvailable).opacity(desk.quickPointerAvailable ? 1:0.5)
                }
            }.padding(.horizontal,14).padding(.vertical,13)
        }.help("Скорость для профиля «"+desk.library.active.name+"»")
    }
    private var message:String? {
        if desk.quickBlocked {return "Заверши редактирование в основном окне."}
        if let problem {return problem}
        if let problem=desk.keyProblem ?? desk.autoProblem {return problem}
        if desk.manualProfile {return "Вручную до выбора «Авто» или перезапуска."}
        return nil
    }
    var body:some View {
        VStack(alignment:.leading,spacing:13){
            header
            devices
            profiles
            speed
            if let message {
                Text(message).foregroundStyle(problem == nil ? Color.muted:Color.red)
                    .font(.system(size:11.5)).fixedSize(horizontal:false,vertical:true)
            }
            Divider()
            HStack(spacing:8){
                Button {route(.main)}label:{
                    HStack(spacing:7){
                        Text("Открыть Keyron Desk").font(.system(size:13,weight:.semibold))
                        Image(systemName:"arrow.up.right").font(.system(size:11,weight:.semibold))
                    }.foregroundStyle(Color.blueInk).frame(height:27).contentShape(Rectangle())
                }.buttonStyle(.plain)
                Spacer()
                Button{route(.quit)}label:{TrayIcon(image:"power")}.buttonStyle(.plain)
                    .accessibilityLabel("Завершить Keyron Desk").help("Завершить Keyron Desk")
            }
        }.padding(.horizontal,17).padding(.top,16).padding(.bottom,12).frame(width:350)
         .foregroundStyle(Color.ink).tint(desk.library.accent.tint).background(DeskBackdrop(accent:desk.library.accent))
         .onDisappear{dragID=nil;dragValue=nil;problem=nil}
    }
}

final class TrayController:NSObject,NSPopoverDelegate {
    private var status:NSStatusItem?
    private let popover=NSPopover()
    private let desk:Desk
    private let power=ChargeMonitor()
    private let route:(TrayDestination)->Void
    init(desk:Desk,route:@escaping(TrayDestination)->Void) {
        self.desk=desk
        self.route=route
        super.init()
        popover.behavior = .transient
        popover.delegate=self
        let view=TrayView(desk:desk,power:power){[weak self] destination in
            guard let self else{return}
            self.popover.performClose(nil)
            DispatchQueue.main.async{self.route(destination)}
        }
        let controller=NSHostingController(rootView:view)
        controller.sizingOptions=[.preferredContentSize]
        popover.contentViewController=controller
        sync()
    }
    func sync(){
        guard desk.library.showsMenu else {remove();return}
        guard status==nil else{return}
        let item=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        item.autosaveName="KeyronDeskMenu"
        status=item
        if let button=item.button {
            let icon=NSImage(systemSymbolName:"cursorarrow.rays",accessibilityDescription:"Keyron Desk")
            icon?.isTemplate=true
            button.image=icon
            if icon==nil {button.title="KD"}
            button.setAccessibilityLabel("Keyron Desk")
            button.toolTip="Keyron Desk · Быстрые настройки"
            button.target=self
            button.action = #selector(toggle)
        }
    }
    @objc func toggle() {
        if popover.isShown {popover.performClose(nil);return}
        guard let button=status?.button else{return}
        power.start(desk)
        if let view=popover.contentViewController?.view {popover.contentSize=view.fittingSize}
        popover.show(relativeTo:button.bounds,of:button,preferredEdge:.minY)
        if !popover.isShown {power.stop()}
    }
    func popoverDidClose(_ notification:Notification){power.stop()}
    func remove() {
        if popover.isShown {popover.performClose(nil)}
        power.stop()
        if let status {NSStatusBar.system.removeStatusItem(status);self.status=nil}
    }
}
