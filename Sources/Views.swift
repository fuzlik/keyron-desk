import SwiftUI
import AppKit

struct Surface<Content:View>:View {
    @ViewBuilder var content:()->Content
    var body: some View {
        VStack(spacing:0,content:content).frame(maxWidth:.infinity)
          .frost(17)
    }
}
struct Tag:View {
    let title:String
    var body:some View {
        Text(title.uppercased()).font(.system(size:10,weight:.bold)).tracking(1.3).foregroundStyle(Color.muted)
    }
}
struct ActionStyle:ButtonStyle {
    var primary=false
    private let accent=DeskAccent.current
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.system(size:13,weight:.semibold)).padding(.horizontal,15).frame(height:34)
          .foregroundStyle(!enabled ? Color.muted:primary ? Color.white:Color.ink)
          .background(!enabled ? Color.ink.opacity(0.08):primary ? accent.solid:Color.panel.opacity(0.82),in:RoundedRectangle(cornerRadius:15,style:.continuous))
          .overlay(RoundedRectangle(cornerRadius:15,style:.continuous).strokeBorder(primary ? Color.clear:Color.line))
          .opacity(!enabled ? 0.78 : configuration.isPressed ? 0.7 : 1)
          .contentShape(Rectangle())
    }
}
struct Sidebar:View {
    @ObservedObject var desk:Desk
    @Namespace var selection
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    private func tab(_ device:UnitKind?)->some View {
        let active=device.map{!desk.showHome && desk.unit==$0} ?? desk.showHome
        return Button{
            withAnimation(reduceMotion ? nil:.easeInOut(duration:0.19)){
                if let device {desk.openDevice(device)} else {desk.showHome=true}
            }
        }label:{
            HStack(spacing:10){
                Image(systemName:device?.icon ?? "square.grid.2x2").font(.system(size:16,weight:.medium)).frame(width:22)
                Text(device?.name ?? "Обзор").font(.system(size:14,weight:.semibold))
                Spacer()
                if let device {Circle().fill(desk.hardware.connected(device) ? Color.good:Color.muted.opacity(0.45)).frame(width:7,height:7)}
            }.padding(.horizontal,12).frame(height:39)
            .foregroundStyle(active ? Color.blueInk:Color.ink)
            .background{if active {RoundedRectangle(cornerRadius:15,style:.continuous).fill(Color.soft).matchedGeometryEffect(id:"tab",in:selection)}}
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
    }
    private func nav(_ name:String,_ symbol:String,_ sheet:Overlay)->some View {
        Button{desk.overlay=sheet}label:{
            HStack(spacing:9){
                Image(systemName:symbol).font(.system(size:15,weight:.medium)).frame(width:20)
                Text(name).font(.system(size:13,weight:.medium)).lineLimit(1).minimumScaleFactor(0.92)
                Spacer(minLength:0)
                if sheet.id==Overlay.rules.id {Circle().fill(desk.rules.enabled ? Color.good:Color.muted).frame(width:7,height:7)}
            }.padding(.horizontal,10).frame(height:34).contentShape(Rectangle())
        }.buttonStyle(.plain).foregroundStyle(Color.ink)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:10) {
                Button{desk.onShowMenu?()}label:{Brand().id(desk.library.accent)}.buttonStyle(.plain).help("Быстрые настройки").accessibilityLabel("Быстрые настройки")
                Text("Keyron Desk").font(.system(size:17.5,weight:.bold)).tracking(-0.45)
            }.padding(.leading,9).padding(.bottom,19)
            VStack(spacing:3) {
                tab(nil)
                tab(.keyboard)
                tab(.mouse)
            }
            Divider().padding(.horizontal,9).padding(.vertical,13)
            HStack {
                Tag(title:"Профили");Spacer()
                Button{desk.askName()} label:{Image(systemName:"plus").font(.system(size:13,weight:.semibold)).frame(width:23,height:23)}
                  .buttonStyle(.plain).help("Создать профиль из текущих настроек").accessibilityLabel("Создать профиль")
            }.padding(.horizontal,11).padding(.bottom,7)
            ScrollView {
                VStack(spacing:4) {
                    ForEach(desk.library.profiles){p in
                        HStack(spacing:2){
                            Button {desk.choose(p.id)} label:{
                                HStack(spacing:10){
                                    Image(systemName:p.symbol=="pen.tip" ? "pencil.and.outline":p.symbol).frame(width:21).font(.system(size:14,weight:.medium))
                                    Text(p.name).lineLimit(1).font(.system(size:13,weight:desk.selected==p.id ? .semibold:.medium))
                                    Spacer(minLength:0)
                                    if desk.library.activeID==p.id {
                                        Image(systemName:"checkmark").font(.system(size:11,weight:.bold)).foregroundStyle(Color.accent).help("Активный профиль")
                                    }
                                }.frame(height:34).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Menu {
                                Button("Переименовать"){desk.askName(p.id)}
                                Button("Удалить",role:.destructive){desk.remove(p)}.disabled(p.id==desk.library.activeID)
                            }label:{Image(systemName:"ellipsis").foregroundStyle(Color.muted).frame(width:22,height:30)}
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Действия с профилем \(p.name)")
                        }.padding(.leading,13).padding(.trailing,8)
                        .background(desk.selected==p.id ? Color.panel.opacity(0.76):Color.clear,in:RoundedRectangle(cornerRadius:10,style:.continuous))
                        .overlay(RoundedRectangle(cornerRadius:10,style:.continuous).strokeBorder(desk.selected==p.id ? Color.line.opacity(0.58):Color.clear,lineWidth:0.7))
                    }
                }
            }.scrollIndicators(.hidden).padding(.bottom,5)
            Divider().padding(.horizontal,9).padding(.bottom,6)
            nav("Автопрофили","square.stack.3d.up",.rules)
            nav("Перенос настроек","arrow.up.arrow.down.square",.transfer).help("Экспорт и импорт настроек в JSON")
            nav("Настройки","gearshape",.settings)
        }.padding(.horizontal,11).padding(.top,40).padding(.bottom,11).frame(width:209).lens(24)
    }
}
struct SliderLine:View {
    let title:String
    let icon:String
    let result:String
    let low:String
    let high:String
    @Binding var value:Double
    let range:ClosedRange<Double>
    let step:Double
    var body:some View {
        VStack(spacing:8) {
            HStack(spacing:9) {
                Image(systemName:icon).font(.system(size:15,weight:.medium)).frame(width:20).foregroundStyle(Color.muted)
                Text(title).font(.system(size:14,weight:.medium))
                Spacer()
                Text(result).monospacedDigit().font(.system(size:13,weight:.semibold)).foregroundStyle(Color.blueInk)
                    .padding(.horizontal,9).frame(minWidth:62,minHeight:24).background(Color.soft,in:RoundedRectangle(cornerRadius:7))
            }
            Slider(value:Binding(get:{value},set:{value=(($0/step).rounded())*step}),in:range).labelsHidden().tint(Color.accent).controlSize(.regular)
                .accessibilityLabel(title).accessibilityValue(result)
            HStack {Text(low);Spacer();Text(high)}.font(.system(size:11,weight:.medium)).foregroundStyle(Color.muted)
        }.padding(.horizontal,22).padding(.vertical,12)
    }
}
struct Footer:View {
    @ObservedObject var desk:Desk
    var hint:String {
        if desk.dirty {return "Есть несохранённые изменения"}
        if !desk.isActive {return "Сейчас активен «\(desk.library.active.name)»"}
        if let message=desk.keyProblem {return message}
        if let message=desk.autoProblem {return message}
        if desk.outOfSync {return "Устройство использует другие настройки"}
        if let saved=desk.saved{return saved}
        if (desk.library.active.tuning.mouse.needsEvents || !desk.library.active.tuning.programs.isEmpty) && !desk.mouseAccess {return "Для части настроек нужен доступ"}
        if desk.hardware.online.count<2 {return Disk.automatic ? "Профиль включится при подключении" : "Одно из устройств отключено"}
        if desk.manualProfile {return "Профиль выбран вручную · "+desk.library.active.name}
        if let rule=desk.currentRule {return "\(rule)  ·  \(desk.library.active.name)"}
        return "Активен «\(desk.library.active.name)»"
    }
    var body:some View {
        HStack(spacing:10) {
            Image(systemName:desk.canApply ? "circle.dotted":"checkmark.circle.fill")
              .foregroundStyle(desk.canApply ? Color.accent:Color.good).font(.system(size:15))
            Text(hint).font(.system(size:12,weight:.medium)).foregroundStyle(Color.muted).lineLimit(1).help(hint)
            Spacer()
            if desk.manualProfile && !desk.dirty {
                Button("Вернуть авто"){
                    do {try desk.resumeProfiles()}catch{desk.error=error.localizedDescription}
                }.buttonStyle(ActionStyle())
            }
            if desk.dirty {
                Button("Отменить"){desk.edit=desk.profile.tuning;desk.saved=nil}.buttonStyle(ActionStyle())
            }
            Button("Применить"){desk.apply()}.buttonStyle(ActionStyle(primary:true)).disabled(!desk.canApply).keyboardShortcut("s",modifiers:.command)
        }.padding(.horizontal,17).frame(height:58).lens(21).padding(.horizontal,24).padding(.bottom,15)
    }
}
struct Root: View {
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @ObservedObject var desk:Desk
    var body: some View {
        HStack(spacing:0){
            Sidebar(desk:desk).padding(.leading,10).padding(.vertical,10)
            VStack(spacing:0) {
                if desk.showHome {
                    Overview(desk:desk)
                } else {
                ScrollView {
                    VStack(alignment:.leading,spacing:0) {
                        BoardTitle(desk:desk)
                        Group {
                            if desk.unit == .keyboard {ScoutSettings(desk:desk)}
                            else {MouseSettings(desk:desk)}
                        }.animation(reduceMotion ? nil:.easeInOut(duration:0.2),value:desk.unit)
                    }.padding(.horizontal,24).padding(.top,36).padding(.bottom,14).frame(maxWidth:900)
                }.frame(maxWidth:.infinity)
                }
                Footer(desk:desk).id(desk.library.accent)
            }.frame(maxWidth:.infinity)
        }.foregroundStyle(Color.ink).tint(desk.library.accent.tint)
          .background(DeskBackdrop(accent:desk.library.accent)
            .animation(reduceMotion ? nil:.easeInOut(duration:0.28),value:desk.library.accent))
          .frame(minWidth:894,minHeight:666).ignoresSafeArea()
          .sheet(item:$desk.overlay) { item in
              Group {
                switch item {
                case .editKey(let k):
                    KeyEditor(key:k,tuning:desk.edit){result in
                        if let result {
                            desk.edit.mapping=result.mapping
                            desk.edit.programs=result.programs
                        }
                        desk.overlay=nil
                    }
                case .rules: AppRulesSheet(desk:desk,draft:desk.rules)
                case .name: NameSheet(desk:desk)
                case .test: TestSheet(desk:desk)
                case .transfer: TransferSheet(desk:desk)
                case .settings: OptionsSheet(desk:desk)
                }
              }.foregroundStyle(Color.ink).tint(desk.library.accent.tint).background(DeskBackdrop(accent:desk.library.accent))
          }
          .alert("Не удалось сохранить",isPresented:Binding(get:{desk.error != nil},set:{if !$0{desk.error=nil}})){Button("OK"){desk.error=nil}}message:{Text(desk.error ?? "")}
          .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in desk.refresh()}
    }
}
