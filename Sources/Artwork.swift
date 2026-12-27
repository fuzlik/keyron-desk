import SwiftUI
import AppKit

extension DeskAccent {
    // Primary, light ink, dark ink, highlight and reflection.
    private var colors:(Int,Int,Int,Int,Int) {
        switch self {
        case .ocean:return (0x3559ef,0x2545ce,0xbdceff,0x85adff,0x60dcff)
        case .iris:return (0x7645d9,0x6530c0,0xdec3ff,0xb393ff,0xff85ea)
        case .rose:return (0xc92d69,0xb31c57,0xffbcd3,0xff82b6,0xff9b77)
        case .amber:return (0xb2530b,0x91430a,0xffcf9a,0xffac54,0xff7777)
        case .mint:return (0x007b69,0x006e5b,0x7af2d1,0x46d5b2,0x41c3ed)
        }
    }
    var solid:Color {Color(colors.0)}
    var ink:Color {Color(colors.1,colors.2)}
    var highlight:Color {Color(colors.3)}
    var reflection:Color {Color(colors.4)}
    var tint:Color {Color(colors.0,colors.3)}
    var capColor:NSColor {NSColor(rgb:colors.0)}
    var lightColor:NSColor {NSColor(rgb:colors.3)}
}
extension Color {
    init(_ light: Int,_ dark: Int?=nil) {
        self.init(nsColor:NSColor(name:nil) { app in
            let x=(app.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua) ? (dark ?? light) : light
            return NSColor(rgb:x)
        })
    }
    static let ink=Color(0x151b2d,0xf5f7ff), muted=Color(0x536178,0xb6bed3)
    static var accent:Color {DeskAccent.current.tint}
    static var blueInk:Color {DeskAccent.current.ink}
    static var soft:Color {DeskAccent.current.tint.opacity(0.16)}
    static let line=Color(0xd0d8e6,0x434957),panel=Color(0xffffff,0x252933)
    static let paper=Color(0xf8f9fb,0x191c23), rail=Color(0xebf0f8,0x202633)
    static let good=Color(0x008763,0x55e6b2)
}
struct Brand: View {
    var body: some View {
        let color=DeskAccent.current
        ZStack {
            RoundedRectangle(cornerRadius:11,style:.continuous).fill(LinearGradient(colors:[color.highlight,color.solid],startPoint:.topLeading,endPoint:.bottomTrailing))
            Image(systemName:"cursorarrow.rays").resizable().scaledToFit().foregroundStyle(.white).padding(6).fontWeight(.semibold)
        }.frame(width:33,height:33).shadow(color:color.solid.opacity(0.22),radius:5,y:2)
    }
}
