import AppKit
import SwiftUI
import ApplicationServices

enum MouseAccess {
    static func request() {
        let options=["AXTrustedCheckOptionPrompt":true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options),
           let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
private struct MouseLine<Content:View>:View {
    let title:String
    let icon:String
    var height:CGFloat=51
    @ViewBuilder var content:()->Content
    var body:some View {
        HStack(spacing:10){
            Image(systemName:icon).font(.system(size:15,weight:.medium)).frame(width:19).foregroundStyle(Color.muted)
            Text(title).font(.system(size:14,weight:.medium)).lineLimit(1)
            Spacer(minLength:6)
            content()
        }.padding(.horizontal,21).frame(height:height)
    }
}
struct MouseSettings:View {
    @ObservedObject var desk:Desk
    @State private var selected:MouseTrigger = .back
    @State private var hover:MouseTrigger?
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Namespace var currentTab
    @State private var custom:MouseTrigger?
    @State private var chord=MouseShortcut()
    private var line:some View {Divider().padding(.horizontal,21)}
    private var cursorEnabled:Bool {desk.edit.mouse.acceleration}
    private func percent(_ path: WritableKeyPath<Tuning,Int>)->Binding<Double>{
        let base=Double(max(8192,desk.library.baseline[keyPath:path]))
        return Binding(get:{Double(desk.edit[keyPath:path])*100/base},set:{desk.edit[keyPath:path]=min(196608,Int(($0*base/100).rounded()))})
    }
    private func symbol(_ tab:MousePage)->String {
        switch tab {case .pointer:return "cursorarrow";case .scroll:return "arrow.up.arrow.down";case .buttons:return "computermouse"}
    }
    private var tabs:some View {
        HStack(spacing:3) {
            ForEach(MousePage.allCases,id:\.rawValue){tab in
                let selected=desk.mousePage==tab
                Button{hover=nil;desk.mousePage=tab}label:{
                    HStack(spacing:7) {
                        Image(systemName:symbol(tab)).font(.system(size:13,weight:.medium))
                        Text(tab.rawValue).font(.system(size:13,weight:.semibold))
                    }.frame(maxWidth:.infinity).frame(height:32).contentShape(Rectangle())
                     .foregroundStyle(selected ? Color.blueInk:Color.muted)
                     .background { if selected { RoundedRectangle(cornerRadius:8).fill(Color.panel).matchedGeometryEffect(id:"tab",in:currentTab) } }
                     .shadow(color:Color.black.opacity(selected ? 0.045:0),radius:2,y:1)
                }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
            }
        }.padding(3).background(Color.ink.opacity(0.08),in:RoundedRectangle(cornerRadius:11))
    }
    private var pointer:some View {
        let speed=percent(\.pointer)
        return Surface {
            SliderLine(title:"Скорость курсора",icon:"cursorarrow.motionlines",result:cursorEnabled ? "\(Int(speed.wrappedValue.rounded())) %":"Датчик",low:"Медленнее",high:"Быстрее",value:speed,range:20...250,step:1)
                .padding(.vertical,10).disabled(!cursorEnabled).opacity(cursorEnabled ? 1:0.6)
            line
            MouseLine(title:"Ускорение курсора",icon:"speedometer",height:72) {
                Toggle("Ускорение курсора",isOn:$desk.edit.mouse.acceleration).toggleStyle(.switch).labelsHidden()
            }
            line
            stack("Основная кнопка","computermouse"){
                Picker("Основная кнопка",selection:$desk.edit.buttons){
                    Text("Левая").tag(2);Text("Правая").tag(1)
                    if desk.edit.buttons==0 {Text("Обе").tag(0)}
                }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:.infinity)
            }.padding(.vertical,17)
            line
            Text("Нажми левую или правую кнопку на модели, чтобы сделать её основной.").font(.callout).foregroundStyle(Color.muted).padding(.horizontal,21).frame(height:74)
        }
    }
    private func stack<C:View>(_ title:String,_ icon:String,@ViewBuilder _ content:()->C)->some View {
        VStack(alignment:.leading,spacing:6) {
            Label(title,systemImage:icon).font(.system(size:12.5,weight:.medium))
            content().frame(maxWidth:.infinity,alignment:.leading).controlSize(.regular)
        }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,21).frame(height:64)
    }
    private func direction(_ label:String,_ icon:String,value:Binding<WheelDirection>)->some View {
        stack(label,icon){
            Picker(label,selection:value){
                ForEach(WheelDirection.allCases,id:\.rawValue){ d in Text(d.title).tag(d) }
            }.pickerStyle(.segmented).frame(maxWidth:.infinity).labelsHidden()
        }
    }
    private var scrolling:some View {
        let wheel=percent(\.wheel)
        return Surface {
            SliderLine(title:"Скорость прокрутки",icon:"arrow.up.arrow.down",result:"\(Int(wheel.wrappedValue.rounded())) %",low:"Медленнее",high:"Быстрее",value:wheel,range:20...250,step:1)
            line
            stack("Плавная прокрутка","water.waves"){
                Picker("Плавная прокрутка",selection:$desk.edit.mouse.smooth){
                    ForEach(SmoothMode.allCases,id:\.rawValue){m in Text(m.title).tag(m)}
                }.pickerStyle(.segmented).frame(maxWidth:.infinity).labelsHidden()
            }
            if desk.edit.mouse.smooth != .off {
                stack("Сглаживание","waveform.path"){
                    Picker("Сглаживание",selection:$desk.edit.mouse.amount) {
                        ForEach(SmoothAmount.allCases,id:\.rawValue){m in Text(m.title).tag(m)}
                    }.labelsHidden().pickerStyle(.segmented).frame(maxWidth:.infinity)
                }
            }
            line
            direction("Направление колеса","computermouse",value:$desk.edit.mouse.wheelDirection)
            direction("Направление трекпада","rectangle.and.hand.point.up.left",value:$desk.edit.mouse.padDirection).padding(.bottom,5)
        }
    }
    private func set(_ target:MouseTrigger,_ action:MouseAction) {
        selected=target
        if action == .custom {
            chord=desk.edit.mouse.binding(target).shortcut ?? MouseShortcut()
            custom=target
        } else {
            let reset=action == .standard && (target.wheel || target == .middle)
            desk.edit.mouse.set(target,MouseBinding(reset ? .inherit:action))
        }
    }
    private func choices(_ values:[MouseAction],_ t:MouseTrigger)->some View {
        ForEach(values,id:\.rawValue) {item in
            Button {set(t,item)} label:{
                if item==displayed(t).action { Label(item.title,systemImage:"checkmark") }
                else { Text(item.title) }
            }
        }
    }
    private func displayed(_ t:MouseTrigger)->MouseBinding {
        let v=desk.edit.mouse.binding(t)
        if v.action == .inherit && (t.wheel || t == .middle) {return MouseBinding(.standard)}
        return v
    }
    private func buttonRow(_ target:MouseTrigger)->some View {
        let lit=(hover ?? selected)==target
        let chosen=displayed(target)
        return HStack(spacing:12){
            Button {selected=target} label:{
                MouseMarker(trigger:target,active:lit).frame(width:29,height:52).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Подсветить · "+target.title)
             .accessibilityAddTraits(selected==target ? .isSelected:[])
            VStack(alignment:.leading,spacing:4){
                Button {selected=target} label:{
                    HStack {
                        Text(target.title).font(.system(size:13,weight:.semibold)).lineLimit(1)
                        Spacer()
                        if let key=chosen.key,chosen.action != .custom {
                            Text(key.title).font(.callout).foregroundStyle(Color.muted)
                        }
                    }.frame(height:18).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    Menu {
                        choices((target.wheel || target == .middle) ? [.standard,.disable]:[.inherit,.standard,.disable],target)
                        Divider()
                        choices([.back,.forward,.prevTab,.nextTab,.newTab],target)
                        Divider()
                        choices([.copy,.paste,.undo,.redo],target)
                        Divider()
                        choices([.zoomIn,.zoomOut,.actualSize,.top,.bottom,.pageUp,.pageDown],target)
                        Divider()
                        choices([.custom],target)
                    } label:{
                        HStack{
                            Text(chosen.title).lineLimit(1)
                            Spacer()
                            Image(systemName:"chevron.up.chevron.down").font(.system(size:10,weight:.semibold))
                        }.font(.system(size:12.5,weight:.medium)).foregroundStyle(Color.blueInk)
                         .padding(.horizontal,10).frame(maxWidth:.infinity).frame(height:26)
                         .background(lit ? Color.panel:Color.rail,in:RoundedRectangle(cornerRadius:7))
                         .contentShape(Rectangle())
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden)
                     .accessibilityLabel(target.title).accessibilityValue(chosen.title)
            }
        }.padding(.horizontal,13).frame(height:69)
         .background(lit ? Color.soft:.clear,in:RoundedRectangle(cornerRadius:11))
         .contentShape(Rectangle()).onHover{on in if on {hover=target} else if hover==target {hover=nil}}
    }
    private var buttons:some View {
        Surface {
            VStack(spacing:1) {
                ForEach(MouseTrigger.allCases){target in buttonRow(target)}
            }.padding(6)
        }.animation(reduceMotion ? nil:.easeInOut(duration:0.14),value:hover ?? selected)
    }
    private var hint:String {
        switch desk.mousePage {
        case .pointer:return cursorEnabled ? "При быстрых движениях курсор проходит большее расстояние. 100 % — исходная скорость." : "Без ускорения движение зависит от датчика мыши. При включении вернётся сохранённая скорость."
        case .scroll:return "Меняется только вертикальная прокрутка. «По правилу» включает сглаживание в программах из автопрофилей с соответствующим действием."
        case .buttons:return "Выбери кнопку на модели и задай действие справа. Своё назначение заменит правило приложения."
        }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            tabs
            GeometryReader { geo in
                let stageWidth=max(230,min(306,geo.size.width-367))
                HStack(alignment:.top,spacing:15) {
                    SaturnStage(page:desk.mousePage,primary:$desk.edit.buttons,selected:$selected,hover:$hover)
                        .frame(width:stageWidth,height:361)
                    Group {
                        switch desk.mousePage {
                        case .pointer:pointer
                        case .scroll:scrolling
                        case .buttons:buttons
                        }
                    }.frame(width:max(1,geo.size.width-stageWidth-15))
                }
            }.frame(height:361)
            if desk.mousePage != .pointer && !desk.mouseAccess {
                HStack(spacing:10) {
                    Image(systemName:"hand.raised").foregroundStyle(Color.blueInk)
                    Text("Для кнопок и прокрутки разреши доступ к нужным приложениям.").font(.system(size:12)).fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:0)
                    Button("Разрешить…"){MouseAccess.request()}.buttonStyle(ActionStyle())
                }.padding(.horizontal,13).padding(.vertical,7).background(Color.soft,in:RoundedRectangle(cornerRadius:11))
            } else if desk.mousePage != .pointer && !desk.soleMouse && desk.hardware.connected(.mouse) {
                Text("Подключено несколько мышей. Обработка кнопок и колеса приостановлена.").font(.system(size:12)).foregroundStyle(Color.muted)
            } else {
                Text(hint).font(.system(size:12)).foregroundStyle(Color.muted).fixedSize(horizontal:false,vertical:true)
            }
        }
        .animation(reduceMotion ? nil:.easeInOut(duration:0.2),value:desk.mousePage)
        .animation(reduceMotion ? nil:.easeInOut(duration:0.18),value:desk.edit.mouse.smooth)
        .onChange(of:custom){_,new in desk.mouseEditorOpen=(new != nil)}
        .onDisappear{desk.mouseEditorOpen=false}
        .sheet(item:$custom){target in
            ShortcutSheet(target:target,value:$chord,confirm:{
                desk.edit.mouse.set(target,MouseBinding(.custom,shortcut:chord))
                custom=nil
            },cancel:{custom=nil}).background(Color.paper).foregroundStyle(Color.ink).tint(Color.accent)
        }
    }
}
struct ShortcutSheet:View {
    let target:MouseTrigger
    @Binding var value:MouseShortcut
    let confirm:()->Void
    let cancel:()->Void
    var body:some View {
        VStack(alignment:.leading,spacing:18){
            SheetTitle(title:target.title)
            Text("Выбери модификаторы и клавишу для сочетания.").foregroundStyle(Color.muted)
            HStack(spacing:8) {
                ForEach(ShortcutMod.allCases,id:\.rawValue){m in
                    let selected=value.mods.contains(m)
                    Button {if selected {value.mods.remove(m)} else {value.mods.insert(m)}} label:{
                        Text(m.glyph+" "+m.titles).frame(maxWidth:.infinity).frame(height:32)
                          .foregroundStyle(selected ? Color.blueInk:Color.ink)
                          .background(selected ? Color.soft:Color.panel,in:RoundedRectangle(cornerRadius:8))
                          .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(selected ? Color.accent:Color.line))
                          .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
                }
            }
            HStack {
                Picker("Клавиша",selection:$value.code) {
                    ForEach(MouseShortcut.keys,id:\.0){item in Text(item.1).tag(item.0)}
                }.frame(width:185)
                Spacer()
                Text(value.title).font(.system(size:18,weight:.semibold)).foregroundStyle(Color.blueInk)
            }
            HStack {
                Spacer()
                Button("Отмена",action:cancel).buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
                Button("Готово",action:confirm).buttonStyle(ActionStyle(primary:true)).keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width:465)
    }
}

final class ProbeView:NSView {
    var report:((MouseTrigger)->Void)?
    override func otherMouseDown(with event:NSEvent) {
        if let button=MouseTrigger.button(Int64(event.buttonNumber)){report?(button)}
    }
    override func scrollWheel(with event:NSEvent) {
        guard !event.hasPreciseScrollingDeltas, event.scrollingDeltaY != 0 else{return}
        report?((event.scrollingDeltaY>0) != event.isDirectionInvertedFromDevice ? .wheelUp:.wheelDown)
    }
}
struct MouseProbe:NSViewRepresentable {
    let report:(MouseTrigger)->Void
    func makeNSView(context:Context)->ProbeView {let v=ProbeView();v.report=report;return v}
    func updateNSView(_ view:ProbeView,context:Context){view.report=report}
}
