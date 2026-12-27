import SwiftUI

extension MouseTrigger {
    var number:Int {
        switch self {case .back:return 1;case .forward:return 2;case .middle:return 3;case .wheelUp:return 4;case .wheelDown:return 5}
    }
    var anchor:CGPoint {
        switch self {
        case .back:return CGPoint(x:83,y:249)
        case .forward:return CGPoint(x:86,y:213)
        case .middle:return CGPoint(x:179,y:106)
        case .wheelUp:return CGPoint(x:179,y:83)
        case .wheelDown:return CGPoint(x:179,y:129)
        }
    }
    var callout:CGPoint {
        switch self {
        case .back:return CGPoint(x:23,y:277)
        case .forward:return CGPoint(x:23,y:188)
        case .middle:return CGPoint(x:297,y:106)
        case .wheelUp:return CGPoint(x:297,y:49)
        case .wheelDown:return CGPoint(x:297,y:163)
        }
    }
}

// One drawing coordinate system for the shell, illuminated areas and hit regions.
private enum SaturnBody {
    static func p(_ x:CGFloat,_ y:CGFloat)->CGPoint {CGPoint(x:x,y:y)}
    static func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat)->Path {
        Path(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerRadius:r)
    }
    static func gradient(_ colors:[Int],_ from:CGPoint,_ to:CGPoint)->GraphicsContext.Shading {
        .linearGradient(Gradient(colors:colors.map{Color($0)}),startPoint:from,endPoint:to)
    }
    static func edge(_ c:inout GraphicsContext,_ shape:Path,_ color:Color,_ w:CGFloat=1) {
        c.stroke(shape,with:.color(color),style:StrokeStyle(lineWidth:w,lineCap:.round,lineJoin:.round))
    }
    static let shell=Path { a in
        a.move(to:p(69,91))
        a.addCurve(to:p(107,33),control1:p(75,54),control2:p(87,35))
        a.addCurve(to:p(232,31),control1:p(138,29),control2:p(205,27))
        a.addCurve(to:p(272,112),control1:p(265,36),control2:p(268,71))
        a.addCurve(to:p(274,273),control1:p(276,186),control2:p(290,200))
        a.addCurve(to:p(156,383),control1:p(263,343),control2:p(226,390))
        a.addCurve(to:p(42,313),control1:p(108,377),control2:p(50,350))
        a.addCurve(to:p(54,245),control1:p(33,281),control2:p(51,272))
        a.addCurve(to:p(69,91),control1:p(68,182),control2:p(57,147))
        a.closeSubpath()
    }
    static let palm=Path { a in
        a.move(to:p(86,97))
        a.addCurve(to:p(114,32),control1:p(90,60),control2:p(94,35))
        a.addCurve(to:p(236,33),control1:p(136,29),control2:p(202,26))
        a.addCurve(to:p(267,126),control1:p(260,39),control2:p(267,70))
        a.addCurve(to:p(269,279),control1:p(267,178),control2:p(292,206))
        a.addCurve(to:p(163,377),control1:p(258,350),control2:p(222,383))
        a.addCurve(to:p(100,304),control1:p(123,372),control2:p(102,340))
        a.addCurve(to:p(105,193),control1:p(96,277),control2:p(108,230))
        a.addCurve(to:p(86,97),control1:p(103,158),control2:p(82,146))
        a.closeSubpath()
    }
    static let split=Path { a in
        a.move(to:p(105,208))
        a.addCurve(to:p(270,175),control1:p(167,211),control2:p(242,200))
    }
    static let left=Path { a in
        a.move(to:p(82,20));a.addLine(to:p(178,20));a.addLine(to:p(179,204))
        a.addQuadCurve(to:p(90,208),control:p(137,211)); a.closeSubpath()
    }
    static let right=Path { a in
        a.move(to:p(178,20));a.addLine(to:p(282,22));a.addLine(to:p(274,173))
        a.addQuadCurve(to:p(179,204),control:p(242,198));a.closeSubpath()
    }
    static func side(_ target:MouseTrigger)->Path {
        let q=target.anchor
        let a=rect(-8,-16,16,32,6)
        return a.applying(CGAffineTransform(translationX:q.x,y:q.y).rotated(by:0.09))
    }
    static let chrome=[0x44484e,0xd4d8dc,0x93979d,0xf5f6f7,0x8c9198,0x474b53,0xb9c0c6]
    static func roller(_ c:inout GraphicsContext,center:CGPoint,width:CGFloat,length:CGFloat,angle:CGFloat) {
        var g=c
        g.translateBy(x:center.x,y:center.y);g.rotate(by:.radians(angle))
        let x=width/2,y=length/2
        let rim=rect(-x-4,-y-5,width+8,length+10,x+3)
        g.fill(rim,with:gradient([0x0c0d0f,0x181a1d,0x393b3e],p(0,-y),p(0,y)))
        edge(&g,rim,Color.black.opacity(0.7),1.6)
        let rubber=rect(-x,-y,width,length,x*0.8)
        g.fill(rubber,with:gradient(chrome,p(-x,0),p(x,0)))
        g.clip(to:rubber)
        g.fill(rect(-x+3,-y,width-6,length,2),with:gradient([0x484c52,0xa6a9ab,0x969da4,0x4a4b4d],p(-x+3,0),p(x-3,0)))
        for i in stride(from:-y+1,to:y,by:3.3) {
            var ridge=Path()
            ridge.move(to:p(-x+2,i));ridge.addQuadCurve(to:p(x-2,i),control:p(0,i+i/8))
            edge(&g,ridge,.black.opacity(0.68),1.6)
            edge(&g,ridge.applying(CGAffineTransform(translationX:0,y:1.1)),.white.opacity(0.63),0.7)
        }
        let shade=Gradient(colors:[.black.opacity(0.73),.clear,.white.opacity(0.16),.clear,.black.opacity(0.8)])
        g.fill(rubber,with:.linearGradient(shade,startPoint:p(0,-y),endPoint:p(0,y)))
    }
    static func draw(_ c:inout GraphicsContext) {
        var shadow=c
        shadow.addFilter(.shadow(color:.black.opacity(0.33),radius:12,x:4,y:12))
        shadow.fill(shell,with:.color(.black))
        c.fill(shell,with:gradient(chrome,p(42,270),p(259,390)))
        edge(&c,shell,Color(0x171a20),1.2)
        var inner=c
        let inset=shell.applying(CGAffineTransform(a:0.978,b:0,c:0,d:0.979,tx:4,ty:3))
        inner.clip(to:inset)
        inner.fill(inset,with:gradient([0x6a6b6f,0x454749,0x222326,0x101215,0x303134],p(42,240),p(131,252)))
        for j in 0..<18 {
            let y=CGFloat(j*10+228)
            let groove=Path { a in a.move(to:p(39,y));a.addCurve(to:p(140,y+2),control1:p(71,y+30),control2:p(106,y-3)) }
            edge(&inner,groove,.black.opacity(0.45),3)
            edge(&inner,groove.applying(CGAffineTransform(translationX:0,y:1.3)),.white.opacity(0.18),1)
        }
        let thumb=Path { a in
            a.move(to:p(63,167));a.addQuadCurve(to:p(113,131),control:p(76,143))
            a.addLine(to:p(118,269));a.addLine(to:p(65,276));a.closeSubpath()
        }
        inner.fill(thumb,with:gradient([0x383b3d,0x1b1c20,0x141519],p(63,200),p(111,207)))
        edge(&inner,thumb,.black.opacity(0.65))
        c.fill(palm,with:gradient([0x414348,0x17191e,0x090b0e],p(111,128),p(274,327)))
        var g=c
        g.clip(to:palm)
        g.fill(palm,with:.radialGradient(Gradient(colors:[Color(0x5c5e62),Color(0x44464a),Color(0x303135),Color(0x191b1e),Color(0x0c0d11)]),center:p(161,208),startRadius:0,endRadius:181))
        g.fill(left,with:gradient([0x84878a,0x585a5e,0x4c4e52,0x434549,0x34363a],p(78,100),p(181,88)))
        g.fill(right,with:gradient([0x46484c,0x3c3e42,0x2f3035,0x1d1e22],p(178,96),p(274,91)))
        let shine=Gradient(colors:[.white.opacity(0.32),.white.opacity(0.04),.clear,.black.opacity(0.16)])
        g.fill(palm,with:.linearGradient(shine,startPoint:p(150,28),endPoint:p(158,194)))
        edge(&g,palm,.black.opacity(0.16),9)
        edge(&g,palm,.white.opacity(0.23),3)
        edge(&c,palm,Color(0x101115),1.1)
        let seam=Path{a in a.move(to:p(178,29));a.addLine(to:p(179,204))}
        for line in [seam,split] {
            edge(&c,line.applying(CGAffineTransform(translationX:1,y:1.6)),.white.opacity(0.2),1.6)
            edge(&c,line,.black.opacity(0.92),2.2)
        }
        roller(&c,center:p(179,106),width:23,length:64,angle:0)
        let dpi=rect(171,157,16,34,8)
        c.fill(dpi,with:gradient(chrome,p(171,161),p(188,166)))
        edge(&c,dpi,Color(0x121418),2)
        c.fill(rect(174,160,10,28,5),with:gradient([0xc3c5ca,0x65686c],p(174,160),p(184,188)))
        for i in 0..<3 {
            c.fill(Path(ellipseIn:CGRect(x:178,y:168+5*i,width:2,height:2)),with:.color(Color(0x3d4045)))
        }
        roller(&c,center:p(86,173),width:17,length:32,angle:0.22)
        for t in [MouseTrigger.back,.forward] {
            let a=side(t)
            c.fill(a,with:gradient([0x333438,0xb6b8bf,0x63666e,0x373a40,0x18191f],p(t.anchor.x-9,0),p(t.anchor.x+9,0)))
            edge(&c,a,.black.opacity(0.9),2.3)
            edge(&c,a,.white.opacity(0.23),0.8)
        }
        let brand=Text("KEYRON").font(.system(size:12,weight:.heavy,design:.rounded)).tracking(1).foregroundColor(Color(0x96989c).opacity(0.72))
        c.draw(brand,at:p(185,312))
    }
    static func highlight(_ c:inout GraphicsContext,target:MouseTrigger?,primary:Int?) {
        var areas=[Path]()
        if let primary {
            c.clip(to:palm)
            c.clip(to:rect(162,68,34,76,15),style:FillStyle(),options:.inverse)
            c.clip(to:rect(169,155,20,38,10),style:FillStyle(),options:.inverse)
            if primary != 1 {areas.append(left)}
            if primary != 2 {areas.append(right)}
        } else if let target {
            if target == .forward || target == .back {areas=[side(target)]}
            else if target == .middle {areas=[rect(165,71,28,70,13)]}
            else {areas=[rect(166,target == .wheelUp ? 72:118,26,22,9)]}
        }
        for area in areas {
            var glow=c
            glow.addFilter(.shadow(color:DeskAccent.current.solid,radius:7))
            glow.fill(area,with:.color(DeskAccent.current.solid.opacity(0.45)))
            edge(&glow,area,DeskAccent.current.highlight,2.3)
        }
    }
}

struct MouseMarker:View {
    let trigger:MouseTrigger
    let active:Bool
    var stage=false
    var body:some View {
        Text(String(trigger.number)).font(.system(size:stage ? 15:12,weight:.bold,design:.rounded))
            .foregroundStyle(active ? Color.white:Color.blueInk)
            .frame(width:stage ? 32:24,height:stage ? 32:24)
            .background(active ? DeskAccent.current.solid:stage ? Color.panel:Color.soft,in:Circle())
            .overlay(Circle().strokeBorder(active ? DeskAccent.current.highlight:Color.line,lineWidth:stage ? 1.4:0.6))
            .shadow(color:active ? DeskAccent.current.solid.opacity(0.28):.black.opacity(stage ? 0.1:0),radius:active ? 5:2,y:2)
    }
}

struct SaturnStage:View {
    let page:MousePage
    @Binding var primary:Int
    @Binding var selected:MouseTrigger
    @Binding var hover:MouseTrigger?
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    private var active:MouseTrigger? {page == .buttons ? (hover ?? selected):page == .scroll ? .middle:nil}
    private func marker(_ t:MouseTrigger)->some View {
        let a=t.anchor,b=t.callout
        let lit=t==active
        let color=lit ? DeskAccent.current.highlight:Color(0x98a5ba,0xb7c1d9)
        return ZStack {
            Canvas { c,_ in
                var line=Path()
                line.move(to:a)
                line.addLine(to:CGPoint(x:b.x<a.x ? 66:211,y:a.y))
                line.addLine(to:CGPoint(x:b.x<a.x ? 41:268,y:b.y))
                line.addLine(to:b)
                c.stroke(line,with:.color(.black.opacity(0.22)),lineWidth:3.5)
                c.stroke(line,with:.color(color),lineWidth:lit ? 2.4:1.35)
                c.fill(Path(ellipseIn:CGRect(x:a.x-4,y:a.y-4,width:8,height:8)),with:.color(lit ? .white:color))
            }.allowsHitTesting(false)
            Button {selected=t} label:{
                MouseMarker(trigger:t,active:lit,stage:true).frame(width:44,height:44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("На мыши · "+t.title)
                .accessibilityAddTraits(selected==t ? .isSelected:[]).help(t.title)
                .onHover{on in if on {hover=t} else if hover==t {hover=nil}}.position(b)
            Button{selected=t}label:{
                Color.clear.frame(width:39,height:t == .back || t == .forward ? 34:22).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHidden(true).help(t.title)
                .onHover{on in if on {hover=t} else if hover==t {hover=nil}}.position(a)
        }
    }
    private var model:some View {
        ZStack {
            Canvas { c,_ in SaturnBody.draw(&c) }.allowsHitTesting(false)
            Canvas { c,_ in
                SaturnBody.highlight(&c,target:active,primary:page == .pointer ? primary:nil)
            }.id("\(page.rawValue)\(primary)\(active?.id ?? "")").transition(.opacity).allowsHitTesting(false)
            if page == .buttons {
                ForEach(MouseTrigger.allCases){t in marker(t)}
            } else if page == .pointer {
                ForEach([2,1],id:\.self){value in
                    Button{primary=value}label:{
                        Color.clear.frame(width:62,height:130).contentShape(Rectangle())
                    }.buttonStyle(.plain).position(x:value==2 ? 132:227,y:115)
                        .accessibilityLabel(value==2 ? "Основная кнопка слева":"Основная кнопка справа")
                }
            }
        }.frame(width:320,height:410)
    }
    var body:some View {
        GeometryReader { geo in
            let factor=min(geo.size.width/320,geo.size.height/410)
            model.scaleEffect(factor).position(x:geo.size.width/2,y:geo.size.height/2)
        }
        .background(RadialGradient(colors:[DeskAccent.current.highlight.opacity(0.32),Color.panel.opacity(0.40)],center:.center,startRadius:20,endRadius:195),in:RoundedRectangle(cornerRadius:16))
        .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(Color.line,lineWidth:0.8))
        .animation(reduceMotion ? nil:.easeInOut(duration:0.16),value:active)
        .animation(reduceMotion ? nil:.easeInOut(duration:0.16),value:primary)
    }
}
