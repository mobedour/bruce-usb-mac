import SwiftUI

final class TFT {
    var buffer = [UInt8]()
    var context: CGContext!
    var changed = false
    var hasMenu = false
    init() { resize(240,135) }
    func resize(_ w:Int,_ h:Int) {
        guard (1...800).contains(w), (1...800).contains(h) else { return }
        context = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)
        context.translateBy(x:0,y:CGFloat(h))
        context.scaleBy(x:1,y:-1)
        context.setShouldAntialias(false)
        context.setLineCap(.round)
        context.setFillColor(gray:0,alpha:1)
        context.fill(CGRect(x:0,y:0,width:w,height:h))
        hasMenu = false
    }
    func decode(_ bytes: ArraySlice<UInt8>) -> Data {
        buffer += bytes
        var text = Data()
        var i = 0
        changed = false
        while i < buffer.count {
            if buffer[i] != 170 { text.append(buffer[i]); i += 1; continue }
            guard i+2 < buffer.count else { break }
            let n = Int(buffer[i+1]), op = Int(buffer[i+2])
            guard n >= 5, op <= 21 || op == 99 else { i += 1; continue }
            guard i+n <= buffer.count else { break }
            draw(op,Array(buffer[(i+3)..<(i+n)]))
            i += n
        }
        buffer.removeFirst(i)
        return text
    }
    func draw(_ op:Int,_ bytes:[UInt8]) {
        func u(_ k:Int) -> Int { Int(bytes[k*2]) * 256 + Int(bytes[k*2+1]) }
        if op == 99 {
            if bytes.count >= 4 && (context.width != u(0) || context.height != u(1)) { resize(u(0),u(1)) }
            return
        }
        let colors = [0,4,4,5,5,3,3,6,6,4,4,4,6,5,3,3,3,3,0,2,3,3]
        let ci = colors[op]
        guard op != 18, bytes.count >= 2*(ci+1) else { return }
        func v(_ k:Int) -> CGFloat { CGFloat(Int16(truncatingIfNeeded:u(k))) }
        func color(_ k:Int) -> CGColor {
            let t = u(k)
            return CGColor(red:CGFloat(t>>11)/31,green:CGFloat(t>>5&63)/63,blue:CGFloat(t&31)/31,alpha:1)
        }
        let c = context!, fg = color(ci)
        c.setFillColor(fg); c.setStrokeColor(fg); c.setLineWidth(1)
        changed = true
        if op == 0 { c.fill(CGRect(x:0,y:0,width:c.width,height:c.height)); hasMenu = false; return }
        let x = v(0), y = v(1)
        if y > 25 { hasMenu = true }
        let fill = op % 2 == 0
        let d:CGFloat = fill ? 0 : 0.5
        switch op {
        case 1...4:
            let rect = CGRect(x:x+d,y:y+d,width:v(2)-2*d,height:v(3)-2*d)
            guard rect.width > 0, rect.height > 0 else { return }
            let r = op > 2 ? max(0,min(v(4),min(rect.width,rect.height)/2)) : 0
            c.addPath(CGPath(roundedRect:rect,cornerWidth:r,cornerHeight:r,transform:nil))
        case 5,6,9,10:
            let a = v(2), b = op < 9 ? a : v(3)
            c.addEllipse(in:CGRect(x:x-a,y:y-b,width:2*a+1,height:2*b+1))
        case 7,8,11,13:
            if op == 13 { c.setLineWidth(max(1,v(4))) }
            c.move(to:CGPoint(x:x+0.5,y:y+0.5))
            c.addLine(to:CGPoint(x:v(2)+0.5,y:v(3)+0.5))
            if op < 9 { c.addLine(to:CGPoint(x:v(4),y:v(5))); c.closePath() }
        case 12:
            c.setLineCap(.butt)
            c.setLineWidth(max(1,v(2)-v(3)))
            c.addArc(center:CGPoint(x:x,y:y),radius:max(0,(v(2)+v(3))/2),startAngle:(v(4)+90)*CGFloat.pi/180,endAngle:(v(5)+90)*CGFloat.pi/180,clockwise:false)
            c.strokePath(); c.setLineCap(.round); return
        case 14...17:
            guard bytes.count >= 10 else { return }
            let s = min(12,max(1,v(2)))
            let chars = bytes.dropFirst(10).filter { $0 >= 32 }
            let width = CGFloat(chars.count)*6*s
            let start = x - (op == 14 ? floor(width/2) : op == 15 ? width : 0)
            if u(3) != u(4) {
                c.setFillColor(color(4)); c.fill(CGRect(x:start,y:y,width:width,height:s*8)); c.setFillColor(fg)
            }
            for (i,ch) in chars.enumerated() {
                for col in 0..<5 {
                    let j = Int(ch)*5+col
                    guard j < glyphs.count else { continue }
                    for row in 0..<8 where glyphs[j] & (1<<row) != 0 {
                        c.fill(CGRect(x:start+CGFloat(i*6+col)*s,y:y+CGFloat(row)*s,width:s,height:s))
                    }
                }
            }
            return
        case 19...21:
            c.fill(CGRect(x:x,y:y,width:op == 21 ? v(2) : 1,height:op == 20 ? v(2) : 1)); return
        default: return
        }
        c.drawPath(using: fill ? .fill : .stroke)
    }
}

struct Remote: View {
    @ObservedObject var link: LinkState
    func key(_ label:String,_ cmd:String,_ shortcut:KeyEquivalent) -> some View {
        Button { link.send("nav " + cmd) } label: {
            Text(label).frame(minWidth:36,minHeight:24)
        }.keyboardShortcut(shortcut,modifiers:[]).help(cmd.capitalized)
    }
    @Binding var theater: Bool
    @State private var visible = true
    @State private var hovering = false
    @State private var activity = 0
    var controls: some View {
        HStack(spacing:8) {
            key("Esc","esc",.escape)
            Spacer()
            key("←","prev",.leftArrow)
            VStack { key("↑","up",.upArrow); key("↓","down",.downArrow) }
            key("→","next",.rightArrow)
            Spacer()
            key("Select ↵","select",.return).buttonStyle(.borderedProminent).tint(.pink)
        }.disabled(!link.connected)
    }
    var tools: some View {
        HStack(spacing:14) {
            Button {
                theater.toggle()
                reveal()
            } label: {
                Label(theater ? "Exit Theater" : "Theater",systemImage:theater ? "sidebar.left" : "rectangle.inset.filled")
            }.keyboardShortcut("t",modifiers:.command).help("Toggle theater mode (⌘T)")
            Button { NSApp.keyWindow?.toggleFullScreen(nil) } label: {
                Image(systemName:"arrow.up.left.and.arrow.down.right")
            }.help("Toggle full screen (⌃⌘F)")
        }.buttonStyle(.plain)
    }
    func reveal() { visible = true; activity &+= 1 }
    var display: some View {
        ZStack {
            Color.black
            if let frame = link.frame {
                Image(decorative:frame,scale:1).resizable().interpolation(.none).scaledToFit()
            } else {
                VStack(spacing:12) {
                    Image(systemName:"display").font(.largeTitle).foregroundStyle(.pink)
                    Text(link.connected ? "Press ← or → to draw the menu" : "Connect your Cardputer")
                    if !link.connected {
                        if link.ports.isEmpty { Text("Plug in a USB data cable.").foregroundStyle(.secondary) }
                        else {
                            Button("Connect · " + link.port) { link.connect() }.buttonStyle(.borderedProminent).tint(.pink)
                        }
                        Text(link.error).foregroundStyle(.red)
                    }
                }
            }
        }.contentShape(Rectangle()).onTapGesture(count:2) { theater.toggle(); reveal() }
    }
    var body: some View {
        if theater {
            display
                .onContinuousHover { phase in if case .active = phase { reveal() } }
                .overlay(alignment:.bottom) {
                    VStack(spacing:14) {
                        HStack {
                            Circle().fill(link.connected ? Color.mint : Color.gray).frame(width:7,height:7)
                            Text("Bruce USB").font(.headline)
                            Spacer()
                            tools
                        }
                        controls
                    }.padding(18).frame(width:460)
                     .background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:22))
                     .overlay(RoundedRectangle(cornerRadius:22).stroke(.white.opacity(0.15)))
                     .onHover { hovering = $0; reveal() }
                     .opacity(visible ? 1 : 0.001).allowsHitTesting(visible)
                     .padding(.bottom,24)
                }
                .task(id:activity) {
                    do { try await Task.sleep(for:.seconds(2)) } catch { return }
                    if !hovering { withAnimation(.easeOut(duration:0.25)) { visible = false } }
                }
                .onAppear { hovering = false; reveal() }
        } else {
            VStack(spacing:20) {
                HStack {
                    Text("Cardputer").font(.headline)
                    Spacer()
                    tools
                }
                display.aspectRatio(240.0/135,contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:6))
                    .padding(10).background(.black,in:RoundedRectangle(cornerRadius:14))
                    .overlay(RoundedRectangle(cornerRadius:14).stroke(.white.opacity(0.14)))
                controls
                Text("Double-click the display for theater mode.").font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}
