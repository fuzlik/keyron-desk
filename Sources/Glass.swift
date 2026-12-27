import SwiftUI
import AppKit

// The system takes care of glass highlights, contrast, and the transparency setting.
struct Lens:ViewModifier {
    let radius:CGFloat
    @Environment(\.accessibilityReduceTransparency) var solid
    func body(content:Content)->some View {
        let rect=RoundedRectangle(cornerRadius:radius,style:.continuous)
        if solid {
            content.background(Color.panel,in:rect).overlay(rect.strokeBorder(Color.line))
        } else if #available(macOS 26.0,*) {
            content.background(rect.fill(Color.panel.opacity(0.13)))
                .glassEffect(.regular,in:rect)
                .overlay(rect.strokeBorder(.white.opacity(0.11),lineWidth:0.65))
        } else {
            content.background(.regularMaterial,in:rect).overlay(rect.strokeBorder(.white.opacity(0.24)))
        }
    }
}
extension View {
    func lens(_ radius:CGFloat=18)->some View {modifier(Lens(radius:radius))}
}
struct Frost:ViewModifier {
    let radius:CGFloat
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceTransparency) var solid
    func body(content:Content)->some View {
        let shape=RoundedRectangle(cornerRadius:radius,style:.continuous)
        let dark=scheme == .dark
        let fill=LinearGradient(colors:dark ? [Color(0x465269).opacity(0.38),Color(0x191f31).opacity(0.62)]:[.white.opacity(0.87),.white.opacity(0.50)],startPoint:.topLeading,endPoint:.bottomTrailing)
        let edge=LinearGradient(colors:[.white.opacity(dark ? 0.39:0.94),.white.opacity(dark ? 0.08:0.46),.white.opacity(dark ? 0.20:0.85)],startPoint:.topLeading,endPoint:.bottomTrailing)
        content.background{
            if solid {shape.fill(Color.panel)}
            else {shape.fill(fill)}
        }
        .overlay(shape.strokeBorder(edge,lineWidth:1))
        .shadow(color:Color(0x0c1835).opacity(dark ? 0.13:0.045),radius:12,y:6)
    }
}
extension View {
    func frost(_ radius:CGFloat=22)->some View {modifier(Frost(radius:radius))}
}
struct DeskBackdrop:View {
    let accent:DeskAccent
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceTransparency) var solid
    var body:some View {
        let dark=scheme == .dark
        ZStack {
            LinearGradient(colors:[Color(0xe4eaf5,0x15192a),Color(0xf5f8fe,0x101421),Color(0xdce9f5,0x171f30)],startPoint:.topLeading,endPoint:.bottomTrailing)
            if !solid {
                GeometryReader{geo in
                    let w=geo.size.width,h=geo.size.height
                    RadialGradient(colors:[accent.tint.opacity(dark ? 0.37:0.32),.clear],center:UnitPoint(x:0.82,y:0.17),startRadius:0,endRadius:w*0.52)
                    RadialGradient(colors:[accent.reflection.opacity(dark ? 0.22:0.36),.clear],center:UnitPoint(x:0.21,y:0.74),startRadius:2,endRadius:h*0.68)
                    RadialGradient(colors:[accent.highlight.opacity(0.22),.clear],center:UnitPoint(x:0.93,y:0.99),startRadius:0,endRadius:w*0.44)
                    Canvas {ctx,size in
                        var path=Path()
                        path.move(to:CGPoint(x:0,y:h*0.84))
                        path.addCurve(to:CGPoint(x:w,y:h*0.12),control1:CGPoint(x:w*0.56,y:h*0.99),control2:CGPoint(x:w*0.64,y:h*0.24))
                        path.addLine(to:CGPoint(x:w,y:h*0.88))
                        path.addCurve(to:CGPoint(x:0,y:h*0.87),control1:CGPoint(x:w*0.6,y:-h*0.18),control2:CGPoint(x:w*0.37,y:h*1.14))
                        path.closeSubpath()
                        ctx.fill(path,with:.linearGradient(Gradient(colors:[accent.tint.opacity(0.035),accent.highlight.opacity(0.11),accent.reflection.opacity(0.055)]),startPoint:.zero,endPoint:CGPoint(x:w,y:h)))
                    }.blur(radius:20)
                }
            }
        }.ignoresSafeArea().allowsHitTesting(false)
    }
}
struct Palette:View {
    @ObservedObject var desk:Desk
    @Environment(\.accessibilityReduceMotion) var reduce
    var body:some View {
        HStack(spacing:4) {
            ForEach(DeskAccent.allCases,id:\.rawValue) {color in
                let selected=color==desk.library.accent
                Button{desk.chooseAccent(color)} label:{
                    Circle().fill(LinearGradient(colors:[color.highlight,color.solid],startPoint:.topLeading,endPoint:.bottomTrailing))
                        .frame(width:19,height:19)
                        .overlay(Circle().strokeBorder(.white.opacity(0.35)))
                        .overlay{if selected {Image(systemName:"checkmark").font(.system(size:10,weight:.bold)).foregroundStyle(.white)}}
                        .frame(width:26,height:26)
                        .overlay(Circle().strokeBorder(selected ? Color.ink.opacity(0.78):Color.clear,lineWidth:1.45))
                        .contentShape(Circle())
                }.buttonStyle(.plain)
                 .accessibilityLabel("Цвет · "+color.name).accessibilityAddTraits(selected ? .isSelected:[])
                 .help("Цвет интерфейса · "+color.name)
            }
        }.padding(.horizontal,9).frame(height:40).lens(20)
         .animation(reduce ? nil:.easeInOut(duration:0.18),value:desk.library.accent)
    }
}
private struct RoundTool:View {
    let symbol:String,title:String
    let action:()->Void
    @State private var over=false
    var body:some View {
        Button(action:action){
            Image(systemName:symbol).font(.system(size:13,weight:.semibold)).foregroundStyle(over ? Color.blueInk:Color.ink)
                .frame(width:34,height:34).contentShape(Circle())
        }.buttonStyle(.plain).lens(17).onHover{over=$0}.help(title).accessibilityLabel(title)
    }
}

private struct ProductCard:View {
    let unit:UnitKind
    @ObservedObject var desk:Desk
    @ObservedObject var power:ChargeMonitor
    @Binding var large:UnitKind?
    @State private var reset=0
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.colorScheme) var scheme
    private var board:Bool {unit == .keyboard}
    private var zoomed:Bool {large==unit}
    private var charge:some View {
        let connected=desk.hardware.connected(unit)
        let percentage=power.percent(unit,on:desk.hardware)
        return HStack(spacing:5){
            Circle().fill(connected ? Color.good:Color.muted).frame(width:7,height:7)
            Text(connected ? "Подключена":"Отключена")
            if connected,let percentage {
                let level=max(0,min(100,Int((Double(percentage)/25).rounded())*25))
                Text("·")
                Image(systemName:"battery.\(level)percent").font(.system(size:16))
                    .foregroundStyle(percentage<=15 ? Color.orange:Color.muted)
                Text("\(percentage) %").monospacedDigit()
            }
        }.font(.system(size:11.5,weight:.medium)).foregroundStyle(Color.muted).lineLimit(1).fixedSize()
         .help(connected && percentage==nil ? "Заряд пока недоступен":unit.model)
    }
    private var product:some View {
        GeometryReader{geo in
            let w=geo.size.width,h=geo.size.height
            let theme=desk.library.accent
            ZStack{
                RadialGradient(colors:[theme.highlight.opacity(0.25),theme.highlight.opacity(0.08),.clear],center:.center,startRadius:1,endRadius:min(w*0.70,h*0.69))
                Canvas {ctx,size in
                    let sw=board ? min(w*0.54,h*1.24):min(h*0.46,w*0.49)
                    let sh=board ? min(h*0.35,w*0.21):min(h*0.55,w*0.69)
                    ctx.translateBy(x:w*0.5,y:h*0.53+(board ? min(h*0.11,w*0.065):h*0.08))
                    ctx.rotate(by:.degrees(board ? 7:-10))
                    ctx.scaleBy(x:sw,y:sh)
                    let dark=Color(0x0c142b).opacity(scheme == .dark ? 0.48:0.32)
                    ctx.fill(Path(ellipseIn:CGRect(x:-1,y:-1,width:2,height:2)),with:.radialGradient(Gradient(colors:[dark,dark.opacity(0.68),.clear]),center:.zero,startRadius:0,endRadius:1))
                }.allowsHitTesting(false)
                #if PREVIEW
                let scene=ProductScene(unit)
                let _=scene.palette(theme.capColor,theme.lightColor)
                Image(nsImage:scene.snapshot(CGSize(width:max(w*2,2),height:max(h*2,2)))).resizable().scaledToFit()
                #else
                OrbitView(device:unit,tint:theme,live:desk.live,resetNumber:reset)
                #endif
            }.frame(width:w,height:h)
        }.clipped().accessibilityElement(children:.ignore).accessibilityLabel(unit.model+" · трёхмерная модель")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            VStack(alignment:.leading,spacing:7){
                Text(board ? "Scout G953":"WM-T08-1").font(.system(size:21,weight:.semibold)).tracking(-0.45).lineLimit(1)
                charge
            }.frame(maxWidth:.infinity,alignment:.leading).overlay(alignment:.topTrailing){
                RoundTool(symbol:zoomed ? "arrow.down.right.and.arrow.up.left":"arrow.up.left.and.arrow.down.right",title:(zoomed ? "Свернуть ":"Увеличить ")+unit.model){
                    withAnimation(reduceMotion ? nil:.easeInOut(duration:0.24)) {large=zoomed ? nil:unit}
                }
            }.padding(.horizontal,17).padding(.top,17)
            product.padding(.vertical,4).padding(.horizontal,4)
            HStack(spacing:7){
                Button {desk.openDevice(unit)} label:{
                    HStack(spacing:7){
                        Image(systemName:unit.icon).font(.system(size:14,weight:.medium))
                        Text("Настроить").font(.system(size:13,weight:.semibold))
                        Image(systemName:"arrow.up.right").font(.system(size:10,weight:.bold))
                    }.foregroundStyle(Color.blueInk).padding(.horizontal,14).frame(height:34).contentShape(Capsule())
                }.buttonStyle(.plain).lens(17).accessibilityLabel(board ? "Настроить клавиатуру":"Настроить мышь")
                Spacer(minLength:0)
                RoundTool(symbol:"arrow.counterclockwise",title:"Вернуть ракурс "+unit.model){reset+=1}
            }.padding(.horizontal,16).padding(.bottom,16)
        }.frost(25)
    }
}

struct Overview:View {
    @ObservedObject var desk:Desk
    @StateObject private var power=ChargeMonitor()
    @State private var large:UnitKind?
    @Environment(\.accessibilityReduceMotion) var reduce
    @Environment(\.controlActiveState) var state
    private var header:some View {
        HStack {
            VStack(alignment:.leading,spacing:6) {
                Text("Мои устройства").font(.system(size:29,weight:.bold)).tracking(-0.85)
                HStack(spacing:6){
                    Image(systemName:"rotate.3d").font(.system(size:15))
                    Text("Перетаскивай модель, чтобы повернуть её").font(.system(size:12,weight:.medium))
                }.foregroundStyle(Color.muted)
            }
            Spacer()
            Palette(desk:desk)
        }
    }
    private var response:some View {
        HStack(spacing:13) {
            Image(systemName:"waveform").font(.system(size:19,weight:.medium))
                .foregroundStyle(Color.blueInk).frame(width:40,height:40).background(Color.soft,in:Circle())
            VStack(alignment:.leading,spacing:5){
                Text("Отклик на нажатия").font(.system(size:14,weight:.semibold))
                Text(desk.liveEnabled ? "Клавиши и кнопки подсвечиваются, пока это окно активно.":"Включи, чтобы проверить нажатия на моделях.")
                    .font(.system(size:12)).foregroundStyle(Color.muted).fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:4)
            Toggle("Отклик на нажатия",isOn:$desk.liveEnabled).toggleStyle(.switch).labelsHidden().tint(Color.accent)
        }.padding(.horizontal,18).frame(height:76).frost()
        .help("Показывает события, которые macOS передаёт этому окну. Подойдут и встроенные устройства MacBook. Ввод не записывается.")
    }
    var body:some View {
        VStack(alignment:.leading,spacing:20){
            header
            GeometryReader {geo in
                let mouseWidth=max(232,geo.size.width*0.355)
                HStack(spacing:16) {
                    if large != .mouse {
                        ProductCard(unit:.keyboard,desk:desk,power:power,large:$large)
                            .frame(width:large == nil ? max(1,geo.size.width-16-mouseWidth):geo.size.width)
                    }
                    if large != .keyboard {
                        ProductCard(unit:.mouse,desk:desk,power:power,large:$large)
                            .frame(width:large == nil ? mouseWidth:geo.size.width)
                    }
                }.frame(height:geo.size.height)
            }.frame(minHeight:310)
            response
        }.padding(.horizontal,24).padding(.top,37).padding(.bottom,16)
        .onAppear{
            #if PREVIEW
            power.set(Preview.batteries,for:desk.hardware)
            #else
            if state != .inactive {power.start(desk)}
            #endif
        }.onChange(of:state){_,new in
            #if !PREVIEW
            if new == .inactive {power.stop();desk.live.clear()} else {power.start(desk)}
            #endif
        }.onDisappear {power.stop();desk.live.clear()}
    }
}
