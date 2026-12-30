import SwiftUI
import Darwin

final class LinkState: ObservableObject {
    @Published var ports = [String]()
    @Published var port = ""
    @Published var connected = false
    @Published var log = ""
    @Published var error = ""
    var tft = TFT()
    @Published var frame: CGImage?
    @Published var mirror = true
    var streaming = false
    func stream(_ on:Bool) {
        guard connected, streaming != on else { return }
        streaming = on
        frame = nil
        tft = TFT()
        send(on ? "display start" : "display stop")
    }
    private var fd: Int32 = -1
    private var pending = Data()
    private var partial = Data()
    private var old = termios()
    deinit { if fd >= 0 { close(fd) } }

    func scan() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/dev")) ?? []
        let found = names.filter { name in
            ["cu.usb","cu.wch","cu.SLAB","cu.CH34"].contains { name.hasPrefix($0) }
        }.sorted().map { "/dev/" + $0 }
        if connected && !found.contains(port) { disconnect(); error = "USB device removed." }
        if found != ports { ports = found }
        if !found.contains(port), port != (found.first ?? "") { port = found.first ?? "" }
    }
    func connect() {
        guard !connected, !port.isEmpty else { return }
        error = ""
        fd = open(port, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard fd >= 0 else { error = String(cString: strerror(errno)); return }
        guard tcgetattr(fd, &old) == 0 else { fail(); return }
        var config = old
        cfmakeraw(&config)
        config.c_cflag = tcflag_t(CS8 | CLOCAL | CREAD)
        guard cfsetspeed(&config, 115200) == 0, tcsetattr(fd, TCSANOW, &config) == 0 else { fail(); return }
        connected = true
        stream(mirror)
        append("Connected to " + port + " • 115200 baud\n")
    }
    func fail() {
        error = String(cString: strerror(errno))
        disconnect()
    }
    func disconnect() {
        if fd >= 0 {
            if connected && streaming { _ = Darwin.write(fd,"display stop\n",13) }
            if connected { tcsetattr(fd, TCSANOW, &old) }
            close(fd)
        }
        if connected { append("\nDisconnected\n") }
        fd = -1
        streaming = false
        frame = nil
        connected = false
        pending.removeAll()
        partial.removeAll()
    }
    func append(_ s: String) {
        log += s
        if log.utf8.count > 64000 { log = String(log.suffix(32000)) }
    }
    func send(_ s: String) {
        guard connected, !s.isEmpty else { return }
        guard s.utf8.count < 1024, !s.contains(where: {$0.isNewline}), pending.count < 4096 else {
            error = "Send one short command at a time."; return
        }
        error = ""
        append("\n› " + s + "\n")
        pending.append(contentsOf: (s + "\n").utf8)
        poll()
    }
    func poll() {
        guard connected else { return }
        if !pending.isEmpty {
            let n = pending.withUnsafeBytes { Darwin.write(fd, $0.baseAddress!, $0.count) }
            if n > 0 { pending.removeFirst(n) }
            else if n < 0 && errno != EAGAIN && errno != EINTR { fail(); return }
        }
        var buf = [UInt8](repeating: 0, count: 8192)
        let n = Darwin.read(fd, &buf, buf.count)
        if n < 0 && errno != EAGAIN && errno != EINTR { fail(); return }
        guard n > 0 else { return }
        partial.append(tft.decode(buf.prefix(n)))
        if streaming && tft.changed && tft.hasMenu { frame = tft.context.makeImage() }
        guard !partial.isEmpty else { return }
        var end = partial.endIndex
        if let i = partial.lastIndex(where: { $0 & 0xc0 != 0x80 }) {
            let b = partial[i]
            let size = b >= 240 ? 4 : b >= 224 ? 3 : b >= 192 ? 2 : 1
            if end-i < size { end = i }
        }
        let s = String(decoding: partial[..<end], as: UTF8.self)
        partial.removeFirst(end-partial.startIndex)
        append(s.replacingOccurrences(of: "\r", with: ""))
    }
}
struct Dashboard: View {
    @StateObject var link = LinkState()
    @State var theater = false
    @State var command = ""
    let actions = [("Device info","cpu","info"),("Uptime","timer","uptime"),("Free memory","memorychip","free"),("Date & time","clock","date"),("List files","folder","storage list /")]
    var body: some View {
        HStack(spacing: 0) {
            if !theater {
            VStack(alignment: .leading, spacing: 17) {
                Label("Bruce USB", systemImage: "cable.connector").font(.title.bold()).foregroundStyle(.pink)
                Label(link.connected ? "Connected" : "Disconnected", systemImage:"circle.fill")
                    .foregroundStyle(link.connected ? Color.mint : Color.secondary)
                Picker("USB port", selection: $link.port) {
                    if link.ports.isEmpty { Text("No USB port").tag("") }
                    ForEach(link.ports,id: \.self) { Text($0.replacingOccurrences(of:"/dev/cu.",with:"")).tag($0) }
                }.labelsHidden().disabled(link.connected)
                Button { link.connected ? link.disconnect() : link.connect() } label: {
                    Text(link.connected ? "Disconnect" : "Connect").frame(maxWidth:.infinity)
                }.buttonStyle(.borderedProminent).tint(.pink).disabled(link.port.isEmpty)
                if !link.error.isEmpty { Text(link.error).foregroundStyle(.red).fixedSize(horizontal:false,vertical:true) }
                Picker("View",selection:$link.mirror) {
                    Text("Display").tag(true)
                    Text("Console").tag(false)
                }.pickerStyle(.segmented).labelsHidden()
                .onChange(of:link.mirror) { _,on in link.stream(on) }
                Divider()
                Text("QUICK COMMANDS").font(.caption.bold()).foregroundStyle(.secondary)
                ForEach(actions,id: \.2) { a in
                    Button { link.mirror = false; link.stream(false); link.send(a.2) } label: { Label(a.0, systemImage:a.1).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle()) }.buttonStyle(.plain).disabled(!link.connected).help(a.2)
                }
                Spacer()
                Text("115200 baud  ·  8N1").font(.caption.monospaced()).foregroundStyle(.secondary)
            }.padding(22).frame(width:224).background(Color.white.opacity(0.045))
            }
            if link.mirror { Remote(link:link,theater:$theater).padding(theater ? 0 : 22).frame(maxWidth:.infinity,maxHeight:.infinity) } else {
            VStack(spacing:16) {
                HStack {
                    Text("Serial console").font(.headline)
                    Spacer()
                    Button("Copy") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(link.log,forType:.string) }
                    Button("Clear") { link.log = "" }
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        Text(link.log.isEmpty ? (link.connected ? "Ready for commands." : "Connect your Cardputer with a USB data cable, open Bruce, then choose Connect.") : link.log)
                            .font(.system(size:13,design:.monospaced)).foregroundStyle(Color.mint).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).padding()
                        Color.clear.frame(height:1).id("end")
                    }.background(.black.opacity(0.55),in:RoundedRectangle(cornerRadius:10))
                    .onChange(of:link.log) { _,_ in proxy.scrollTo("end") }
                }
                HStack {
                    TextField("Enter a Bruce command",text:$command).textFieldStyle(.roundedBorder).onSubmit { submit() }
                    Button("Send") { submit() }.disabled(command.isEmpty)
                }.disabled(!link.connected)
            }.padding(22)
            }
        }.frame(minWidth:760,minHeight:550).background(Color(red:0.075,green:0.085,blue:0.105)).preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didEnterFullScreenNotification)) { _ in
            if link.mirror { theater = true }
        }
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didExitFullScreenNotification)) { _ in theater = false }
        .onChange(of:link.connected) { _,connected in if !connected { theater = false } }
        .onAppear {
            if let url = Bundle.main.url(forResource:"Shark",withExtension:"icns"),
               let icon = NSImage(contentsOf:url) {
                NSApp.applicationIconImage = icon
                NSApp.dockTile.display()
            }
            link.scan()
        }
        .onReceive(Timer.publish(every:1,on:.main,in:.common).autoconnect()) { _ in link.scan() }
        .onReceive(Timer.publish(every:0.05,on:.main,in:.common).autoconnect()) { _ in link.poll() }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)) { _ in link.disconnect() }
        .onDisappear { link.disconnect() }
    }
    func submit() { link.send(command); command = "" }
}
@main struct BruceApp: App {
    var body: some Scene { Window("Bruce USB",id:"main") { Dashboard() }.defaultSize(width:920,height:610) }
}
