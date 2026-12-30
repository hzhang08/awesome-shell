import AppKit

// Draw at each target resolution. Coordinates use a 1024-unit, bottom-left origin.
func draw(_ size: Int, _ file: String) throws {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:size, pixelsHigh:size,
        bitsPerSample:8, samplesPerPixel:4, hasAlpha:true, isPlanar:false,
        colorSpaceName:.deviceRGB, bytesPerRow:0, bitsPerPixel:0)!
    let ctx = NSGraphicsContext(bitmapImageRep:bitmap)!
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x:CGFloat(size)/1024, y:CGFloat(size)/1024)
    func color(_ rgb:Int) -> NSColor {
        NSColor(srgbRed:CGFloat(rgb>>16)/255,green:CGFloat(rgb>>8&255)/255,
                blue:CGFloat(rgb&255)/255,alpha:1)
    }
    func gradient(_ path:NSBezierPath,_ a:Int,_ b:Int,_ angle:CGFloat) {
        NSGradient(starting:color(a),ending:color(b))!.draw(in:path,angle:angle)
    }
    let small = size <= 32
    let plate = NSBezierPath(roundedRect:NSRect(x:100,y:100,width:824,height:824),xRadius:188,yRadius:188)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width:0,height:-14)
    shadow.shadowBlurRadius = 22
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.32)
    shadow.set()
    color(0x101529).setFill()
    plate.fill()
    NSGraphicsContext.restoreGraphicsState()
    gradient(plate,0x314967,0x091026,-65)
    plate.lineWidth = 6
    NSColor.white.withAlphaComponent(0.18).setStroke()
    plate.stroke()
    func band(_ points:[(CGFloat,CGFloat)]) -> NSBezierPath {
        let path=NSBezierPath()
        for (i,p) in points.enumerated() {
            let pt=NSPoint(x:p.0,y:p.1)
            if i == 0 {path.move(to:pt)} else {path.line(to:pt)}
        }
        path.close()
        return path
    }
    let d:CGFloat = small ? 18 : 0
    let lower=band([(241-d,365),(407-d,512),(314,612),(612+d,512),(347,266-d)])
    gradient(lower,0x20eacd,0x0270c8,45)
    let upper=band([(241-d,659),(347,758+d),(612+d,512),(505,413-d),(407-d,512)])
    gradient(upper,0xb4ffcc,0x26f8d4,-42)
    let cursor=NSBezierPath(roundedRect:NSRect(x:531,y:277-d,width:261+d,height:108+d),
                            xRadius:32,yRadius:32)
    gradient(cursor,0xffad37,0xffed82,70)
    NSGraphicsContext.current=nil
    try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:file))
}
let dir=CommandLine.arguments[1]
for n in [16,32,128,256,512] {
    let base="\(dir)/icon_\(n)x\(n)"
    try draw(n,base+".png")
    try draw(n*2,base+"@2x.png")
}
