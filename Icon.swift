import AppKit
let folder=URL(fileURLWithPath:"build/Desk.iconset")
try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let w=size*scale
        let image=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:w,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:image)
        let cg=NSGraphicsContext.current!.cgContext
        cg.scaleBy(x:CGFloat(w)/1024,y:CGFloat(w)/1024)
        let plate=NSBezierPath(roundedRect:NSRect(x:100,y:100,width:824,height:824),xRadius:192,yRadius:192)
        cg.saveGState()
        cg.setShadow(offset:CGSize(width:0,height:-19),blur:32,color:NSColor.black.withAlphaComponent(0.25).cgColor)
        NSColor.systemBlue.setFill(); plate.fill();cg.restoreGState()
        NSGradient(colors:[NSColor(srgbRed:0.19,green:0.26,blue:0.94,alpha:1),NSColor(srgbRed:0.22,green:0.39,blue:0.99,alpha:1),NSColor(srgbRed:0.47,green:0.65,blue:1,alpha:1)])!.draw(in:plate,angle:72)
        NSColor.white.withAlphaComponent(0.35).setStroke();plate.lineWidth=7;plate.stroke()
        let symbol=NSImage(systemSymbolName:"cursorarrow.rays",accessibilityDescription:nil)!.withSymbolConfiguration(.init(pointSize:420,weight:.semibold))!
        let stamp=NSImage(size:symbol.size,flipped:false){ r in
            symbol.draw(in:r)
            NSColor.white.setFill();r.fill(using:.sourceAtop);return true
        }
        let h:CGFloat=554
        let sw=h*stamp.size.width/stamp.size.height
        cg.setShadow(offset:CGSize(width:0,height:-13),blur:22,color:NSColor.black.withAlphaComponent(0.2).cgColor)
        stamp.draw(in:NSRect(x:(1024-sw)/2,y:244,width:sw,height:h))
        NSGraphicsContext.restoreGraphicsState()
        let name="icon_\(size)x\(size)"+(scale==1 ? "":"@2x")+".png"
        try image.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
    }
}
