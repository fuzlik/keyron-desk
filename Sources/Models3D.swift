import AppKit
import SceneKit
import simd

private typealias V = SIMD3<Double>
private typealias Part = SCNNode
private func point(_ v:V)->SCNVector3 {SCNVector3(v.x,v.y,v.z)}
extension NSColor {
    convenience init(rgb:Int) {
        self.init(srgbRed:CGFloat((rgb>>16)&255)/255,green:CGFloat((rgb>>8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:1)
    }
}
private func surface(_ m:Int,_ n:Int,flip:Bool=false,_ sample:(Double,Double)->V)->SCNGeometry {
    var p=[V](),normals=[SCNVector3](),indices=[Int32]()
    let stride=m+1
    for j in 0...n {
        for i in 0...m {
            p.append(sample(Double(i)/Double(m),Double(j)/Double(n)))
            if i<m && j<n {
                let a=Int32(j*stride+i),b=a+1,c=a+Int32(stride),d=c+1
                indices += flip ? [a,c,b,b,c,d]:[a,b,c,b,d,c]
            }
        }
    }
    for j in 0...n {
        for i in 0...m {
            let dx=p[j*stride+min(m,i+1)]-p[j*stride+max(i-1,0)]
            let dy=p[min(n,j+1)*stride+i]-p[max(j-1,0)*stride+i]
            let normal=simd_cross(dx,dy)
            let unit=simd_length_squared(normal)>1e-16 ? simd_normalize(normal):V(0,0,1)
            normals.append(point(flip ? -unit:unit))
        }
    }
    return SCNGeometry(sources:[.init(vertices:p.map(point)),.init(normals:normals)],elements:[.init(indices:indices,primitiveType:.triangles)])
}
private func finish(_ rgb:Int,_ shine:CGFloat=0.11)->SCNMaterial {
    let a=SCNMaterial()
    a.lightingModel = .blinn
    a.diffuse.contents=NSColor(rgb:rgb)
    a.specular.contents=NSColor(white:shine,alpha:1)
    a.shininess=0.32
    a.isDoubleSided=true
    return a
}
private func block(_ w:Double,_ h:Double,_ d:Double,_ r:Double)->SCNGeometry {
    let b=SCNBox(width:w,height:h,length:d,chamferRadius:r)
    b.chamferSegmentCount=4
    return b
}
private func slab(_ w:Double,_ h:Double,_ d:Double,_ r:Double,_ bevel:Double=0.04)->SCNGeometry {
    let outline=NSBezierPath(roundedRect:NSRect(x:-w/2,y:-h/2,width:w,height:h),xRadius:r,yRadius:r)
    let shape=SCNShape(path:outline,extrusionDepth:d)
    shape.chamferRadius=bevel
    return shape
}
@discardableResult private func piece(_ parent:Part,_ geometry:SCNGeometry,_ finish:SCNMaterial,_ xyz:V = .zero)->Part {
    let obj=Part(geometry:geometry)
    geometry.materials=[finish]
    obj.position=point(xyz)
    parent.addChildNode(obj)
    return obj
}
private func lettering(_ parent:Part,_ size:CGSize,_ z:Double,_ render:(CGSize)->Void)->Part {
    let pixels=CGSize(width:round(size.width*110),height:round(size.height*110))
    let art=NSImage(size:pixels)
    art.lockFocus()
    render(pixels)
    art.unlockFocus()
    let ink=SCNMaterial()
    ink.lightingModel = .constant
    ink.diffuse.contents=art
    ink.diffuse.mipFilter = .linear
    ink.diffuse.maxAnisotropy=8
    ink.writesToDepthBuffer=false
    let decal=piece(parent,SCNPlane(width:size.width,height:size.height),ink,V(0,0,z))
    decal.renderingOrder=2
    return decal
}
private func stamp(_ s:String,_ x:Double,_ y:Double,_ size:Double,_ color:NSColor = .white,tracking:CGFloat=0) {
    let attr:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:size,weight:.semibold),.foregroundColor:color,.kern:tracking]
    let text=NSAttributedString(string:s,attributes:attr)
    let dim=text.size()
    text.draw(at:NSPoint(x:x-dim.width/2,y:y-dim.height/2))
}

final class ProductMesh {
    let root=SCNNode()
    private(set) var targets=[LocalControl:[SCNNode]]()
    private(set) var bases=[LocalControl:SCNVector3]()
    private(set) var roller:SCNNode?
    private var accentParts=[SCNMaterial]()
    var controlPositions:[LocalControl:SCNVector3] {
        targets.compactMapValues{$0.first?.position}
    }
    init(_ device:UnitKind) {
        if device == .keyboard {keyboard()} else {saturn()}
    }
    func paint(_ color:NSColor) {for part in accentParts {part.diffuse.contents=color}}
    private func register(_ target:LocalControl,_ node:SCNNode) {
        targets[target,default:[]].append(node)
        bases[target]=node.position
    }
    // Rounded keycap perimeter with a tapered skirt and a shallow upper lip.
    private func cap(_ w:Double)->SCNGeometry {
        let tiers:[(Double,Double)]=[(0,0),(0.035,-0.01),(0.25,0.038),(0.315,0.058),(0.347,0.079),(0.355,0.108)]
        return surface(32,tiers.count-1) {u,v in
            let i=Int((u*32).rounded())%32,k=i/8
            let (z,inset)=tiers[Int((v*Double(tiers.count-1)).rounded())]
            let angle=(Double(k)+Double(i%8)/7)*Double.pi/2
            let r=0.126-inset*0.25
            let dx=w/2-r-inset,dy=0.455-r-inset
            return V((k==0 || k==3 ? dx:-dx)+r*cos(angle),(k<=1 ? dy:-dy)+r*sin(angle),z)
        }
    }
    private func keyboard() {
        let casing=finish(0x606673,0.21),rim=finish(0xa6aebb,0.4)
        let black=finish(0x171b23,0.06),rubber=finish(0x272b34)
        piece(root,slab(16.33,5.35,0.54,0.32,0.075),casing,V(0,0,-0.23))
        piece(root,slab(16.31,5.33,0.075,0.31,0.02),rim,V(0,0,0.035))
        piece(root,slab(16.19,5.21,0.1,0.26,0.035),black,V(0,0,0.103))
        for x in [-7.3,7.3] {
            for y in [-2.04,2.04] {
                piece(root,block(1,0.42,0.13,0.06),rubber,V(x,y,-0.54))
            }
        }
        let socket=piece(root,block(0.65,0.13,0.235,0.06),black,V(-6.48,2.648,-0.2))
        piece(socket,block(0.45,0.04,0.06,0.015),rim,V(0,0.067,0))
        for i in 0..<3 {
            let led=SCNSphere(radius:0.034)
            piece(root,led,finish(i==0 ? 0x4eedbe:0x303640),V(6.7+Double(i)*0.18,-2.683,-0.145))
        }
        let underside=lettering(root,CGSize(width:4,height:1),-0.516) {s in
            stamp("KEYRON",s.width/2,s.height/2,36,NSColor(rgb:0xc2c5cf),tracking:5)
        }
        underside.eulerAngles.y = .pi
        for (row,keys) in ScoutKey.rows.enumerated() {
            var cursor = -8.0
            for key in keys {
                let w=key.width-0.084
                let pos=V(cursor+key.width/2,2-Double(row),0.17)
                cursor+=key.width
                let plastic=finish(key.isBlue ? 0x4266ed:key.light ? 0x949ba8:0x515661,0.13)
                if key.isBlue {accentParts.append(plastic)}
                let obj=piece(root,cap(w),plastic,pos)
                piece(obj,slab(w-0.195,0.715,0.033,0.095,0.012),plastic,V(0,0,0.339))
                obj.name="scout-\(key.id)"
                register(.key(key.id),obj)
                let label=lettering(obj,CGSize(width:w-0.18,height:0.74),0.359){s in
                    let x=s.width/2,y=s.height/2
                    if key.id==44 {
                        NSColor.white.withAlphaComponent(0.55).setFill()
                        NSBezierPath(roundedRect:NSRect(x:x-68,y:y-2,width:136,height:4),xRadius:2,yRadius:2).fill()
                    } else if key.ru.isEmpty {
                        let size=key.label.count>2 ? min(32.0,s.width*1.54/Double(key.label.count)):38
                        stamp(key.label,x,y,size)
                    } else {
                        stamp(key.label,x-13,y+11,34)
                        stamp(key.ru,x+15,y-14,26,NSColor(rgb:0xe1e7f2))
                    }
                }
                label.name=obj.name
                if key.id==9 || key.id==13 {
                    piece(obj,block(0.17,0.028,0.028,0.012),plastic,V(-0.02,-0.29,0.363))
                }
            }
        }
    }
    // Cross-sections from palm to fingertips. Heights and widths vary along Y.
    private struct Shape {
        let center:Double,half:Double,high:Double
        init(_ y:Double) {
            let t=min(1,max(-1,y/3.15))
            let section=sqrt(max(0.00001,1-pow(t,t>0 ? 8:6.0)))
            let back=sqrt(max(0.00001,1-pow(max(0,-t),2.7)))
            center=0.15+0.12*t
            half=(1.74-0.12*t-0.18*t*t)*section*pow(back,0.38)
            high=(2.18-0.88*t-0.42*t*t)*back*pow(section,0.48)
        }
        func point(_ y:Double,_ u:Double,_ scale:Double=1)->V {
            let x=(u-0.5)*Double.pi
            let f=pow(max(0,cos(x)),0.69)
            return V(center+half*sin(x)*scale,y,-0.86+high*f*scale+0.03*scale)
        }
    }
    private func saturn() {
        let under=finish(0x16181d,0.08),metal=finish(0x9ca4ae,0.53)
        let shell=finish(0x393e47,0.28),rubber=finish(0x292c33,0.07)
        let edge=finish(0x545962,0.31)
        let matte=finish(0x40434b,0.16)
        func top(_ y:Double,_ u:Double,_ scale:Double=1.0)->V {Shape(y).point(y,u,scale)}
        func spline(_ u:Double)->Double {-0.42+0.68*u + 0.17*cos(u*Double.pi*2)}
        // A thin dark inner shell remains visible along the independent button seams.
        piece(root,surface(80,144){u,v in
            var q=top(6.298*v-3.149,u,0.977)
            // Clearance for the two moving shells at the thin leading edge.
            q.z-=0.075
            return q
        },under)
        piece(root,surface(80,48){u,v in top(-3.149+(3.149+spline(u)-0.02)*v,u)},shell)
        for side in 0..<2 {
            let button=surface(50,56) {a,b in
                let u=side==0 ? 0.045+a*0.451:0.504+a*0.484
                let y=spline(u)+0.022+(3.144-spline(u)-0.022)*b
                return top(y,u)
            }
            let obj=piece(root,button,finish(0x484c55,0.25))
            register(.button(side),obj)
        }
        // Thumb shelf, perimeter trim, skid pads and bottom.
        func footprint(_ u:Double,_ y:Double,_ z:Double)->V {
            let section=Shape(y)
            let flare=0.92*exp(-pow((y+1.05)/1.44,2))*min(1,section.half)
            return V(section.center-section.half-flare+(2*section.half+flare)*u,y,z)
        }
        piece(root,surface(12,86,flip:true){u,v in footprint(u,v*6.298-3.149,-1.03)},under)
        for side in [0.0,1.0] {
            piece(root,surface(5,86,flip:side==1){a,b in
                let y=b*6.298-3.149
                var q=footprint(side,y,-1.03+a*0.14)
                q.x+=(side-0.5)*0.048*sin(a*Double.pi)
                return q
            },metal)
            piece(root,surface(18,76,flip:side==1){a,b in
                let y=b*6.298-3.149
                let outer=footprint(side,y,-0.89)
                let inner=top(y,side==0 ? 0.12:0.987)
                var q=outer+(inner-outer)*a
                q.z+=0.08*sin(a*Double.pi)
                return q
            },rubber)
        }
        for y in [2.28,-2.34] {
            piece(root,slab(1.81,0.41,0.06,0.17,0.012),matte,V(0.15,y,-1.045))
        }
        piece(root,block(0.48,0.56,0.10,0.05),edge,V(0,0,-1.047))
        piece(root,block(0.28,0.38,0.05,0.025),under,V(0,0,-1.11))
        for j in 0..<11 {
            let y0 = -2.13+Double(j)*0.138
            piece(root,surface(4,18){a,b in
                let y=y0+0.32*b+0.048*a,t=0.11+0.54*b
                let outer=footprint(0,y,-0.89)
                var q=outer+(top(y,0.12)-outer)*t
                q.z+=0.08*sin(t*Double.pi)+0.016*sin(a*Double.pi)+0.009
                return q
            },edge)
        }
        // Lift the side keys out of a recessed belt on the left shoulder.
        let belt=piece(root,block(0.38,1.65,0.48,0.18),under,V(-1.43,0.02,0.09))
        belt.eulerAngles.x = -0.21
        for i in 0...1 {
            let obj=piece(root,block(0.28,0.69,0.29,0.12),finish(0x767e8a,0.44),V(-1.58,i==0 ? -0.36:0.39,i==0 ? 0.22:0.07))
            obj.eulerAngles.x = -0.19
            obj.eulerAngles.y = -0.32
            register(.button(i+3),obj)
        }
        // The metal scroll wheels have separate knurled edges and a rubber tread.
        func wheel(_ radius:Double,_ width:Double,_ pos:V,_ side:Bool)->Part {
            let base=Part();base.position=point(pos);root.addChildNode(base)
            base.eulerAngles.z=side ? 0.1:0
            let tire=SCNCylinder(radius:radius,height:width)
            tire.radialSegmentCount=64
            let axle=piece(base,tire,finish(0x383b42,0.39))
            axle.eulerAngles.z = .pi/2
            for s in [-1.0,1] {
                let ring=SCNCylinder(radius:radius+0.005,height:width*0.115)
                ring.radialSegmentCount=64
                piece(axle,ring,metal,V(0,s*width*0.45,0))
                let inset=SCNCylinder(radius:radius*0.92,height:0.018)
                inset.radialSegmentCount=48
                piece(axle,inset,rubber,V(0,s*width*0.515,0))
                piece(axle,SCNCylinder(radius:radius*0.54,height:0.025),edge,V(0,s*width*0.532,0))
            }
            let tread=surface(48*4,2) {a,b in
                let angle=a*2*Double.pi
                let r=radius+0.009+0.009*cos(angle*48)
                return V(sin(angle)*r,(b-0.5)*width*0.76,cos(angle)*r)
            }
            piece(axle,tread,finish(0x6a6e76,0.58))
            return base
        }
        let socket=piece(root,block(0.59,1.48,0.33,0.16),under,V(0.222,1.78,0.637))
        socket.eulerAngles.x = -0.405
        let roller=wheel(0.57,0.393,V(0.222,1.8,0.604),false)
        self.roller=roller
        register(.button(2),roller)
        let slot=piece(root,block(0.36,0.705,0.18,0.086),under,V(0.182,0.553,1.136))
        slot.eulerAngles.x = -0.30
        piece(slot,block(0.238,0.55,0.2,0.096),metal,V(0,0,0.08))
        _=wheel(0.33,0.245,V(-1.368,1.194,0.024),true)
        let logo=lettering(root,CGSize(width:1.55,height:0.34),1.500){s in
            stamp("KEYRON",s.width/2,s.height/2,23,NSColor(rgb:0xb8bdc6),tracking:2)
        }
        logo.position.y = -1.61
        logo.position.x=0.08
        logo.eulerAngles.x=0.235
    }
}
