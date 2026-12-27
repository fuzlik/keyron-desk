import AppKit
import Combine
import SceneKit
import SwiftUI
import simd

final class ProductScene {
    let model:ProductMesh
    let world=SCNScene()
    let lens=SCNNode()
    let device:UnitKind
    var reduceMotion=false
    var highlight=NSColor(rgb:0x418cff)
    private var orientation=simd_quatf(angle:0,axis:[0,1,0])
    private var width=1.0,height=1.0
    private var scale=1.0
    private var wheelActive=Set<LocalControl>()
    private var wheelAngle=0.0
    init(_ device:UnitKind) {
        self.device=device
        model=ProductMesh(device)
        if device == .mouse {model.root.position.y=0.22}
        world.rootNode.addChildNode(model.root)
        let camera=SCNCamera()
        camera.usesOrthographicProjection=true
        camera.projectionDirection = .vertical
        camera.zNear=0.1;camera.zFar=120
        lens.camera=camera;lens.position=SCNVector3(0,0,45)
        world.rootNode.addChildNode(lens)
        func light(_ kind:SCNLight.LightType,_ power:CGFloat,_ color:Int,_ x:Double,_ y:Double,_ z:Double) {
            let node=SCNNode(),l=SCNLight()
            l.type=kind;l.color=NSColor(rgb:color);l.intensity=power
            node.light=l;node.position=SCNVector3(x,y,z)
            if kind != .ambient {node.look(at:SCNVector3Zero)}
            world.rootNode.addChildNode(node)
        }
        light(.ambient,360,0xe6ebff,0,0,0)
        light(.directional,930,0xfffcf6,-5,9,10)
        light(.directional,660,0xb1ccff,7,5,-4)
        light(.directional,210,0xdbe7ff,-4,-7,4)
        reset(animated:false)
    }
    func palette(_ accent:NSColor,_ glowing:NSColor) {
        model.paint(accent);highlight=glowing
    }
    private func transform(animated:Bool=false) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration=animated && !reduceMotion ? 0.32:0
        model.root.simdOrientation=orientation
        // The entire product stays in view, including when a long board turns upright.
        let half:SIMD3<Float>=device == .keyboard ? [8.27,2.77,0.65]:[2.26,3.21,1.36]
        let matrix=simd_float3x3(orientation)
        let ext=abs(matrix.columns.0)*half.x+abs(matrix.columns.1)*half.y+abs(matrix.columns.2)*half.z
        let ratio=width/height
        let visible=2*max(Double(ext.y),Double(ext.x)/ratio)
        let limit=device == .keyboard ? max(5.8,16.3/ratio):max(6.6,4.35/ratio)
        let fit=device == .keyboard ? 0.527:0.485
        lens.camera?.orthographicScale=max(limit,visible)*fit/scale
        SCNTransaction.commit()
    }
    func layout(_ size:CGSize) {
        guard size.width>0,size.height>0,width != size.width || height != size.height else{return}
        width=size.width;height=size.height;transform()
    }
    func reset(animated:Bool=true) {
        let board=device == .keyboard
        orientation = simd_quatf(angle:board ? -0.105:0.145,axis:[0,0,1])
            * simd_quatf(angle:board ? -0.49:-0.39,axis:[1,0,0])
            * simd_quatf(angle:board ? 0.08:0.51,axis:[0,1,0])
        scale=1;transform(animated:animated)
    }
    func turn(dx:CGFloat,dy:CGFloat) {
        let yaw=simd_quatf(angle:Float(dx)*0.012,axis:[0,1,0])
        let pitch=simd_quatf(angle:-Float(dy)*0.012,axis:[1,0,0])
        orientation=simd_normalize(yaw*pitch*orientation)
        transform()
    }
    func zoom(_ factor:Double) {scale=min(1.7,max(0.65,scale*factor));transform()}
    func respond(_ control:LocalControl,_ pressed:Bool,_ step:Int) {
        let c=control == .wheel ? LocalControl.button(2):control
        guard let nodes=model.targets[c],let base=model.bases[c] else{return}
        var down=pressed
        if c == .button(2) {
            if pressed {wheelActive.insert(control)} else {wheelActive.remove(control)}
            down = !wheelActive.isEmpty
        }
        SCNTransaction.begin()
        SCNTransaction.animationDuration=reduceMotion ? 0:pressed ? 0.045:0.15
        if control == .wheel && step != 0 && !reduceMotion {
            wheelAngle+=Double(step)*0.4
            model.roller?.eulerAngles.x=wheelAngle
        }
        for node in nodes {
            var pos=base
            if !reduceMotion && down {
                if c == .button(3) || c == .button(4) {pos.x+=0.07}
                else if c != .button(2) || wheelActive.contains(.button(2)) {pos.z-=device == .keyboard ? 0.125:0.026}
            }
            node.position=pos
            let glow=down ? highlight:NSColor.black
            if c == .button(2) {
                node.enumerateChildNodes {child,_ in child.geometry?.firstMaterial?.emission.contents=glow}
            } else {node.geometry?.firstMaterial?.emission.contents=glow}
        }
        SCNTransaction.commit()
    }
    func snapshot(_ size:CGSize)->NSImage {
        layout(size)
        let r=SCNRenderer(device:MTLCreateSystemDefaultDevice(),options:nil)
        r.scene=world;r.pointOfView=lens
        return r.snapshot(atTime:0,with:size,antialiasingMode:.multisampling4X)
    }
}

final class ProductView:SCNView {
    var product:ProductScene!
    var subscription:AnyCancellable?
    var previous=NSPoint.zero
    var resetNumber=0
    var lastAccent:DeskAccent?
    override var mouseDownCanMoveWindow:Bool {false}
    override func resetCursorRects() {addCursorRect(bounds,cursor:.openHand)}
    override func layout(){super.layout();product?.layout(bounds.size)}
    override func mouseDown(with event:NSEvent) {
        if event.clickCount==2 {product.reset()}
        previous=event.locationInWindow
        NSCursor.closedHand.set()
    }
    override func mouseDragged(with event:NSEvent){
        let now=event.locationInWindow
        product.turn(dx:now.x-previous.x,dy:now.y-previous.y);previous=now
        needsDisplay=true
    }
    override func mouseUp(with event:NSEvent){NSCursor.openHand.set()}
    override func magnify(with event:NSEvent){product.zoom(1+event.magnification);needsDisplay=true}
    override func scrollWheel(with event:NSEvent) {
        if event.modifierFlags.contains(.option) {
            product.zoom(1+max(-0.15,min(0.15,event.scrollingDeltaY*0.04)));needsDisplay=true
        } else {nextResponder?.scrollWheel(with:event)}
    }
}

#if !GEOMETRY_TEST
struct OrbitView:NSViewRepresentable {
    let device:UnitKind
    let tint:DeskAccent
    let live:LiveResponse
    let resetNumber:Int
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    func makeNSView(context:Context)->ProductView {
        let v=ProductView(frame:.zero,options:nil)
        v.product=ProductScene(device)
        v.scene=v.product.world;v.pointOfView=v.product.lens
        v.backgroundColor = .clear
        v.wantsLayer=true;v.layer?.isOpaque=false
        v.rendersContinuously=false;v.isPlaying=false
        v.preferredFramesPerSecond=60
        v.antialiasingMode = .multisampling4X
        v.autoenablesDefaultLighting=false
        v.allowsCameraControl=false
        v.subscription=live.events.sink{[weak v] action in
            guard let v else{return}
            v.product.respond(action.0,action.1,action.2)
            v.needsDisplay=true
        }
        return v
    }
    func updateNSView(_ v:ProductView,context:Context) {
        v.product.reduceMotion=reduceMotion
        if v.lastAccent != tint {
            v.product.palette(tint.capColor,tint.lightColor)
            v.lastAccent=tint
            v.needsDisplay=true
        }
        if v.resetNumber != resetNumber {
            v.product.reset();v.resetNumber=resetNumber;v.needsDisplay=true
        }
    }
    static func dismantleNSView(_ v:ProductView,coordinator:Void) {
        v.subscription=nil;v.scene=nil;v.pointOfView=nil
    }
}
#endif
