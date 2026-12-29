import AppKit
let target=URL(fileURLWithPath:CommandLine.arguments[1])
for size in [16,32,128,256,512] {
 for ratio in [1,2] {
    let n=size*ratio
    let img=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:img)
    let scale=CGFloat(n)/1024
    NSGraphicsContext.current!.cgContext.scaleBy(x:scale,y:scale)
    let bg=NSBezierPath(roundedRect:NSRect(x:65,y:65,width:894,height:894),xRadius:214,yRadius:214)
    NSGradient(colors:[NSColor(srgbRed:0.01,green:0.20,blue:0.62,alpha:1),NSColor(srgbRed:0.025,green:0.48,blue:0.91,alpha:1),NSColor(srgbRed:0.2,green:0.89,blue:0.82,alpha:1)])!.draw(in:bg,angle:62)
    func shape(_ points:[(Int,Int)],_ color:NSColor){
        let p=NSBezierPath()
        for (i,v) in points.enumerated(){let pt=NSPoint(x:v.0,y:v.1);if i==0{p.move(to:pt)}else{p.line(to:pt)}}
        p.close();color.setFill();p.fill()
    }
    shape([(170,538),(835,808),(420,444)],.white)
    shape([(420,444),(835,808),(471,217)],NSColor(srgbRed:0.21,green:0.78,blue:0.96,alpha:1))
    shape([(471,217),(835,808),(564,326)],NSColor(srgbRed:0,green:0.24,blue:0.64,alpha:1))
    shape([(501,407),(835,808),(697,230)],.white)
    NSGraphicsContext.restoreGraphicsState()
    let file="icon_\(size)x\(size)"+(ratio==2 ? "@2x":"")+".png"
    try img.representation(using:.png,properties:[:])!.write(to:target.appendingPathComponent(file))
 }
}
