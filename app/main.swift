import Cocoa
import CoreText
import WebKit
import CoreImage
import Foundation
import Darwin

// MARK: - 数据


let stageHTML = #"""
<!doctype html><html><head><meta charset="utf-8">
<style>html,body{margin:0;height:100%;background:#05070b;overflow:hidden}#gl{position:absolute;inset:0;width:100%;height:100%;display:block}</style>
</head><body><canvas id="gl"></canvas>
<div id="fbar"><button id="fm">A−</button><button id="fp">A+</button></div>
<style>#fbar{position:fixed;top:54px;right:12px;display:flex;gap:6px;z-index:9}
#fbar button{background:rgba(255,255,255,.12);color:#fff;border:0;border-radius:11px;width:34px;height:22px;font:12px -apple-system}
#fbar button:active{background:rgba(255,255,255,.28)}</style>
<script>
var glc=document.getElementById('gl');
var gl=glc.getContext('webgl',{alpha:false,antialias:false});
var lyc=document.createElement('canvas'), ly=lyc.getContext('2d');
var W=0,H=0,DPR=1,bgP=null,txP=null,tex=null;
var st={lines:[],index:-1,progress:0,accent:'#6aa8ff'};
var curP=0,lastDraw=0,mode=0,accent=[.4,.6,1],lastIdx=-1,switchT=0,posAt=0,fs=1.0;
function rs(){DPR=window.devicePixelRatio||1;W=window.innerWidth;H=window.innerHeight;glc.width=W*DPR;glc.height=H*DPR;lyc.width=W*DPR;lyc.height=H*DPR;ly.setTransform(DPR,0,0,DPR,0,0);gl.viewport(0,0,glc.width,glc.height);if(tex){gl.deleteTexture(tex);tex=null;}}
window.addEventListener('resize',rs);rs();
function hex(h){h=(h||'#6aa8ff').replace('#','');return[parseInt(h.slice(0,2),16)/255,parseInt(h.slice(2,4),16)/255,parseInt(h.slice(4,6),16)/255];}
function sh(t,src){var s=gl.createShader(t);gl.shaderSource(s,src);gl.compileShader(s);return s;}
function prog(vs,fs){var p=gl.createProgram();gl.attachShader(p,sh(gl.VERTEX_SHADER,vs));gl.attachShader(p,sh(gl.FRAGMENT_SHADER,fs));gl.linkProgram(p);return p;}
var VS='attribute vec2 a;varying vec2 v;void main(){v=a*.5+.5;gl_Position=vec4(a,0.,1.);}';
var BGFS=['precision highp float;varying vec2 v;uniform float t;uniform vec3 c;',
 'float h(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}',
 'float n(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);}',
 'float fbm(vec2 p){float v=0.,a=.5;for(int k=0;k<5;k++){v+=a*n(p);p*=2.03;a*=.5;}return v;}',
 'void main(){vec2 p=v*vec2(2.6,2.0);float q=fbm(p+vec2(t*.05,-t*.03));float r=fbm(p*1.7+vec2(q*1.5,t*.04));float g=pow(r,1.7);',
 'vec3 col=vec3(.012,.016,.028)+c*g*.85;col+=c*.07*pow(1.-v.y,2.);',
 'float d=distance(v,vec2(.5));col*=smoothstep(.95,.22,d);gl_FragColor=vec4(col,1.);}'].join('');
var TXFS=['precision highp float;varying vec2 v;uniform sampler2D tex;uniform float t;uniform int mode;uniform vec3 c;',
 'void main(){vec2 uv=v;',
 'if(mode==0){uv.x+=sin(uv.y*26.0+t*2.5)*.0035;}',
 'else if(mode==1){uv.x+=(uv.y-.5)*.08;}',
 'else if(mode==2){uv.x+=sin(uv.y*34.0-t*4.0)*.006;}',
 'else if(mode==3){uv.x+=(v.x-.5)*.02;}',
 'else{float band=floor(uv.y*24.0);float nn=fract(sin(dot(vec2(band,floor(t*8.0)),vec2(12.9898,78.233)))*43758.5453);uv.x+=(nn-.5)*.09*step(.55,nn);}',
 'float ca=mode==3?.008:(mode==0?.0022:.004);',
 'float r=texture2D(tex,uv+vec2(ca,0.0)).r;',
 'float g=texture2D(tex,uv).g;',
 'float b=texture2D(tex,uv-vec2(ca,0.0)).b;',
 'float a=texture2D(tex,uv).a;',
 'float bl=0.0;',
 'for(int i=0;i<8;i++){float k=float(i);bl+=texture2D(tex,uv+vec2(sin(k*2.4+t)*0.012,cos(k*1.7+t)*0.012)).a;}',
 'bl/=8.0;vec3 col=vec3(r,g,b)+c*bl*.9;',
 'gl_FragColor=vec4(col,a+bl*.55);}'].join('');
function quad(p){var b=gl.createBuffer();gl.bindBuffer(gl.ARRAY_BUFFER,b);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,1,-1,-1,1,1,1]),gl.STATIC_DRAW);var l=gl.getAttribLocation(p,'a');gl.enableVertexAttribArray(l);gl.vertexAttribPointer(l,2,gl.FLOAT,false,0,0);return b;}
bgP=prog(VS,BGFS);txP=prog(VS,TXFS);quad(bgP);quad(txP);
function lineAt(i){return (i>=0&&i<st.lines.length)?st.lines[i]:'';}
function chars(txt,cx,cy,size,alpha,lit,glow,blur,ripple,t){
  if(!txt)return;var cs=Array.from(txt);
  ly.font='600 '+size+'px "PingFang SC",system-ui';
  var ws=cs.map(function(ch){return ly.measureText(ch).width;}),tot=0;for(var i=0;i<ws.length;i++)tot+=ws[i];
  var maxW=W*0.90,rows=[],n=cs.length;
  var canWrap=size>=26&&tot>maxW&&cs.length>3;
  if(canWrap){
    var half=tot/2,acc=0,split=0;
    for(;split<cs.length;split++){acc+=ws[split];if(acc>=half)break;}
    split=Math.min(cs.length-1,Math.max(1,split));
    rows=[{c:cs.slice(0,split),w:ws.slice(0,split),st:0},{c:cs.slice(split),w:ws.slice(split),st:split}];
  }else{
    if(tot>maxW&&size>0){var k=maxW/tot;size*=k;ly.font='600 '+size+'px "PingFang SC",system-ui';ws=cs.map(function(ch){return ly.measureText(ch).width;});tot=0;for(var i=0;i<ws.length;i++)tot+=ws[i];}
    rows=[{c:cs,w:ws,st:0}];
  }
  var litF=lit*n;
  ly.save();ly.textAlign='left';ly.textBaseline='middle';ly.globalAlpha=alpha;ly.filter=blur?'blur(7px)':'none';
  for(var r=0;r<rows.length;r++){
    var row=rows[r],rt=0;for(var i=0;i<row.w.length;i++)rt+=row.w[i];
    var x=cx-rt/2,yy=cy+(rows.length===2?(r===0?-size*0.62:size*0.62):0)+(ripple?Math.sin(t/260+r*.6)*4:0);
    for(var j=0;j<row.c.length;j++){
      var gi=row.st+j;
      ly.shadowBlur=0;ly.fillStyle='rgba(255,255,255,0.22)';ly.fillText(row.c[j],x,yy);
      var f=Math.max(0,Math.min(1,litF-gi));
      if(f>0.01){ly.globalAlpha=alpha*Math.min(1,f*1.15);ly.shadowColor='rgba(255,255,255,.9)';ly.shadowBlur=26*Math.min(1,f*2);ly.fillStyle='#fff';ly.fillText(row.c[j],x,yy);ly.globalAlpha=alpha;}
      x+=row.w[j];
    }
  }
  ly.restore();
}
function draw(t){
  ly.setTransform(DPR,0,0,DPR,0,0);ly.clearRect(0,0,W,H);
  if(st.fs){fs=st.fs;} var base=Math.min(62,Math.max(36,W*.088))*fs;
  var age=(t-switchT)/1000; if(age<0)age=0;
  var shake=Math.exp(-age*11)*Math.sin(t*.11)*6;
  var slide=Math.exp(-age*12)*(Math.sin(t*.01)*1)*26;
  var fade=Math.min(1,age/0.16);var cx=W/2+shake+slide,cy=H*.40+(1-fade)*14;
  if(mode===0){
    for(var k=-5;k<=5;k++){
      if(k===0)continue;
      var ak=Math.abs(k);
      chars(lineAt(st.index+k),cx,cy+k*58,base*(0.46-ak*0.05),Math.max(0.05,0.30-ak*0.05),0,false,true,false,t);
    }
    chars(lineAt(st.index),cx,cy,base,1,curP,true,false,false,t);
  }
  else if(mode===1){for(var k=-2;k<=2;k++){var tx=lineAt(st.index+k);if(!tx)continue;var sc=1-Math.abs(k)*.12;chars(tx,cx,cy+k*96*sc,base*sc,k===0?1:.40,k===0?curP:0,k===0,false,false,t);}}
  else if(mode===2){for(var i=0;i<3;i++){ly.save();ly.rotate((i-1)*.05);chars(lineAt(st.index),cx,cy+(i-1)*8,base*(1-i*.06),i===0?1:.42-i*.10,curP,i===0,false,false,t);ly.restore();}}
  else if(mode===3){chars(lineAt(st.index),cx+7,cy+3,base,.40,curP,false,true,false,t);chars(lineAt(st.index),cx,cy,base,1,curP,true,false,false,t);}
  else{chars(lineAt(st.index),cx,cy,base,1,curP,true,false,false,t);}
}
function frame(t){
  if(t-lastDraw<15){requestAnimationFrame(frame);return;}
  var dt=Math.min(.06,(t-lastDraw)/1000||0);lastDraw=t;
  if(st.times&&st.times.length){var pos=st.pos+(st.playing?(performance.now()-posAt)/1000:0);var idx=-1;for(var q=0;q<st.times.length;q++){if(st.times[q]<=pos)idx=q;else break;}if(idx>=0){var s0=st.times[idx],s1=(idx+1<st.times.length)?st.times[idx+1]:(s0+4);var ln=st.lines[idx]||'';var cn=Array.from(ln).length;var est=Math.min(Math.max(.4,s1-s0-.25),cn*0.30+0.5);var pr=Math.max(0,Math.min(1,(pos-s0)/est));var ct=st.ct&&st.ct[idx];var ln2=Array.from(st.lines[idx]||'');if(ct&&ct.length===ln2.length){var lit2=0;for(var ci=0;ci<ct.length;ci++){var a0=ct[ci][0],a1=ct[ci][1];if(pos>=a1){lit2+=1;}else if(pos>a0){lit2+=(pos-a0)/Math.max(.05,a1-a0);}}pr=lit2/ln2.length;}st.index=idx;st.progress=pr;}}
  curP+=(st.progress-curP)*Math.min(1,dt*20);
  accent=hex(st.accent);draw(t);
  if(!tex){tex=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,tex);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);}
  gl.bindTexture(gl.TEXTURE_2D,tex);
  gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL,true);
  gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,true);
  gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,lyc);
  gl.viewport(0,0,glc.width,glc.height);gl.disable(gl.BLEND);
  gl.useProgram(bgP);var la=gl.getAttribLocation(bgP,'a');gl.enableVertexAttribArray(la);gl.vertexAttribPointer(la,2,gl.FLOAT,false,0,0);
  gl.uniform1f(gl.getUniformLocation(bgP,'t'),t/1000);gl.uniform3f(gl.getUniformLocation(bgP,'c'),accent[0],accent[1],accent[2]);
  gl.drawArrays(gl.TRIANGLE_STRIP,0,4);
  gl.enable(gl.BLEND);gl.blendFunc(gl.ONE,gl.ONE_MINUS_SRC_ALPHA);
  gl.useProgram(txP);var lb=gl.getAttribLocation(txP,'a');gl.enableVertexAttribArray(lb);gl.vertexAttribPointer(lb,2,gl.FLOAT,false,0,0);
  gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,tex);
  gl.uniform1i(gl.getUniformLocation(txP,'tex'),0);
  gl.uniform1f(gl.getUniformLocation(txP,'t'),t/1000);
  gl.uniform1i(gl.getUniformLocation(txP,'mode'),mode);
  gl.uniform3f(gl.getUniformLocation(txP,'c'),accent[0],accent[1],accent[2]);
  gl.drawArrays(gl.TRIANGLE_STRIP,0,4);
  requestAnimationFrame(frame);
}
window.stage={update:function(s){if(s.index!==undefined&&s.index!==lastIdx){lastIdx=s.index;switchT=performance.now();}for(var k in s)st[k]=s[k];posAt=performance.now();},setMode:function(m){var a=['flow','stairs','chorus','glass','glitch'];mode=a.indexOf(m)>=0?a.indexOf(m):0;}};
document.getElementById('fm').onclick=function(){fs=Math.max(0.75,fs-0.1);try{window.webkit.messageHandlers.font.postMessage(fs);}catch(e){}};
document.getElementById('fp').onclick=function(){fs=Math.min(1.6,fs+0.1);try{window.webkit.messageHandlers.font.postMessage(fs);}catch(e){}};
requestAnimationFrame(frame);
document.addEventListener('mousemove',function(){try{window.webkit.messageHandlers.hover.postMessage(1)}catch(e){}});</script></body></html>
"""#

struct Snapshot {
    var name = "TuneLink"
    var state = "STOPPED"
    var title = ""
    var artist = ""
    var album = ""
    var position: Double = 0
    var duration: Double = 0
    var volume: Int = 85
    var muted = false
    var art = ""
    var online = false
    var connected = true
    var canPrev = false
    var canNext = false
    var nextTitle = ""
}

struct LyricLine { let time: Double; let text: String }

func fmtTime(_ v: Double) -> String {
    let t = max(0, Int(v))
    return String(format: "%d:%02d", t / 60, t % 60)
}

// MARK: - 控件

final class HoverButton: NSButton {
    var fastTip: String?
    private static var tipWin: NSWindow?
    var baseColor: NSColor = .clear
    var hoverColor: NSColor = NSColor.white.withAlphaComponent(0.13)
    private let bg = CALayer()
    private var tracking: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }
    private func setup() {
        wantsLayer = true
        bezelStyle = .inline
        isBordered = false
        title = ""
        imagePosition = .imageOnly
        bg.backgroundColor = baseColor.cgColor
        layer?.insertSublayer(bg, at: 0)
    }
    override func layout() {
        super.layout()
        bg.frame = bounds
        bg.cornerRadius = min(bounds.width, bounds.height) / 2
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(t)
        tracking = t
    }
    override func mouseEntered(with event: NSEvent) {
        hover(true)
        guard let t = fastTip, !t.isEmpty else { return }
        HoverButton.tipWin?.orderOut(nil)
        let label = NSTextField(labelWithString: t)
        label.font = .systemFont(ofSize: 10.5)
        label.textColor = .white
        label.sizeToFit()
        let pad: CGFloat = 6
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: label.frame.width + pad * 2, height: label.frame.height + pad),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.level = .floating
        w.ignoresMouseEvents = true
        let box = NSView(frame: NSRect(origin: .zero, size: w.frame.size))
        box.wantsLayer = true
        box.layer?.backgroundColor = NSColor(calibratedWhite: 0.1, alpha: 0.92).cgColor
        box.layer?.cornerRadius = 6
        label.frame.origin = NSPoint(x: pad, y: pad / 2)
        box.addSubview(label)
        w.contentView = box
        let p = NSEvent.mouseLocation
        w.setFrameOrigin(NSPoint(x: p.x + 10, y: p.y - w.frame.height - 6))
        w.orderFrontRegardless()
        HoverButton.tipWin = w
    }
    override func mouseExited(with event: NSEvent) {
        hover(false)
        HoverButton.tipWin?.orderOut(nil)
        HoverButton.tipWin = nil
    }
    private func hover(_ on: Bool) {
        let anim = CABasicAnimation(keyPath: "backgroundColor")
        anim.fromValue = bg.backgroundColor
        anim.toValue = (on ? hoverColor : baseColor).cgColor
        anim.duration = 0.16
        bg.backgroundColor = (on ? hoverColor : baseColor).cgColor
        bg.add(anim, forKey: "bg")
        let spring = CASpringAnimation(keyPath: "transform.scale")
        spring.fromValue = on ? 0.94 : 1.06
        spring.toValue = on ? 1.06 : 1.0
        spring.damping = 13
        spring.stiffness = 240
        spring.mass = 0.6
        spring.duration = spring.settlingDuration
        layer?.add(spring, forKey: "hover")
    }
    override func mouseDown(with event: NSEvent) {
        let press = CASpringAnimation(keyPath: "transform.scale")
        press.fromValue = 1.0
        press.toValue = 0.90
        press.damping = 18
        press.stiffness = 320
        press.duration = 0.12
        layer?.add(press, forKey: "press")
        super.mouseDown(with: event)
        let release = CASpringAnimation(keyPath: "transform.scale")
        release.fromValue = 0.90
        release.toValue = 1.0
        release.damping = 12
        release.stiffness = 240
        release.duration = release.settlingDuration
        layer?.add(release, forKey: "hover")
    }
}

final class TrackSlider: NSSlider {
    private(set) var isDragging = false
    override func mouseDown(with event: NSEvent) {
        isDragging = true
        super.mouseDown(with: event)
        isDragging = false
    }
}

final class LyricsTextView: NSTextView {
    var onLine: ((Int) -> Void)?
    var lineRanges: [NSRange] = []
    override func mouseDown(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        let idx = characterIndexForInsertion(at: pt)
        if let i = lineRanges.firstIndex(where: { NSLocationInRange(idx, $0) }) {
            onLine?(i)
            return
        }
        super.mouseDown(with: event)
    }
}

// MARK: - 播放器 / 歌词


final class TTMLParser: NSObject, XMLParserDelegate {
    var lines: [(Double, String)] = []
    var charTimes: [[[Double]]] = []
    private var curSpans: [(Double, Double, String)] = []
    private var inP = false
    private var inSpan = false
    private var spanStart = 0.0
    private var spanEnd = 0.0
    private var spanText = ""
    private var pStart = 0.0
    private var skipSpan = false

    private func parseTime(_ s: String?) -> Double? {
        guard var v = s?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return nil }
        if v.hasSuffix("s") { v.removeLast() }
        if v.contains(":") {
            let parts = v.split(separator: ":").map { Double($0) ?? 0 }
            if parts.count == 3 { return parts[0] * 3600 + parts[1] * 60 + parts[2] }
            if parts.count == 2 { return parts[0] * 60 + parts[1] }
            return nil
        }
        return Double(v)
    }

    private func local(_ name: String) -> String {
        String(name.split(separator: ":").last ?? Substring(name))
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        let n = local(elementName)
        if n == "p" {
            inP = true; curSpans = []
            pStart = parseTime(attributes["begin"]) ?? 0
        } else if n == "span" && inP {
            inSpan = true
            spanStart = parseTime(attributes["begin"]) ?? pStart
            spanEnd = parseTime(attributes["end"]) ?? spanStart
            spanText = ""
            let role = attributes["ttm:role"] ?? attributes["role"] ?? ""
            skipSpan = role.contains("x-translation") || role.contains("x-roman")
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inSpan { spanText += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName: String?) {
        let n = local(elementName)
        if n == "span" && inSpan {
            if !skipSpan {
                curSpans.append((spanStart, spanEnd, spanText))
            }
            inSpan = false
        } else if n == "p" && inP {
            let text = curSpans.map { $0.2 }.joined()
            if !text.trimmingCharacters(in: .whitespaces).isEmpty {
                lines.append((pStart, text))
                var arr: [[Double]] = []
                for sp in curSpans {
                    let chars = Array(sp.2)
                    let m = max(1, chars.count)
                    let dur = max(0.05, sp.1 - sp.0)
                    for i in 0..<m {
                        arr.append([sp.0 + dur * Double(i) / Double(m), sp.0 + dur * Double(i + 1) / Double(m)])
                    }
                }
                charTimes.append(arr)
            }
            inP = false
        }
    }
}

final class Player {
    static let shared = Player()

    var snap = Snapshot()
    var lyrics: [LyricLine] = []
    var lyricInfo = ""
    var charTimes: [[[Double]]] = []
    var amllKey = ""
    var artFallback = ""
    var onUpdate: (() -> Void)?

    private var lastKey = ""
    private var timer: Timer?
    private let base = URL(string: "http://127.0.0.1:47999")!
    private let headers = [
        "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)",
        "Referer": "https://music.163.com/",
    ]

    func start() {
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.fetch() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        fetch()
    }

    private func trackKey(_ s: Snapshot) -> String { s.title + "|" + s.artist }

    private func fetch() {
        var req = URLRequest(url: base.appendingPathComponent("status"))
        req.timeoutInterval = 2
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self else { return }
            var s = Snapshot()
            if let data, let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                s.online = true
                s.name = o["name"] as? String ?? s.name
                s.state = o["state"] as? String ?? "STOPPED"
                s.title = o["title"] as? String ?? ""
                s.artist = o["artist"] as? String ?? ""
                s.album = o["album"] as? String ?? ""
                s.position = o["position"] as? Double ?? 0
                s.duration = o["duration"] as? Double ?? 0
                s.volume = o["volume"] as? Int ?? 85
                s.muted = o["muted"] as? Bool ?? false
                s.art = o["art"] as? String ?? ""
                s.connected = o["connected"] as? Bool ?? true
                s.canPrev = o["can_prev"] as? Bool ?? false
                s.canNext = o["can_next"] as? Bool ?? false
                s.nextTitle = o["next_title"] as? String ?? ""
            }
            DispatchQueue.main.async {
                let oldKey = self.trackKey(self.snap)
                self.snap = s
                if self.trackKey(s) != oldKey {
                    self.loadLyrics(title: s.title, artist: s.artist)
                }
                self.onUpdate?()
            }
        }.resume()
    }

    // MARK: 歌词

    private func cleanTitle(_ t: String) -> String {
        var s = t
        for pattern in ["\\([^)]*\\)", "（[^）]*）", "\\[[^\\]]*\\]", "【[^】]*】"] {
            s = s.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        return s.trimmingCharacters(in: .whitespaces)
    }

    private func loadLyrics(title: String, artist: String) {
        lastKey = title + "|" + artist
        lyrics = []
        artFallback = ""
        lyricInfo = title.isEmpty ? "" : "歌词加载中…"
        onUpdate?()
        guard !title.isEmpty else { return }

        let baseTitle = cleanTitle(title).isEmpty ? title : cleanTitle(title)
        var comp = URLComponents(string: "https://music.163.com/api/search/get/web")!
        comp.queryItems = [
            URLQueryItem(name: "s", value: (baseTitle + " " + artist).trimmingCharacters(in: .whitespaces)),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "offset", value: "0"),
            URLQueryItem(name: "total", value: "true"),
            URLQueryItem(name: "limit", value: "10"),
        ]
        guard let url = comp.url else { return }
        getJSON(url) { [weak self] obj in
            guard let self else { return }
            let songs = (obj?["result"] as? [String: Any])?["songs"] as? [[String: Any]] ?? []
            let ranked = self.rankSongs(songs, title: baseTitle, artist: artist)
            guard let first = ranked.first, let sid = first["id"] as? Int else {
                self.lyricInfo = "暂无歌词"
                self.onUpdate?()
                return
            }
            self.fetchArt(sid)
            self.tryLyric(ranked, 0)
            self.fetchAmll(sid, key: title + "|" + artist, title: baseTitle, artist: artist)
        }
    }

    private func fetchAmll(_ sid: Int, key: String, title: String, artist: String) {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/TuneLink/lyrics", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("\(sid).ttml")
        if let data = try? Data(contentsOf: file), let text = String(data: data, encoding: .utf8) {
            applyTTML(text, key: key)
            return
        }
        var comp = URLComponents(string: "https://api.amll.dev/v1/lyrics/search")!
        comp.queryItems = [URLQueryItem(name: "q", value: title + " " + artist),
                           URLQueryItem(name: "pageSize", value: "5")]
        guard let url = comp.url else { return }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("TuneLink/1.0", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self, let data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let d = obj["data"] as? [String: Any],
                  let items = d["items"] as? [[String: Any]] else { return }
            var target: String? = nil
            for it in items {
                if let ids = it["ncmMusicIds"] as? [String], let first = ids.first { target = first; break }
            }
            guard let ncm = target,
                  let gurl = URL(string: "https://api.amll.dev/v1/lyrics/get?ncmMusicId=\(ncm)") else { return }
            var greq = URLRequest(url: gurl)
            greq.timeoutInterval = 8
            greq.setValue("TuneLink/1.0", forHTTPHeaderField: "User-Agent")
            URLSession.shared.dataTask(with: greq) { [weak self] data2, _, _ in
                guard let self, let data2,
                      let obj2 = try? JSONSerialization.jsonObject(with: data2) as? [String: Any],
                      let d2 = obj2["data"] as? [String: Any],
                      let ttml = d2["lyrics"] as? String, ttml.contains("<tt") else { return }
                try? ttml.data(using: .utf8)?.write(to: file)
                self.applyTTML(ttml, key: key)
                self.pruneAmllCache(dir)
            }.resume()
        }.resume()
    }

    private func pruneAmllCache(_ dir: URL) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]) else { return }
        var total = 0
        var entries: [(URL, Int, Date)] = []
        for f in files {
            let size = (try? f.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let date = (try? f.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            total += size
            entries.append((f, size, date))
        }
        if total <= 20 * 1024 * 1024 { return }
        for e in entries.sorted(by: { $0.2 < $1.2 }) {
            try? fm.removeItem(at: e.0)
            total -= e.1
            if total <= 20 * 1024 * 1024 { break }
        }
    }

    private func applyTTML(_ text: String, key: String) {
        let parser = TTMLParser()
        guard let data = text.data(using: .utf8) else { return }
        let xml = XMLParser(data: data)
        xml.delegate = parser
        xml.parse()
        guard !parser.lines.isEmpty, parser.lines.count == parser.charTimes.count else { return }
        DispatchQueue.main.async {
            guard self.lastKey == key else { return }
            self.lyrics = parser.lines.map { LyricLine(time: $0.0, text: $0.1) }
            self.charTimes = parser.charTimes
            self.amllKey = key
            self.lyricInfo = ""
            self.onUpdate?()
        }
    }

    private func fetchArt(_ sid: Int) {
        let durl = URL(string: "https://music.163.com/api/song/detail?ids=%5B\(sid)%5D")!
        getJSON(durl) { [weak self] o in
            guard let self else { return }
            if let songs = o?["songs"] as? [[String: Any]],
               let album = songs.first?["album"] as? [String: Any],
               let pic = album["picUrl"] as? String, !pic.isEmpty {
                self.artFallback = pic
                self.onUpdate?()
            }
        }
    }

    private func tryLyric(_ ranked: [[String: Any]], _ index: Int) {
        let limit = min(4, ranked.count)
        if index >= limit {
            lyricInfo = "暂无歌词"
            onUpdate?()
            return
        }
        guard let sid = ranked[index]["id"] as? Int else {
            tryLyric(ranked, index + 1)
            return
        }
        let lurl = URL(string: "https://music.163.com/api/song/lyric?id=\(sid)&lv=1&kv=1&tv=-1")!
        getJSON(lurl) { [weak self] o in
            guard let self else { return }
            let lrc = ((o?["lrc"] as? [String: Any])?["lyric"] as? String) ?? ""
            let parsed = self.parseLRC(lrc)
            if parsed.isEmpty {
                self.tryLyric(ranked, index + 1)
            } else {
                self.lyrics = parsed
                self.lyricInfo = ""
                self.onUpdate?()
            }
        }
    }

    private func rankSongs(_ songs: [[String: Any]], title: String, artist: String) -> [[String: Any]] {
        songs.map { s -> (Int, [String: Any]) in
            let name = (s["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let artists = (s["artists"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }.joined(separator: "/")
            var score = 0
            if name == title { score += 3 }
            else if name.contains(title) || title.contains(name) { score += 1 }
            if artist.isEmpty {
                score += 1
            } else if artists == artist {
                score += 3
            } else if artists.contains(artist) || artist.contains(artists) {
                score += 2
            }
            return (score, s)
        }
        .sorted { $0.0 > $1.0 }
        .map { $0.1 }
    }

    func parseLRC(_ text: String) -> [LyricLine] {
        var out: [LyricLine] = []
        guard let re = try? NSRegularExpression(pattern: "\\[(\\d{1,2}):(\\d{1,2})(?:[.:](\\d{1,3}))?\\]") else { return [] }
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            let ns = line as NSString
            let ms = re.matches(in: line, range: NSRange(location: 0, length: ns.length))
            guard !ms.isEmpty else { continue }
            var times: [Double] = []
            var end = 0
            for m in ms {
                if m.range.location > end { break }
                let mm = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let ss = Double(ns.substring(with: m.range(at: 2))) ?? 0
                var frac = 0.0
                if m.range(at: 3).location != NSNotFound {
                    let f = ns.substring(with: m.range(at: 3))
                    frac = (Double(f) ?? 0) / pow(10, Double(f.count))
                }
                times.append(mm * 60 + ss + frac)
                end = m.range.location + m.range.length
            }
            let lyric = ns.substring(from: end).trimmingCharacters(in: .whitespaces)
            if lyric.isEmpty { continue }
            // 过滤掉 LRC 里的「主歌 2」「副歌」之类的占位行
            if lyric.range(of: "^(主歌|副歌|间奏|前奏|尾奏|桥段)\\s*\\d*$", options: .regularExpression) != nil {
                continue
            }
            for t in times { out.append(LyricLine(time: t, text: lyric)) }
        }
        return out.sorted { $0.time < $1.time }
    }

    func currentLine(at pos: Double) -> Int {
        guard !lyrics.isEmpty else { return -1 }
        var idx = -1
        for (i, l) in lyrics.enumerated() {
            if l.time <= pos + 0.25 { idx = i } else { break }
        }
        return idx
    }

    private func getJSON(_ url: URL, completion: @escaping ([String: Any]?) -> Void) {
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        URLSession.shared.dataTask(with: req) { data, _, _ in
            var obj: [String: Any]?
            if let data { obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] }
            DispatchQueue.main.async { completion(obj) }
        }.resume()
    }

    // MARK: 队列

    func fetchQueue(completion: @escaping (String) -> Void) {
        var req = URLRequest(url: base.appendingPathComponent("queue"))
        req.timeoutInterval = 3
        URLSession.shared.dataTask(with: req) { data, _, _ in
            var text = "读取失败"
            if let data, let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                var lines: [String] = []
                func name(_ d: [String: Any]?) -> String {
                    guard let d else { return "—" }
                    let t = d["title"] as? String ?? "—"
                    let a = d["artist"] as? String ?? ""
                    return a.isEmpty ? t : "\(t) — \(a)"
                }
                lines.append("正在播放")
                lines.append("  " + name(o["current"] as? [String: Any]))
                lines.append("")
                lines.append("下一首")
                lines.append("  " + name(o["next"] as? [String: Any]))
                let hist = o["history"] as? [[String: Any]] ?? []
                if !hist.isEmpty {
                    lines.append("")
                    lines.append("最近播放")
                    for h in hist.prefix(12) { lines.append("  " + name(h)) }
                }
                text = lines.joined(separator: "\n")
            }
            DispatchQueue.main.async { completion(text) }
        }.resume()
    }

    // MARK: 控制
    func send(_ action: String, _ value: Any? = nil, relative: Bool = false) {
        var body: [String: Any] = ["action": action]
        if let value { body["value"] = value }
        if relative { body["relative"] = true }
        var req = URLRequest(url: base.appendingPathComponent("control"))
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        URLSession.shared.dataTask(with: req) { _, _, _ in }.resume()
    }
}

// MARK: - 主窗口


final class DesktopWidget: NSWindow {
    enum Kind: Int { case small = 0, medium = 1, large = 2 }
    let kind: Kind
    private let glass = NSVisualEffectView()
    private let cover = NSImageView()
    private let titleL = NSTextField(labelWithString: "")
    private let artistL = NSTextField(labelWithString: "")
    private let lineL = NSTextField(labelWithString: "")
    private let prevL = NSTextField(labelWithString: "")
    private let nextL = NSTextField(labelWithString: "")
    private let bar = NSProgressIndicator()

    init(kind: Kind) {
        self.kind = kind
        let w: CGFloat = kind == .small ? 180 : 360
        let h: CGFloat = kind == .small ? 180 : (kind == .medium ? 180 : 360)
        super.init(contentRect: NSRect(x: 0, y: 0, width: w, height: h),
                   styleMask: [.borderless], backing: .buffered, defer: false)
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        glass.frame = NSRect(x: 0, y: 0, width: w, height: h)
        glass.material = .hudWindow
        glass.blendingMode = .behindWindow
        glass.state = .active
        glass.wantsLayer = true
        glass.layer?.cornerRadius = 24
        glass.layer?.masksToBounds = true
        contentView = glass

        for l in [titleL, artistL, lineL, prevL, nextL] {
            l.alignment = .center
            l.lineBreakMode = .byTruncatingTail
            l.maximumNumberOfLines = 1
            glass.addSubview(l)
        }
        titleL.font = .systemFont(ofSize: kind == .large ? 18 : 14, weight: .semibold)
        titleL.textColor = .white
        artistL.font = .systemFont(ofSize: 11)
        artistL.textColor = NSColor.white.withAlphaComponent(0.55)
        lineL.font = .systemFont(ofSize: kind == .large ? 20 : 14, weight: .semibold)
        lineL.textColor = .white
        prevL.font = .systemFont(ofSize: 12)
        prevL.textColor = NSColor.white.withAlphaComponent(0.35)
        nextL.font = .systemFont(ofSize: 12)
        nextL.textColor = NSColor.white.withAlphaComponent(0.35)

        cover.wantsLayer = true
        cover.layer?.cornerRadius = 14
        cover.layer?.masksToBounds = true
        cover.imageScaling = .scaleProportionallyUpOrDown
        glass.addSubview(cover)

        bar.style = .bar
        bar.isIndeterminate = false
        bar.minValue = 0
        bar.maxValue = 1
        bar.controlSize = .small
        glass.addSubview(bar)

        layout()
    }

    private func layout() {
        let b = glass.bounds
        switch kind {
        case .small:
            cover.frame = NSRect(x: 54, y: 70, width: 72, height: 72)
            titleL.frame = NSRect(x: 14, y: 40, width: b.width - 28, height: 20)
            artistL.frame = NSRect(x: 14, y: 24, width: b.width - 28, height: 14)
            lineL.isHidden = true; prevL.isHidden = true; nextL.isHidden = true; bar.isHidden = true
        case .medium:
            cover.frame = NSRect(x: 16, y: 30, width: 120, height: 120)
            titleL.frame = NSRect(x: 148, y: 108, width: b.width - 164, height: 22)
            artistL.frame = NSRect(x: 148, y: 88, width: b.width - 164, height: 14)
            lineL.frame = NSRect(x: 148, y: 48, width: b.width - 164, height: 26)
            prevL.isHidden = true; nextL.isHidden = true
            bar.frame = NSRect(x: 148, y: 28, width: b.width - 164, height: 10)
        case .large:
            cover.frame = NSRect(x: 20, y: 196, width: 132, height: 132)
            titleL.frame = NSRect(x: 160, y: 292, width: b.width - 176, height: 24)
            artistL.frame = NSRect(x: 160, y: 272, width: b.width - 176, height: 16)
            prevL.frame = NSRect(x: 20, y: 150, width: b.width - 40, height: 18)
            lineL.frame = NSRect(x: 20, y: 112, width: b.width - 40, height: 30)
            nextL.frame = NSRect(x: 20, y: 84, width: b.width - 40, height: 18)
            bar.frame = NSRect(x: 20, y: 40, width: b.width - 40, height: 10)
        }
    }

    func update(_ s: Snapshot, lyrics: [LyricLine], line idx: Int, cover img: NSImage?) {
        if let img { cover.image = img }
        titleL.stringValue = s.title
        artistL.stringValue = s.artist.isEmpty ? s.album : s.artist
        func txt(_ i: Int) -> String { (i >= 0 && i < lyrics.count) ? lyrics[i].text : "" }
        lineL.stringValue = txt(idx)
        prevL.stringValue = txt(idx - 1)
        nextL.stringValue = txt(idx + 1)
        if kind != .small {
            bar.maxValue = max(1, s.duration)
            bar.doubleValue = s.position
        }
    }
}

final class MainWindowController: NSObject {
    let window: NSWindow
    private var bgImage = NSImageView()
    private var rawCover: NSImage?
    private var auraView = NSImageView()
    private var auraMask = CALayer()
    private var artContainer = NSView()
    private var artView = NSImageView()
    private var titleLabel = NSTextField(labelWithString: "还没收到投播")
    private var artistLabel = NSTextField(labelWithString: "")
    private var stateDot = NSView()
    private var stateLabel = NSTextField(labelWithString: "待机")
    private var progress = TrackSlider()
    private var leftTime = NSTextField(labelWithString: "0:00")
    private var rightTime = NSTextField(labelWithString: "--:--")
    private var playButton = HoverButton()
    private var prevButton = HoverButton()
    private var nextButton = HoverButton()
    private var stopButton = HoverButton()
    private var volumeSlider = TrackSlider()
    private var volumeLabel = NSTextField(labelWithString: "85")
    private var muteButton = HoverButton()
    private var lyricsScroll = NSScrollView()
    private var lyricsText = LyricsTextView()
    private var controlGlass: NSView!
    private var lyricsGlass: NSView!
    private var emptyCard: NSView!
    private var emptyContent: NSView!
    private var lineRanges: [NSRange] = []
    private var lastArt = ""
    private var currentLine = -1
    private var renderedKey = ""
    private var queuePopover: NSPopover?
    private var queueAnchor: NSView?
    private var connectButton: HoverButton?
    private var immersive: ImmersiveView!
    private var immersiveOn = false
    private var pinned = false
    private weak var pinButton: HoverButton?
    private weak var fontLabel: NSTextField?
    private var widgets: [Int: DesktopWidget] = [:]
    private var themeColor = NSColor.systemBlue

    override init() {
        let rect = NSRect(x: 0, y: 0, width: 420, height: 660)
        window = NSWindow(contentRect: rect,
                          styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                          backing: .buffered,
                          defer: false)
        super.init()
        window.title = "TuneLink"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.center()
        build()
        Player.shared.onUpdate = { [weak self] in self?.refresh() }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            self?.handleKey(e) ?? e
        }
        refresh()
    }

    private func y(_ top: CGFloat, _ h: CGFloat) -> CGFloat {
        (window.contentView?.bounds.height ?? 660) - top - h
    }

    // MARK: 构建

    private func build() {
        let W: CGFloat = 420
        let effect = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: W, height: 660))
        effect.material = .underWindowBackground
        effect.blendingMode = .behindWindow
        effect.state = .active
        window.contentView = effect

        bgImage.frame = effect.bounds
        bgImage.autoresizingMask = [.width, .height]
        bgImage.imageScaling = .scaleAxesIndependently
        bgImage.alphaValue = 0.30
        effect.addSubview(bgImage)

        let scrim = NSView(frame: effect.bounds)
        scrim.autoresizingMask = [.width, .height]
        scrim.wantsLayer = true
        scrim.layer?.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.46).cgColor
        effect.addSubview(scrim)

        // 封面光晕（模糊封面 + 径向遮罩，边缘柔和无硬边）
        auraView.frame = NSRect(x: (W - 260) / 2, y: y(-20, 260), width: 260, height: 260)
        auraView.imageScaling = .scaleAxesIndependently
        auraView.alphaValue = 0
        auraView.wantsLayer = true
        auraMask.frame = auraView.bounds
        auraMask.contents = radialMask(260)
        auraView.layer?.mask = auraMask
        effect.addSubview(auraView)

        // 封面
        artContainer.frame = NSRect(x: (W - 160) / 2, y: y(24, 160), width: 160, height: 160)
        artContainer.wantsLayer = true
        artContainer.layer?.shadowColor = NSColor.black.cgColor
        artContainer.layer?.shadowOpacity = 0.32
        artContainer.layer?.shadowRadius = 22
        artContainer.layer?.shadowOffset = CGSize(width: 0, height: -8)
        artView.frame = artContainer.bounds
        artView.autoresizingMask = [.width, .height]
        artView.imageScaling = .scaleProportionallyUpOrDown
        artView.wantsLayer = true
        artView.layer?.cornerRadius = 18
        artView.layer?.masksToBounds = true
        artView.layer?.borderWidth = 1
        artView.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
        artView.image = placeholderArt()
        artContainer.addSubview(artView)
        artContainer.addGestureRecognizer(NSClickGestureRecognizer(target: self, action: #selector(onPlayPause)))
        effect.addSubview(artContainer)

        // 标题
        titleLabel.frame = NSRect(x: 30, y: y(196, 26), width: W - 60, height: 26)
        titleLabel.font = .systemFont(ofSize: 20, weight: .semibold)
        titleLabel.alignment = .center
        titleLabel.lineBreakMode = .byTruncatingTail
        effect.addSubview(titleLabel)

        artistLabel.frame = NSRect(x: 30, y: y(224, 17), width: W - 60, height: 17)
        artistLabel.font = .systemFont(ofSize: 12.5)
        artistLabel.textColor = .secondaryLabelColor
        artistLabel.alignment = .center
        artistLabel.lineBreakMode = .byTruncatingTail
        effect.addSubview(artistLabel)

        stateDot.wantsLayer = true
        stateDot.layer?.cornerRadius = 3
        stateDot.frame = NSRect(x: 24, y: y(30, 6), width: 6, height: 6)
        effect.addSubview(stateDot)
        stateLabel.frame = NSRect(x: 36, y: y(26, 14), width: 90, height: 14)
        stateLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        stateLabel.textColor = .tertiaryLabelColor
        effect.addSubview(stateLabel)

        // 控制玻璃面板
        controlGlass = makeGlass(NSRect(x: 20, y: y(252, 148), width: 380, height: 148), radius: 26)
        effect.addSubview(controlGlass)
        let cc = glassContent(controlGlass)

        progress.frame = NSRect(x: 26, y: 118, width: 328, height: 18)
        progress.minValue = 0
        progress.maxValue = 1
        progress.isContinuous = false
        progress.target = self
        progress.action = #selector(onSeek)
        cc.addSubview(progress)

        leftTime.frame = NSRect(x: 26, y: 100, width: 60, height: 12)
        rightTime.frame = NSRect(x: 294, y: 100, width: 60, height: 12)
        for l in [leftTime, rightTime] {
            l.font = .monospacedDigitSystemFont(ofSize: 10, weight: .regular)
            l.textColor = .tertiaryLabelColor
            cc.addSubview(l)
        }
        rightTime.alignment = .right

        configureButton(prevButton, "backward.end.fill", 15, #selector(onPrev))
        prevButton.frame = NSRect(x: 104, y: 48, width: 34, height: 40)
        cc.addSubview(prevButton)

        playButton.baseColor = NSColor.white.withAlphaComponent(0.10)
        playButton.hoverColor = NSColor.white.withAlphaComponent(0.22)
        configureButton(playButton, "play.fill", 22, #selector(onPlayPause), weight: .medium)
        playButton.frame = NSRect(x: 163, y: 40, width: 54, height: 54)
        cc.addSubview(playButton)

        configureButton(nextButton, "forward.end.fill", 15, #selector(onNext))
        nextButton.frame = NSRect(x: 242, y: 48, width: 34, height: 40)
        cc.addSubview(nextButton)

        configureButton(stopButton, "stop.fill", 13, #selector(onStop))
        stopButton.frame = NSRect(x: 300, y: 48, width: 30, height: 40)
        cc.addSubview(stopButton)

        configureButton(muteButton, "speaker.wave.2.fill", 11, #selector(onMute))
        muteButton.frame = NSRect(x: 22, y: 22, width: 22, height: 18)
        cc.addSubview(muteButton)

        volumeSlider.frame = NSRect(x: 50, y: 21, width: 270, height: 20)
        volumeSlider.minValue = 0
        volumeSlider.maxValue = 100
        volumeSlider.isContinuous = true
        volumeSlider.target = self
        volumeSlider.action = #selector(onVolume)
        cc.addSubview(volumeSlider)

        volumeLabel.frame = NSRect(x: 326, y: 23, width: 30, height: 14)
        volumeLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .regular)
        volumeLabel.textColor = .tertiaryLabelColor
        volumeLabel.alignment = .right
        cc.addSubview(volumeLabel)

        // 歌词玻璃面板
        lyricsGlass = makeGlass(NSRect(x: 20, y: y(412, 190), width: 380, height: 190), radius: 26)
        effect.addSubview(lyricsGlass)
        let lc = glassContent(lyricsGlass)
        let lw: CGFloat = 348
        let tv = LyricsTextView(frame: NSRect(x: 0, y: 0, width: lw, height: 178))
        tv.isEditable = false
        tv.isSelectable = false
        tv.drawsBackground = false
        tv.textContainerInset = NSSize(width: 0, height: 14)
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainer?.widthTracksTextView = true
        tv.textContainer?.containerSize = NSSize(width: lw, height: .greatestFiniteMagnitude)
        tv.minSize = NSSize(width: lw, height: 0)
        tv.maxSize = NSSize(width: lw, height: .greatestFiniteMagnitude)
        tv.isVerticallyResizable = true
        tv.isHorizontallyResizable = false
        tv.autoresizingMask = [.width]
        tv.onLine = { [weak self] idx in self?.seekToLyric(idx) }
        lyricsText = tv

        let scroll = NSScrollView(frame: NSRect(x: 16, y: 6, width: lw, height: 178))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.hasHorizontalScroller = false
        scroll.autohidesScrollers = true
        scroll.documentView = tv
        lyricsScroll = scroll
        lc.addSubview(scroll)

        // 底部：一条简洁的玻璃图标栏
        let barH: CGFloat = 44
        let bar = NSVisualEffectView(frame: NSRect(x: 14, y: 8, width: W - 28, height: barH))
        bar.material = .popover
        bar.blendingMode = .withinWindow
        bar.state = .active
        bar.wantsLayer = true
        bar.layer?.cornerRadius = 22
        bar.layer?.masksToBounds = true
        effect.addSubview(bar)

        let items: [(String, String, Selector)] = [
            ("folder", "打开文件夹", #selector(onFolder)),
            ("list.bullet", "播放列表", #selector(onQueue)),
            ("arrow.clockwise", "重启服务", #selector(onRestart)),
            ("text.alignleft", "沉浸歌词", #selector(onToggleImmersive)),
            ("rectangle.on.rectangle", "网页舞台", #selector(onStage)),
            ("pin", "窗口置顶", #selector(onPin)),
            ("wifi.slash", "断开 / 连接", #selector(onConnectToggle)),
            ("power", "退出", #selector(onQuit)),
        ]
        let n = CGFloat(items.count)
        let usable = W - 28 - 16 - 112 - n * 26
        let gap = max(4, usable / (n - 1))
        for (i, item) in items.enumerated() {
            let b = HoverButton()
            b.image = NSImage(systemSymbolName: item.0, accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 13, weight: .regular))
            b.baseColor = .clear
            b.hoverColor = NSColor.white.withAlphaComponent(0.14)
            b.contentTintColor = NSColor.labelColor.withAlphaComponent(0.72)
            b.fastTip = item.1
            b.target = self
            b.action = item.2
            b.frame = NSRect(x: 8 + CGFloat(i) * (26 + gap), y: 9, width: 26, height: 26)
            bar.addSubview(b)
            if i == 1 { queueAnchor = b }
            if item.1 == "窗口置顶" { pinButton = b }
            if item.2 == #selector(onConnectToggle) { connectButton = b }
        }
        let pct = NSTextField(labelWithString: "\(Int(round((UserDefaults.standard.double(forKey: "font.main") > 0 ? UserDefaults.standard.double(forKey: "font.main") : 1.0) * 100)))%")
        pct.font = .monospacedDigitSystemFont(ofSize: 9, weight: .regular)
        pct.textColor = NSColor.labelColor.withAlphaComponent(0.45)
        pct.alignment = .right
        pct.frame = NSRect(x: bar.bounds.width - 90, y: 15, width: 30, height: 14)
        bar.addSubview(pct)
        fontLabel = pct
        let minus = NSButton(title: "A−", target: self, action: #selector(onFontDown))
        minus.isBordered = false
        minus.font = .systemFont(ofSize: 12, weight: .medium)
        minus.contentTintColor = NSColor.labelColor.withAlphaComponent(0.75)
        minus.frame = NSRect(x: bar.bounds.width - 56, y: 11, width: 24, height: 20)
        bar.addSubview(minus)
        let plus = NSButton(title: "A+", target: self, action: #selector(onFontUp))
        plus.isBordered = false
        plus.font = .systemFont(ofSize: 12, weight: .medium)
        plus.contentTintColor = NSColor.labelColor.withAlphaComponent(0.75)
        plus.frame = NSRect(x: bar.bounds.width - 28, y: 11, width: 24, height: 20)
        bar.addSubview(plus)

        // 空态卡片
        emptyCard = makeGlass(NSRect(x: 40, y: y(120, 380), width: 340, height: 380), radius: 30)
        effect.addSubview(emptyCard)
        emptyContent = glassContent(emptyCard)
        buildEmptyState()
        emptyCard.isHidden = true

        // 沉浸歌词
        immersive = ImmersiveView(frame: effect.bounds)
        immersive.autoresizingMask = [.width, .height]
        immersive.alphaValue = 0
        immersive.isHidden = true
        immersive.onPlayPause = { [weak self] in self?.onPlayPause() }
        immersive.onPrev = { [weak self] in self?.onPrev() }
        immersive.onNext = { [weak self] in self?.onNext() }
        immersive.onExit = { [weak self] in self?.setImmersive(false) }
        immersive.onSeekAction = { v in Player.shared.send("seek", v) }
        effect.addSubview(immersive)
    }

    private func configureButton(_ b: HoverButton, _ symbol: String, _ size: CGFloat,
                                 _ action: Selector, weight: NSFont.Weight = .regular) {
        b.image = symbolImage(symbol, size, weight)
        b.target = self
        b.action = action
    }

    private func buildEmptyState() {
        let w = emptyContent.bounds.width
        let icon = NSImageView(frame: NSRect(x: (w - 56) / 2, y: 250, width: 56, height: 56))
        icon.image = symbolImage("airplayaudio", 40)
        icon.contentTintColor = .secondaryLabelColor
        emptyContent.addSubview(icon)

        let t = NSTextField(labelWithString: "等待投播")
        t.font = .systemFont(ofSize: 21, weight: .semibold)
        t.alignment = .center
        t.frame = NSRect(x: 20, y: 206, width: w - 40, height: 28)
        emptyContent.addSubview(t)

        let s = NSTextField(labelWithString: "在华为音乐里点「更多」→「多屏互动」")
        s.font = .systemFont(ofSize: 12.5)
        s.textColor = .secondaryLabelColor
        s.alignment = .center
        s.frame = NSRect(x: 20, y: 178, width: w - 40, height: 18)
        emptyContent.addSubview(s)

        let steps = ["① 手机和 Mac 连同一个 Wi-Fi", "② 选择「TuneLink」"]
        var yy: CGFloat = 120
        for line in steps {
            let l = NSTextField(labelWithString: line)
            l.font = .systemFont(ofSize: 12)
            l.textColor = .tertiaryLabelColor
            l.alignment = .center
            l.frame = NSRect(x: 20, y: yy, width: w - 40, height: 17)
            emptyContent.addSubview(l)
            yy -= 22
        }
    }

    private func makeGlass(_ frame: NSRect, radius: CGFloat, tint: NSColor? = nil) -> NSView {
        if let cls = NSClassFromString("NSGlassEffectView") as? NSView.Type {
            let v = cls.init(frame: frame)
            v.setValue(radius, forKey: "cornerRadius")
            v.setValue(true, forKey: "clipsToBounds")
            if let tint { v.setValue(tint, forKey: "tintColor") }
            let content = NSView(frame: NSRect(origin: .zero, size: frame.size))
            content.autoresizingMask = [.width, .height]
            v.setValue(content, forKey: "contentView")
            return v
        }
        let v = NSVisualEffectView(frame: frame)
        v.material = .hudWindow
        v.blendingMode = .withinWindow
        v.state = .active
        v.wantsLayer = true
        v.layer?.cornerRadius = radius
        v.layer?.masksToBounds = true
        return v
    }

    private func glassContent(_ v: NSView) -> NSView {
        (v.value(forKey: "contentView") as? NSView) ?? v
    }

    private func symbolImage(_ name: String, _ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSImage? {
        let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(cfg)
    }

    private func linkButton(_ title: String, _ action: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: action)
        b.bezelStyle = .inline
        b.isBordered = false
        b.font = .systemFont(ofSize: 11)
        b.contentTintColor = .linkColor
        return b
    }

    private func addLink(_ parent: NSView, _ title: String, _ action: Selector, x: CGFloat, y: CGFloat) {
        let b = linkButton(title, action)
        b.frame = NSRect(x: x, y: y, width: 78, height: 16)
        parent.addSubview(b)
    }

    private func placeholderArt() -> NSImage {
        let img = NSImage(size: NSSize(width: 160, height: 160))
        img.lockFocus()
        NSColor(calibratedWhite: 0.5, alpha: 0.10).setFill()
        NSRect(x: 0, y: 0, width: 160, height: 160).fill()
        if let note = symbolImage("music.note", 44) {
            let tint = NSImage(size: note.size)
            tint.lockFocus()
            note.draw(at: .zero, from: .zero, operation: .sourceOver, fraction: 1)
            NSColor.tertiaryLabelColor.set()
            NSRect(origin: .zero, size: note.size).fill(using: .sourceAtop)
            tint.unlockFocus()
            tint.draw(in: NSRect(x: (160 - note.size.width) / 2,
                                 y: (160 - note.size.height) / 2,
                                 width: note.size.width, height: note.size.height))
        }
        img.unlockFocus()
        return img
    }

    // MARK: 刷新

    private func updateConnectButton() {
        guard let b = connectButton else { return }
        let on = Player.shared.snap.connected
        let cfg = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        b.image = NSImage(systemSymbolName: on ? "wifi.slash" : "wifi", accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg)
        b.contentTintColor = on ? NSColor.labelColor.withAlphaComponent(0.72) : NSColor.systemOrange
        b.fastTip = on ? "断开连接" : "重新连接"
        b.toolTip = b.fastTip
        b.needsDisplay = true
    }

    private func refresh() {
        updateConnectButton()
        let p = Player.shared
        let s = p.snap
        let empty = s.title.isEmpty

        artContainer.isHidden = empty
        titleLabel.isHidden = empty
        artistLabel.isHidden = empty
        controlGlass.isHidden = empty
        lyricsGlass.isHidden = empty
        emptyCard.isHidden = !empty
        auraView.isHidden = empty

        titleLabel.stringValue = s.title
        
        artistLabel.stringValue = !s.connected
            ? "手机已断开，可以继续用手机扬声器播放"
            : s.artist.isEmpty
            ? (s.online ? "" : "后台服务没有响应")
            : (s.album.isEmpty ? s.artist : s.artist + "  ·  " + s.album)
        stateLabel.stringValue = stateText(s.state, s.online, s.connected)
        stateDot.layer?.backgroundColor = dotColor(s).cgColor

        if !progress.isDragging {
            progress.maxValue = s.duration > 0 ? s.duration : 1
            progress.doubleValue = s.position
            leftTime.stringValue = fmtTime(s.position)
            rightTime.stringValue = s.duration > 0 ? fmtTime(s.duration) : "--:--"
        }

        if !volumeSlider.isDragging { volumeSlider.doubleValue = Double(s.volume) }
        volumeLabel.stringValue = "\(Int(volumeSlider.doubleValue))"
        muteButton.image = symbolImage(s.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", 11)
        playButton.image = symbolImage(s.state == "PLAYING" ? "pause.fill" : "play.fill", 22, .medium)
        prevButton.isEnabled = s.canPrev
        prevButton.alphaValue = s.canPrev ? 1 : 0.35
        nextButton.isEnabled = s.canNext
        nextButton.alphaValue = s.canNext ? 1 : 0.35

        if s.state == "PLAYING" { startAura() } else { stopAura() }

        loadArt(s.art.isEmpty ? p.artFallback : s.art)
        renderLyrics(position: s.position)

        refreshWidgets()

        immersive?.charTimes = p.charTimes
        if immersiveOn, immersive != nil {
            let line = p.currentLine(at: s.position)
            immersive.update(title: s.title,
                             artist: s.artist.isEmpty ? (s.album.isEmpty ? "" : s.album) : (s.album.isEmpty ? s.artist : s.artist + "  ·  " + s.album),
                             lyrics: p.lyrics, line: line,
                             position: s.position, duration: s.duration,
                             playing: s.state == "PLAYING", lyricInfo: p.lyricInfo)
            immersive.accent = themeColor
        }
    }

    private func stateText(_ state: String, _ online: Bool, _ connected: Bool) -> String {
        if online && !connected { return "已断开" }
        switch state {
        case "PLAYING": return "正在播放"
        case "PAUSED_PLAYBACK": return "已暂停"
        case "TRANSITIONING": return "切换中"
        default: return online ? "待机" : "未连接"
        }
    }

    private func dotColor(_ s: Snapshot) -> NSColor {
        switch s.state {
        case "PLAYING": return .systemGreen
        case "PAUSED_PLAYBACK": return .systemOrange
        default: return s.online ? .tertiaryLabelColor : .systemRed
        }
    }

    private func stopAura() {
        auraView.layer?.removeAnimation(forKey: "pulse")
        auraView.alphaValue = auraView.image == nil ? 0 : 0.22
    }

    private func startAura() {
        guard auraView.image != nil else { return }
        guard auraView.layer?.animation(forKey: "pulse") == nil else { return }
        auraView.alphaValue = 0.55
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = 0.40
        a.toValue = 0.62
        a.duration = 3.2
        a.autoreverses = true
        a.repeatCount = .infinity
        auraView.layer?.add(a, forKey: "pulse")
    }

    private func radialMask(_ size: CGFloat) -> NSImage {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: Int(size), height: Int(size),
                                  bitsPerComponent: 8, bytesPerRow: 0,
                                  space: colorSpace,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return NSImage(size: NSSize(width: size, height: size))
        }
        let center = CGPoint(x: size / 2, y: size / 2)
        let colors = [CGColor(colorSpace: colorSpace, components: [1, 1, 1, 1])!,
                      CGColor(colorSpace: colorSpace, components: [1, 1, 1, 1])!,
                      CGColor(colorSpace: colorSpace, components: [1, 1, 1, 0])!]
        let locations: [CGFloat] = [0.0, 0.55, 0.92]
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: locations) {
            ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: size / 2, options: [])
        }
        guard let cg = ctx.makeImage() else { return NSImage(size: NSSize(width: size, height: size)) }
        return NSImage(cgImage: cg, size: NSSize(width: size, height: size))
    }

    private func loadArt(_ url: String) {
        guard url != lastArt else { return }
        lastArt = url
        if url.isEmpty {
            artView.image = placeholderArt()
            bgImage.image = nil
            auraView.image = nil
            auraView.alphaValue = 0
            return
        }
        guard let u = URL(string: url) else { return }
        URLSession.shared.dataTask(with: u) { [weak self] data, _, _ in
            guard let self else { return }
            guard let data, let img = NSImage(data: data) else {
                DispatchQueue.main.async { self.retryArt(after: url) }
                return
            }
            DispatchQueue.global(qos: .userInitiated).async {
                let blurred = self.blurred(img)
                let color = self.averageColor(img) ?? .systemBlue
                DispatchQueue.main.async {
                    self.rawCover = img
                    self.artView.image = img
                    self.bgImage.image = blurred
                    self.auraView.image = blurred
                    self.auraView.alphaValue = 0.55
                    self.themeColor = color
                    self.immersive?.coverBackground = self.blurred(img, radius: 140)
                    if Player.shared.snap.state == "PLAYING" { self.startAura() }
                }
            }
        }.resume()
    }

    private func retryArt(after url: String) {
        lastArt = ""
        let fallback = Player.shared.artFallback
        if !fallback.isEmpty && fallback != url {
            loadArt(fallback)
        } else {
            artView.image = placeholderArt()
            bgImage.image = nil
            auraView.image = nil
            auraView.alphaValue = 0
        }
    }

    private func averageColor(_ image: NSImage) -> NSColor? {
        guard let tiff = image.tiffRepresentation, let ci = CIImage(data: tiff) else { return nil }
        guard let f = CIFilter(name: "CIAreaAverage") else { return nil }
        f.setValue(ci, forKey: kCIInputImageKey)
        f.setValue(CIVector(cgRect: ci.extent), forKey: kCIInputExtentKey)
        guard let out = f.outputImage else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        CIContext().render(out, toBitmap: &px, rowBytes: 4,
                           bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                           format: .RGBA8, colorSpace: CGColorSpaceCreateDeviceRGB())
        return NSColor(red: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255,
                       blue: CGFloat(px[2]) / 255, alpha: 1)
    }

    private func blurred(_ image: NSImage, radius: CGFloat = 40) -> NSImage? {
        guard let tiff = image.tiffRepresentation, let ci = CIImage(data: tiff) else { return nil }
        guard let f = CIFilter(name: "CIGaussianBlur") else { return nil }
        f.setValue(ci.clampedToExtent(), forKey: kCIInputImageKey)
        f.setValue(radius, forKey: kCIInputRadiusKey)
        guard let out = f.outputImage, let cg = CIContext().createCGImage(out, from: ci.extent) else { return nil }
        return NSImage(cgImage: cg, size: image.size)
    }

    // MARK: 歌词

    private func renderLyrics(position: Double) {
        let p = Player.shared
        if p.lyrics.isEmpty {
            let key = "info:" + p.lyricInfo
            if renderedKey != key {
                renderedKey = key
                lyricsText.string = p.lyricInfo
                lyricsText.alignment = .center
                lyricsText.textColor = .tertiaryLabelColor
                lyricsText.font = .systemFont(ofSize: 12.5)
                lyricsText.lineRanges = []
                currentLine = -1
            }
            return
        }
        let cur = p.currentLine(at: position)
        let key = "\(cur)|\(p.lyrics.count)"
        if key == renderedKey { return }
        renderedKey = key

        let attr = NSMutableAttributedString()
        var ranges: [NSRange] = []
        for (i, line) in p.lyrics.enumerated() {
            let isCur = i == cur
            let sc = max(0.75, min(1.6, CGFloat(UserDefaults.standard.double(forKey: "font.main") > 0 ? UserDefaults.standard.double(forKey: "font.main") : 1.0)))
            let font = NSFont.systemFont(ofSize: (isCur ? 15 : 13) * sc, weight: isCur ? .semibold : .regular)
            let color: NSColor = isCur ? .labelColor : NSColor.secondaryLabelColor.withAlphaComponent(0.60)
            let para = NSMutableParagraphStyle()
            para.alignment = .center
            para.lineSpacing = 7
            let a = NSAttributedString(string: line.text + "\n", attributes: [
                .font: font, .foregroundColor: color, .paragraphStyle: para,
            ])
            ranges.append(NSRange(location: attr.length, length: a.length))
            attr.append(a)
        }
        lyricsText.textStorage?.setAttributedString(attr)
        lyricsText.lineRanges = ranges
        lineRanges = ranges
        currentLine = cur
        if cur >= 0 && cur < ranges.count { scrollToLine(ranges[cur]) }
    }

    private func scrollToLine(_ range: NSRange) {
        guard let lm = lyricsText.layoutManager, let tc = lyricsText.textContainer else { return }
        lm.ensureLayout(for: tc)
        let glyph = lm.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
        var rect = lm.boundingRect(forGlyphRange: glyph, in: tc)
        rect.origin.y += lyricsText.textContainerInset.height
        let clip = lyricsScroll.contentView
        let used = lm.usedRect(for: tc).height + lyricsText.textContainerInset.height * 2
        let maxY = max(0, used - clip.bounds.height)
        let target = max(0, min(rect.midY - clip.bounds.height / 2, maxY))
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.32
            clip.animator().setBoundsOrigin(NSPoint(x: 0, y: target))
        }
    }

    private func seekToLyric(_ idx: Int) {
        let p = Player.shared
        guard idx >= 0 && idx < p.lyrics.count else { return }
        p.send("seek", p.lyrics[idx].time)
    }

    // MARK: 交互

    private func handleKey(_ e: NSEvent) -> NSEvent? {
        switch e.keyCode {
        case 49: onPlayPause(); return nil
        case 123: onPrev(); return nil
        case 124: onNext(); return nil
        case 53:
            if immersiveOn { setImmersive(false) } else { onStop() }
            return nil
        default:
            let ch = e.charactersIgnoringModifiers?.lowercased()
            if ch == "m" { onMute(); return nil }
            if ch == "i" { onToggleImmersive(); return nil }
            if ch == "l" { if immersiveOn { immersive.cycleStyle() }; return nil }
            if ch == "]" { if immersiveOn { immersive.adjustFont(0.1) }; return nil }
            if ch == "[" { if immersiveOn { immersive.adjustFont(-0.1) }; return nil }
            return e
        }
    }

    @objc func onPlayPause() { Player.shared.send(Player.shared.snap.state == "PLAYING" ? "pause" : "play") }
    @objc func onStop() { Player.shared.send("stop") }
    @objc func onPrev() { Player.shared.send("prev") }
    @objc func onNext() { Player.shared.send("next") }
    @objc func onSeek() { Player.shared.send("seek", progress.doubleValue) }
    @objc func onVolume() {
        volumeLabel.stringValue = "\(Int(volumeSlider.doubleValue))"
        Player.shared.send("volume", Int(volumeSlider.doubleValue))
    }
    @objc func onMute() { Player.shared.send("mute") }
    @objc func onFolder() {
        NSWorkspace.shared.open(URL(fileURLWithPath: NSHomeDirectory() + "/Library/Logs"))
    }
    @objc func onRestart() {
        RendererLauncher.shared.restart()
    }
    @objc func onQuit() { NSApp.terminate(nil) }

    @objc func onConnectToggle() {
        let connected = Player.shared.snap.connected
        Player.shared.send(connected ? "disconnect" : "reconnect")
    }

    @objc func onToggleImmersive() {
        if immersiveOn { setImmersive(false); return }
        immersive.setWeb(false)
        setImmersive(true)
    }

    @objc func onFontDown() {
        let v = UserDefaults.standard.double(forKey: "font.main")
        let s2 = max(0.75, (v > 0 ? v : 1.0) - 0.1)
        UserDefaults.standard.set(s2, forKey: "font.main")
        immersive?.setFontScale(CGFloat(s2))
        fontLabel?.stringValue = "\(Int(round(s2 * 100)))%"
        renderedKey = ""
        renderLyrics(position: Player.shared.snap.position)
    }

    @objc func onFontUp() {
        let v = UserDefaults.standard.double(forKey: "font.main")
        let s2 = min(1.6, (v > 0 ? v : 1.0) + 0.1)
        UserDefaults.standard.set(s2, forKey: "font.main")
        immersive?.setFontScale(CGFloat(s2))
        fontLabel?.stringValue = "\(Int(round(s2 * 100)))%"
    }

    @objc func onPin() {
        pinned.toggle()
        window.level = pinned ? .floating : .normal
        pinButton?.contentTintColor = pinned ? NSColor.controlAccentColor : NSColor.labelColor.withAlphaComponent(0.72)
    }

    @objc func onWidgets() {
        let menu = NSMenu()
        let names = ["小尺寸", "中尺寸", "大尺寸"]
        for (i, n) in names.enumerated() {
            let item = NSMenuItem(title: n, action: #selector(toggleWidget(_:)), keyEquivalent: "")
            item.tag = i
            item.target = self
            item.state = widgets[i] != nil ? .on : .off
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc private func toggleWidget(_ sender: NSMenuItem) { toggleWidgetAt(sender.tag) }

    func toggleWidgetAt(_ i: Int) {
        if let w = widgets[i] {
            w.orderOut(nil)
            widgets[i] = nil
        } else {
            let w = DesktopWidget(kind: DesktopWidget.Kind(rawValue: i) ?? .small)
            let vf = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let off = CGFloat(i) * 28
            w.setFrameOrigin(NSPoint(x: vf.maxX - w.frame.width - 24 - off,
                                     y: vf.maxY - w.frame.height - 24 - off))
            w.orderFrontRegardless()
            widgets[i] = w
            refreshWidgets()
        }
    }

    func openAllWidgets() { for i in 0..<3 { if widgets[i] == nil { toggleWidgetAt(i) } } }

    private func refreshWidgets() {
        guard !widgets.isEmpty else { return }
        let p = Player.shared
        let line = p.currentLine(at: p.snap.position)
        for w in widgets.values {
            w.update(p.snap, lyrics: p.lyrics, line: line, cover: artView.image)
        }
    }

    @objc func onStage() {
        if immersiveOn { setImmersive(false); return }
        immersive.setWeb(true)
        setImmersive(true)
    }

    func setImmersiveStyle(_ index: Int) { immersive?.setStyle(index) }
    func setImmersiveWeb(_ on: Bool) { immersive?.setWeb(on) }
    func setImmersiveWebMode(_ i: Int) { immersive?.setWebMode(i) }

    func setImmersive(_ on: Bool) {
        guard immersive != nil, on != immersiveOn else { return }
        immersiveOn = on
        if on {
            immersive.coverBackground = rawCover.flatMap { blurred($0, radius: 140) } ?? bgImage.image
            immersive.isHidden = false
            immersive.resetChrome()
            immersive.alphaValue = 0
            refresh()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.28
                immersive.animator().alphaValue = 1
            }
        } else {
            immersive.resetChrome()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.24
                immersive.animator().alphaValue = 0
            } completionHandler: {
                self.immersive.isHidden = true
            }
        }
    }

    @objc func onQueue() {
        guard let button = queueAnchor else { return }
        if let pop = queuePopover, pop.isShown { pop.close(); return }
        let pop = NSPopover()
        pop.behavior = .transient
        let vc = NSViewController()
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 300, height: 260))
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        let tv = NSTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 260))
        tv.isEditable = false
        tv.drawsBackground = false
        tv.font = .systemFont(ofSize: 12.5)
        tv.textContainerInset = NSSize(width: 12, height: 12)
        scroll.documentView = tv
        vc.view = scroll
        pop.contentViewController = vc
        Player.shared.fetchQueue { text in tv.string = text }
        pop.show(relativeTo: button.bounds, of: button, preferredEdge: .maxY)
        queuePopover = pop
    }
}


// MARK: - 沉浸歌词

final class ImmersiveView: NSView, WKScriptMessageHandler {
    enum LyricStyle: Int { case flow = 0, stairs = 1, mirror = 2 }
    var accent: NSColor = NSColor.systemBlue {
        didSet { if accent != oldValue { rebuildBlobs() } }
    }
    var onPlayPause: (() -> Void)?
    var onPrev: (() -> Void)?
    var onNext: (() -> Void)?
    var onExit: (() -> Void)?

    private var blobs: [CALayer] = []
    private let vignette = CAGradientLayer()
    private let titleLabel = NSTextField(labelWithString: "")
    private let artistLabel = NSTextField(labelWithString: "")
    private let prevLabel = NSTextField(labelWithString: "")
    private let nextLabel = NSTextField(labelWithString: "")
    private let farPrevLabel = NSTextField(labelWithString: "")
    private let farNextLabel = NSTextField(labelWithString: "")
    private let far2PrevLabel = NSTextField(labelWithString: "")
    private let far3PrevLabel = NSTextField(labelWithString: "")
    private let far2NextLabel = NSTextField(labelWithString: "")
    private let far3NextLabel = NSTextField(labelWithString: "")
    private let far4PrevLabel = NSTextField(labelWithString: "")
    private let far4NextLabel = NSTextField(labelWithString: "")
    private let mirrorLabel = NSTextField(labelWithString: "")
    private let styleButton = NSButton()
    private var style: LyricStyle = .flow
    private let curWrap = NSView()
    private let curDim = NSTextField(labelWithString: "")
    private let curBright = NSTextField(labelWithString: "")
    private let curMask = CALayer()
    private var glowLayer: CALayer?
    private var particles: [CALayer] = []
    private let curChars = CALayer()
    private let mirrorChars = CALayer()
    private let sweep = CAGradientLayer()
    private let scrim = CAGradientLayer()
    private let webButton = NSButton()
    private var webView: WKWebView?
    private var webOn = false
    private var stageLines: [String] = []
    private var stageIndex = -1
    private var stageProgress: CGFloat = 0
    private var stageAccent = "#6aa8ff"
    private var stagePlaying = false
    private var stageTimes: [Double] = []
    private var stagePos: Double = 0
    private var webMode = 0
    private var fontScale: CGFloat = {
        let v = UserDefaults.standard.double(forKey: "font.native")
        return v > 0 ? CGFloat(v) : 1.0
    }()
    private var webScale: CGFloat = {
        let v = UserDefaults.standard.double(forKey: "font.web")
        return v > 0 ? CGFloat(v) : 1.0
    }()
    private var modeButtons: [NSButton] = []
    private var fontMinus: NSButton?
    private var fontPlus: NSButton?
    var coverBackground: NSImage? {
        didSet {
            guard let img = coverBackground else { return }
            let out = NSImage(size: img.size)
            out.lockFocus()
            NSColor.black.setFill()
            NSRect(origin: .zero, size: img.size).fill()
            img.draw(in: NSRect(origin: .zero, size: img.size))
            out.unlockFocus()
            guard let cg = out.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
            layer?.contents = cg
            layer?.contentsGravity = .resizeAspectFill
        }
    }
    private var charLayers: [CATextLayer] = []
    private var mirrorCharLayers: [CATextLayer] = []
    private var currentText = ""
    private var currentStyleFont: CGFloat = 27
    private let progress = TrackSlider()
    private let timeLabel = NSTextField(labelWithString: "")
    private let playBtn = HoverButton()
    private let prevBtn = HoverButton()
    private let nextBtn = HoverButton()
    private let exitBtn = HoverButton()
    private var bars: [CALayer] = []
    private var lastLine = -1
    private var lastKey = ""
    private var isPlaying = false
    private var tick: Timer?
    private var idleTimer: Timer?
    private var chromeHidden = false
    private let chromeScrim = CAGradientLayer()
    private var trackArea: NSTrackingArea?
    private var posBase: Double = 0
    private var posAt: TimeInterval = 0
    private var playingNow = false
    private var lineStart: Double = 0
    private var lineEnd: Double = 1
    private var currentLineIndex = -1
    var charTimes: [[[Double]]] = []
    private var dragging = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        build()
    }
    required init?(coder: NSCoder) { fatalError() }

    private func build() {
        layer?.backgroundColor = NSColor(calibratedWhite: 0.03, alpha: 1).cgColor
        layer?.isOpaque = true

        chromeScrim.colors = [NSColor.black.withAlphaComponent(0).cgColor,
                              NSColor.black.withAlphaComponent(0.55).cgColor]
        chromeScrim.startPoint = CGPoint(x: 0.5, y: 1)
        chromeScrim.endPoint = CGPoint(x: 0.5, y: 0)
        chromeScrim.opacity = 0
        layer?.addSublayer(chromeScrim)

        vignette.colors = [NSColor.black.withAlphaComponent(0.55).cgColor,
                           NSColor.clear.cgColor,
                           NSColor.black.withAlphaComponent(0.55).cgColor]
        vignette.locations = [0, 0.5, 1]
        layer?.addSublayer(vignette)

        for _ in 0..<2 {
            let b = CALayer()
            b.opacity = 0.0
            layer?.addSublayer(b)
            blobs.append(b)
        }

        titleLabel.font = .systemFont(ofSize: 13, weight: .medium)
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.65)
        titleLabel.alignment = .center
        titleLabel.lineBreakMode = .byTruncatingTail
        addSubview(titleLabel)

        artistLabel.font = .systemFont(ofSize: 11)
        artistLabel.textColor = NSColor.white.withAlphaComponent(0.38)
        artistLabel.alignment = .center
        addSubview(artistLabel)

        for l in [prevLabel, nextLabel, farPrevLabel, farNextLabel, far2PrevLabel, far3PrevLabel, far2NextLabel, far3NextLabel, far4PrevLabel, far4NextLabel] {
            l.font = .systemFont(ofSize: 14)
            l.textColor = NSColor.white.withAlphaComponent(0.32)
            l.alignment = .center
            l.lineBreakMode = .byTruncatingTail
            l.maximumNumberOfLines = 1
            l.wantsLayer = true
            addSubview(l)
        }
        farPrevLabel.font = .systemFont(ofSize: 12)
        farNextLabel.font = .systemFont(ofSize: 12)
        farPrevLabel.alphaValue = 0.12
        farNextLabel.alphaValue = 0.12
        for l in [far2PrevLabel, far2NextLabel] { l.font = .systemFont(ofSize: 11) ; l.alphaValue = 0.07 }
        for l in [far3PrevLabel, far3NextLabel] { l.font = .systemFont(ofSize: 10) ; l.alphaValue = 0.04 }
        for l in [far4PrevLabel, far4NextLabel] { l.font = .systemFont(ofSize: 11) ; l.alphaValue = 0.05 }

        mirrorLabel.font = .systemFont(ofSize: 27, weight: .semibold)
        mirrorLabel.textColor = NSColor.white.withAlphaComponent(0.5)
        mirrorLabel.alignment = .center
        mirrorLabel.lineBreakMode = .byTruncatingTail
        mirrorLabel.maximumNumberOfLines = 1
        mirrorLabel.wantsLayer = true
        mirrorLabel.layer?.setAffineTransform(CGAffineTransform(scaleX: 1, y: -1))
        let grad = CAGradientLayer()
        grad.colors = [NSColor.white.cgColor, NSColor.clear.cgColor]
        grad.locations = [0, 1]
        mirrorLabel.layer?.mask = grad
        mirrorLabel.isHidden = true
        addSubview(mirrorLabel)

        scrim.colors = [NSColor.black.withAlphaComponent(0.12).cgColor,
                        NSColor.black.withAlphaComponent(0.34).cgColor,
                        NSColor.black.withAlphaComponent(0.55).cgColor]
        scrim.locations = [0, 0.55, 1]
        layer?.addSublayer(scrim)

        for (i, name) in ["流光", "云阶", "群唱", "绘光", "星尘"].enumerated() {
            let b = NSButton(title: name, target: self, action: #selector(modeTapped(_:)))
            b.tag = i
            b.isBordered = false
            b.font = .systemFont(ofSize: 11)
            b.contentTintColor = NSColor.white.withAlphaComponent(0.35)
            b.isHidden = true
            addSubview(b)
            modeButtons.append(b)
        }
        let minus = NSButton(title: "A−", target: self, action: #selector(fontDown))
        fontMinus = minus
        minus.isBordered = false
        minus.font = .systemFont(ofSize: 11, weight: .medium)
        minus.contentTintColor = NSColor.white.withAlphaComponent(0.55)
        addSubview(minus)
        let plus = NSButton(title: "A+", target: self, action: #selector(fontUp))
        fontPlus = plus
        plus.isBordered = false
        plus.font = .systemFont(ofSize: 11, weight: .medium)
        plus.contentTintColor = NSColor.white.withAlphaComponent(0.55)
        addSubview(plus)
        webButton.isHidden = true
        webButton.title = "网页"
        webButton.isBordered = false
        webButton.font = .systemFont(ofSize: 11)
        webButton.contentTintColor = NSColor.white.withAlphaComponent(0.5)
        webButton.target = self
        webButton.action = #selector(toggleWeb)
        addSubview(webButton)

        styleButton.isHidden = true
        styleButton.title = "流光"
        styleButton.isBordered = false
        styleButton.font = .systemFont(ofSize: 11)
        styleButton.contentTintColor = NSColor.white.withAlphaComponent(0.5)
        styleButton.target = self
        styleButton.action = #selector(cycleStyle)
        addSubview(styleButton)

        for l in [curDim, curBright] {
            l.font = .systemFont(ofSize: 27, weight: .semibold)
            l.alignment = .center
            l.lineBreakMode = .byWordWrapping
            l.maximumNumberOfLines = 2
            l.wantsLayer = true
        }
        curDim.textColor = NSColor.white.withAlphaComponent(0.26)
        curBright.textColor = .white
        curMask.backgroundColor = NSColor.white.cgColor
        curBright.layer?.mask = curMask
        curWrap.wantsLayer = true
        curWrap.addSubview(curDim)
        curWrap.addSubview(curBright)
        curDim.isHidden = false
        curBright.isHidden = false
        curChars.isHidden = true
        addSubview(curWrap)

        curChars.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer?.addSublayer(curChars)
        mirrorChars.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        mirrorChars.isHidden = true
        layer?.addSublayer(mirrorChars)
        let mg = CAGradientLayer()
        mg.colors = [NSColor.white.cgColor, NSColor.clear.cgColor]
        mg.locations = [0, 1]
        mirrorChars.mask = mg

        sweep.isHidden = true

        // 漂浮粒子
        for _ in 0..<8 {
            let p = CALayer()
            let r = CGFloat.random(in: 1.2...3.4)
            p.frame = CGRect(x: CGFloat.random(in: 10...410),
                             y: CGFloat.random(in: 80...620), width: r, height: r)
            p.cornerRadius = r / 2
            p.backgroundColor = NSColor.white.withAlphaComponent(CGFloat.random(in: 0.08...0.32)).cgColor
            layer?.addSublayer(p)
            particles.append(p)
            let drift = CAKeyframeAnimation(keyPath: "position")
            let start = p.position
            drift.values = [NSValue(point: start),
                            NSValue(point: CGPoint(x: start.x + CGFloat.random(in: -36...36),
                                                   y: start.y + CGFloat.random(in: -46...46))),
                            NSValue(point: CGPoint(x: start.x + CGFloat.random(in: -36...36),
                                                   y: start.y + CGFloat.random(in: -46...46))),
                            NSValue(point: start)]
            drift.duration = Double.random(in: 14...28)
            drift.repeatCount = .infinity
            drift.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            _ = drift
        }

        let glow = CALayer()
        glow.opacity = 0
        layer?.addSublayer(glow)
        glowLayer = glow

        progress.minValue = 0
        progress.maxValue = 1
        progress.isContinuous = false
        progress.trackFillColor = NSColor.white.withAlphaComponent(0.92)
        progress.target = self
        progress.action = #selector(onSeek)
        addSubview(progress)

        timeLabel.font = .monospacedDigitSystemFont(ofSize: 10, weight: .regular)
        timeLabel.textColor = NSColor.white.withAlphaComponent(0.35)
        timeLabel.alignment = .center
        addSubview(timeLabel)

        configure(prevBtn, "backward.end.fill", 15, #selector(onPrevTap))
        configure(playBtn, "play.fill", 20, #selector(onPlayTap), weight: .medium)
        configure(nextBtn, "forward.end.fill", 15, #selector(onNextTap))
        configure(exitBtn, "chevron.down", 14, #selector(onExitTap))
        playBtn.baseColor = NSColor.white.withAlphaComponent(0.10)
        playBtn.hoverColor = NSColor.white.withAlphaComponent(0.22)
        for b in [prevBtn, playBtn, nextBtn, exitBtn] { addSubview(b) }

        for _ in 0..<5 {
            let b = CALayer()
            b.backgroundColor = NSColor.white.withAlphaComponent(0.55).cgColor
            b.cornerRadius = 1.5
            layer?.addSublayer(b)
            bars.append(b)
        }
    }

    private func configure(_ b: HoverButton, _ symbol: String, _ size: CGFloat,
                           _ action: Selector, weight: NSFont.Weight = .regular) {
        b.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: size, weight: weight))
        b.contentTintColor = .white
        b.target = self
        b.action = action
    }

    private func rebuildBlobs() {
        for (i, b) in blobs.enumerated() {
            b.contents = blobImage(accent)
            b.frame = CGRect(x: 0, y: 0, width: 320, height: 320)
            let path = CAKeyframeAnimation(keyPath: "position")
            let start = CGPoint(x: 90 + CGFloat(i) * 120, y: 160 + CGFloat(i % 2) * 220)
            let points = [start,
                          CGPoint(x: start.x + 90, y: start.y + 60),
                          CGPoint(x: start.x - 40, y: start.y - 70),
                          start]
            path.values = points.map { NSValue(point: $0) }
            path.duration = 14 + Double(i) * 3
            path.repeatCount = .infinity
            path.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            b.add(path, forKey: "drift")
            b.opacity = 0
        }
        glowLayer?.contents = blobImage(accent)
    }

    private func blobImage(_ color: NSColor) -> CGImage? {
        let size: CGFloat = 320
        let img = NSImage(size: NSSize(width: size, height: size))
        img.lockFocus()
        if let g = NSGradient(colors: [color.withAlphaComponent(0.55), color.withAlphaComponent(0)]) {
            NSBezierPath(ovalIn: NSRect(x: 0, y: 0, width: size, height: size)).addClip()
            g.draw(in: NSRect(x: 0, y: 0, width: size, height: size), relativeCenterPosition: .zero)
        }
        img.unlockFocus()
        return img.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }

    private func layoutSubviews() {
        let W = bounds.width, H = bounds.height
        vignette.frame = bounds
        titleLabel.frame = NSRect(x: 40, y: H - 46, width: W - 80, height: 18)
        artistLabel.frame = NSRect(x: 40, y: H - 66, width: W - 80, height: 15)

        layoutForStyle(false)
        styleButton.isHidden = true
        webButton.isHidden = true
        styleButton.frame = NSRect(x: 22, y: 26, width: 52, height: 20)
        webButton.frame = NSRect(x: 84, y: 26, width: 52, height: 20)
        for (i, b) in modeButtons.enumerated() {
            b.frame = NSRect(x: 24 + CGFloat(i) * 62, y: 556, width: 56, height: 18)
        }
        scrim.frame = bounds
        webView?.frame = bounds
        fontMinus?.frame = NSRect(x: W - 118, y: H - 48, width: 24, height: 18)
        fontPlus?.frame = NSRect(x: W - 90, y: H - 48, width: 24, height: 18)

        progress.frame = NSRect(x: 50, y: 118, width: W - 100, height: 18)
        timeLabel.frame = NSRect(x: 50, y: 98, width: W - 100, height: 13)

        let cy: CGFloat = 44
        prevBtn.frame = NSRect(x: 118, y: cy + 8, width: 34, height: 38)
        playBtn.frame = NSRect(x: 173, y: cy, width: 54, height: 54)
        nextBtn.frame = NSRect(x: 248, y: cy + 8, width: 34, height: 38)
        exitBtn.frame = NSRect(x: W - 56, y: H - 48, width: 30, height: 30)

        let barW: CGFloat = 4, gap: CGFloat = 7
        let total = 5 * barW + 4 * gap
        for (i, b) in bars.enumerated() {
            b.frame = CGRect(x: (W - total) / 2 + CGFloat(i) * (barW + gap),
                             y: 12, width: barW, height: 12)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = trackArea { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(t)
        trackArea = t
    }

    override func mouseMoved(with event: NSEvent) { showChrome(); scheduleHide() }
    override func mouseEntered(with event: NSEvent) { showChrome(); scheduleHide() }
    override func mouseDown(with event: NSEvent) { showChrome(); scheduleHide(); super.mouseDown(with: event) }

    func scheduleHide() {
        idleTimer?.invalidate()
        let t = Timer(timeInterval: 3.0, repeats: false) { [weak self] _ in self?.hideChrome(true) }
        RunLoop.main.add(t, forMode: .common)
        idleTimer = t
    }

    func resetChrome() {
        hideChrome(false)
        CATransaction.begin(); CATransaction.setAnimationDuration(0.2)
        chromeScrim.opacity = 1
        CATransaction.commit()
        scheduleHide()
    }

    private func showChrome() {
        if !chromeHidden { return }
        hideChrome(false)
    }

    private func hideChrome(_ hidden: Bool) {
        guard hidden != chromeHidden else { return }
        chromeHidden = hidden
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.25)
        chromeScrim.opacity = hidden ? 0 : 1
        CATransaction.commit()
        var views: [NSView] = [titleLabel, artistLabel, progress, timeLabel, prevBtn, playBtn, nextBtn, exitBtn, styleButton, webButton] + modeButtons
        if let m = fontMinus { views.append(m) }
        if let p = fontPlus { views.append(p) }
        for v in views { v.animator().alphaValue = hidden ? 0 : 1 }
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window?.standardWindowButton(b)?.isHidden = hidden
        }
        if webOn {
            webView?.evaluateJavaScript("var f=document.getElementById('fbar');if(f)f.style.opacity='\(hidden ? 0 : 1)';", completionHandler: nil)
        }
    }

    override func layout() {
        super.layout()
        layoutSubviews()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        chromeScrim.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 190)
        CATransaction.commit()
    }

    private func layoutForStyle(_ animated: Bool) {
        if webOn { setNativeLyricsHidden(true); return }
        let W = bounds.width
        let H = bounds.height
        _ = H

        func place(_ l: NSTextField, _ y: CGFloat, _ h: CGFloat, _ font: CGFloat, _ alpha: CGFloat, hidden: Bool = false) {
            l.font = .systemFont(ofSize: font, weight: l === curDim || l === curBright || l === mirrorLabel ? .semibold : .regular)
            l.frame = NSRect(x: 26, y: y, width: W - 52, height: h)
            l.isHidden = hidden
            l.alphaValue = alpha
        }

        let base: CGFloat = (style == .stairs ? 26 : 32) * fontScale
        let curH = base * 2.6
        let curY = H * 0.48 - curH / 2
        let prevY = curY + curH + 8
        let nextY = curY - 48
        switch style {
        case .flow:
            place(far4PrevLabel, prevY + 200, 24, 14, 0.16)
            place(far3PrevLabel, prevY + 150, 24, 16, 0.24)
            place(far2PrevLabel, prevY + 100, 24, 18, 0.32)
            place(farPrevLabel, prevY + 50, 26, 20, 0.42)
            place(prevLabel, prevY, 30, 22 * fontScale, 0.55)
            place(nextLabel, nextY, 30, 22 * fontScale, 0.55)
            place(farNextLabel, nextY - 50, 26, 20, 0.42)
            place(far2NextLabel, nextY - 100, 24, 18, 0.32)
            place(far3NextLabel, nextY - 150, 24, 16, 0.24)
            place(far4NextLabel, nextY - 200, 24, 14, 0.16)
            mirrorLabel.isHidden = true
        case .stairs:
            place(far4PrevLabel, prevY + 200, 24, 15, 0.18)
            place(far3PrevLabel, prevY + 150, 24, 17, 0.26)
            place(far2PrevLabel, prevY + 100, 24, 19, 0.34)
            place(farPrevLabel, prevY + 50, 26, 21, 0.44)
            place(prevLabel, prevY, 30, 22 * fontScale, 0.58)
            place(nextLabel, nextY, 30, 22 * fontScale, 0.58)
            place(farNextLabel, nextY - 50, 26, 21, 0.44)
            place(far2NextLabel, nextY - 100, 24, 19, 0.34)
            place(far3NextLabel, nextY - 150, 24, 17, 0.26)
            place(far4NextLabel, nextY - 200, 24, 15, 0.18)
            mirrorLabel.isHidden = true
        case .mirror:
            farPrevLabel.isHidden = true
            farNextLabel.isHidden = true
            place(prevLabel, prevY, 24, 14 * fontScale, 0.28)
            place(nextLabel, nextY, 24, 14 * fontScale, 0.28)
            mirrorLabel.isHidden = true
        }

        let curFont = base
        curDim.font = .systemFont(ofSize: curFont, weight: .semibold)
        curBright.font = .systemFont(ofSize: curFont, weight: .semibold)
        curWrap.frame = NSRect(x: 24, y: curY, width: W - 48, height: curH)
        curDim.frame = curWrap.bounds
        curBright.frame = curWrap.bounds
        curMask.frame = CGRect(x: 0, y: 0, width: 0, height: curWrap.bounds.height)
        glowLayer?.frame = CGRect(x: (W - 400) / 2, y: curY - 20, width: 400, height: 220)

        currentStyleFont = curFont
        currentStyleFont = curFont
        curChars.bounds = CGRect(x: 0, y: 0, width: curWrap.bounds.width, height: curWrap.bounds.height)
        curChars.position = CGPoint(x: curWrap.frame.midX, y: curWrap.frame.midY)
        curChars.transform = CATransform3DIdentity
        mirrorChars.bounds = curChars.bounds
        mirrorChars.position = CGPoint(x: curWrap.frame.midX,
                                       y: curWrap.frame.midY - curWrap.bounds.height * 0.60)
        mirrorChars.isHidden = style != .mirror
        mirrorChars.setAffineTransform(CGAffineTransform(scaleX: 0.92, y: 0.92))
        if let g = mirrorChars.mask as? CAGradientLayer { g.frame = mirrorChars.bounds }

        sweep.frame = CGRect(x: curWrap.frame.midX - 60, y: curWrap.frame.minY,
                             width: 120, height: curWrap.bounds.height)
        sweep.isHidden = style != .flow
        sweep.removeAnimation(forKey: "sweep")
        if style == .flow {
            let anim = CAKeyframeAnimation(keyPath: "position.x")
            anim.values = [curWrap.frame.minX - 80, curWrap.frame.maxX + 80]
            anim.duration = 3.2
            anim.repeatCount = .infinity
            anim.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            sweep.add(anim, forKey: "sweep")
        }

        layer?.sublayerTransform = CATransform3DIdentity
        for l in [farPrevLabel, prevLabel, nextLabel, farNextLabel] {
            l.layer?.transform = CATransform3DIdentity
        }
    }

    private func rebuildChars() {
        for l in charLayers { l.removeFromSuperlayer() }
        for l in mirrorCharLayers { l.removeFromSuperlayer() }
        charLayers = []
        mirrorCharLayers = []
        guard !currentText.isEmpty else { return }

        let baseSize = currentStyleFont
        let baseFont = NSFont.systemFont(ofSize: baseSize, weight: .semibold)
        let chars = Array(currentText)
        let maxW = max(60, curWrap.bounds.width - 30)
        var widths: [CGFloat] = chars.map { (String($0) as NSString).size(withAttributes: [.font: baseFont]).width }
        var total = widths.reduce(0, +)
        var size = baseSize
        if total > maxW {
            size = baseSize * (maxW / total)
            let f = NSFont.systemFont(ofSize: size, weight: .semibold)
            widths = chars.map { (String($0) as NSString).size(withAttributes: [.font: f]).width }
            total = widths.reduce(0, +)
        }
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        let ct = CTFontCreateWithName(font.fontName as CFString, size, nil)
        let h = curWrap.bounds.height
        var x = (curWrap.bounds.width - total) / 2

        for (i, ch) in chars.enumerated() {
            let layer = CATextLayer()
            layer.string = String(ch)
            layer.font = ct
            layer.fontSize = size
            layer.alignmentMode = .center
            layer.contentsScale = 2
            layer.frame = CGRect(x: x, y: 0, width: widths[i], height: h)
            layer.foregroundColor = NSColor.white.cgColor
            curChars.addSublayer(layer)
            charLayers.append(layer)

            let m = CATextLayer()
            m.string = String(ch)
            m.font = ct
            m.fontSize = size
            m.alignmentMode = .center
            m.contentsScale = 2
            m.frame = CGRect(x: x, y: 0, width: widths[i], height: h)
            m.foregroundColor = NSColor.white.cgColor
            mirrorChars.addSublayer(m)
            mirrorCharLayers.append(m)
            x += widths[i]
        }
        animateChars()
    }

    private func animateChars() {
        switch style {
        case .flow:
            for (i, l) in charLayers.enumerated() {
                l.opacity = 0
                l.transform = CATransform3DMakeTranslation(0, -16, 0)
                let a = CABasicAnimation(keyPath: "opacity")
                a.fromValue = 0; a.toValue = 1
                a.duration = 0.4
                a.beginTime = CACurrentMediaTime() + Double(i) * 0.012
                l.add(a, forKey: "in")
                let t = CABasicAnimation(keyPath: "transform")
                t.fromValue = CATransform3DMakeTranslation(0, -16, 0)
                t.toValue = CATransform3DIdentity
                t.duration = 0.45
                t.beginTime = CACurrentMediaTime() + Double(i) * 0.012
                t.fillMode = .backwards
                l.add(t, forKey: "rise")
            }
        case .stairs:
            var t0 = CATransform3DIdentity
            t0.m34 = -1.0 / 900.0
            t0 = CATransform3DRotate(t0, -0.95, 1, 0, 0)
            let container = CABasicAnimation(keyPath: "transform")
            container.fromValue = t0
            var t1 = CATransform3DIdentity
            t1.m34 = -1.0 / 900.0
            t1 = CATransform3DRotate(t1, -0.42, 1, 0, 0)
            container.toValue = t1
            container.duration = 0.6
            container.timingFunction = CAMediaTimingFunction(name: .easeOut)
            curChars.add(container, forKey: "tilt")
            for (i, l) in charLayers.enumerated() {
                l.opacity = 0
                let a = CABasicAnimation(keyPath: "opacity")
                a.fromValue = 0; a.toValue = 1
                a.duration = 0.5
                a.beginTime = CACurrentMediaTime() + Double(i) * 0.025
                l.add(a, forKey: "in")
                let z = CABasicAnimation(keyPath: "transform")
                z.fromValue = CATransform3DMakeTranslation(0, 0, -160)
                z.toValue = CATransform3DIdentity
                z.duration = 0.6
                z.beginTime = CACurrentMediaTime() + Double(i) * 0.025
                z.fillMode = .backwards
                l.add(z, forKey: "pop")
            }
        case .mirror:
            for (i, l) in charLayers.enumerated() {
                l.opacity = 0
                let a = CABasicAnimation(keyPath: "opacity")
                a.fromValue = 0; a.toValue = 1
                a.duration = 0.45
                a.beginTime = CACurrentMediaTime() + Double(i) * 0.015
                l.add(a, forKey: "in")
                let wave = CAKeyframeAnimation(keyPath: "transform.translation.y")
                wave.values = [0, 6, 0, -5, 0]
                wave.duration = 1.6
                wave.beginTime = CACurrentMediaTime() + Double(i) * 0.03
                wave.repeatCount = 1
                l.add(wave, forKey: "wave")
            }
        }
    }

    private func tintChars(_ p: CGFloat) {
        let n = charLayers.count
        if n == 0 { return }
        let lit = Int(p * CGFloat(n))
        for (i, l) in charLayers.enumerated() {
            l.foregroundColor = (i < lit ? NSColor.white : NSColor.white.withAlphaComponent(0.24)).cgColor
        }
        for (i, l) in mirrorCharLayers.enumerated() {
            l.foregroundColor = (i < lit ? NSColor.white.withAlphaComponent(0.55)
                                         : NSColor.white.withAlphaComponent(0.10)).cgColor
        }
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "hover" {
            showChrome()
            scheduleHide()
            return
        }
        guard message.name == "font", let v = message.body as? Double else { return }
        webScale = max(0.75, min(1.6, CGFloat(v)))
        UserDefaults.standard.set(Double(webScale), forKey: "font.web")
        layoutForStyle(false)
    }

    @objc private func fontDown() { setFontScale(fontScale - 0.1) }
    @objc private func fontUp() { setFontScale(fontScale + 0.1) }

    func adjustFont(_ d: CGFloat) { setFontScale(fontScale + d) }

    func setFontScale(_ v: CGFloat) {
        fontScale = max(0.75, min(1.6, v))
        UserDefaults.standard.set(Double(fontScale), forKey: "font.native")
        layoutForStyle(false)
        if webOn { pushStage() }
    }

    @objc private func toggleWeb() { setWeb(!webOn) }

    @objc private func modeTapped(_ sender: NSButton) {
        webMode = sender.tag
        applyWebMode()
    }

    func setWebMode(_ i: Int) { webMode = max(0, min(4, i)); applyWebMode() }

    private func applyWebMode() {
        for (i, b) in modeButtons.enumerated() {
            b.contentTintColor = NSColor.white.withAlphaComponent(i == webMode ? 0.95 : 0.32)
        }
        let names = ["flow", "stairs", "chorus", "glass", "glitch"]
        webView?.evaluateJavaScript("window.stage && stage.setMode('\(names[webMode])')", completionHandler: nil)
    }

    func setWeb(_ on: Bool) {
        webOn = on
        webButton.title = on ? "原生" : "网页"
        if on {
            if webView == nil {
                let cfg = WKWebViewConfiguration()
                cfg.suppressesIncrementalRendering = true
                cfg.userContentController.add(self, name: "font")
                cfg.userContentController.add(self, name: "hover")
                let wv = WKWebView(frame: bounds, configuration: cfg)
                wv.autoresizingMask = [.width, .height]
                wv.isHidden = false
                addSubview(wv, positioned: .below, relativeTo: titleLabel)
                wv.loadHTMLString(stageHTML, baseURL: nil)
                webView = wv
            }
            webView?.isHidden = false
            fontMinus?.isHidden = true
            fontPlus?.isHidden = true
            for b in modeButtons {
                addSubview(b, positioned: .above, relativeTo: nil)
                b.isHidden = false
            }
            for v in [titleLabel, artistLabel, progress, timeLabel, prevBtn, playBtn, nextBtn, exitBtn] {
                addSubview(v)
            }
            setNativeLyricsHidden(true)
            applyWebMode()
            pushStage()
        } else {
            fontMinus?.isHidden = false
            fontPlus?.isHidden = false
            webView?.isHidden = true
            for b in modeButtons { b.isHidden = true }
            setNativeLyricsHidden(false)
        }
    }

    private func setNativeLyricsHidden(_ hidden: Bool) {
        curWrap.isHidden = hidden
        curChars.isHidden = true
        mirrorChars.isHidden = true
        for l in [farPrevLabel, prevLabel, nextLabel, farNextLabel, far2PrevLabel, far3PrevLabel, far2NextLabel, far3NextLabel, far4PrevLabel, far4NextLabel, curDim, curBright, mirrorLabel] {
            l.isHidden = hidden
        }
        sweep.isHidden = hidden || style != .flow
    }

    private func accentHex() -> String {
        guard let c = accent.usingColorSpace(.deviceRGB) else { return "#6aa8ff" }
        return String(format: "#%02x%02x%02x", Int(c.redComponent * 255),
                      Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }

    private func pushStage() {
        guard webOn, let wv = webView else { return }
        let payload: [String: Any] = [
            "lines": stageLines,
            "times": stageTimes,
            "ct": Player.shared.charTimes,
            "pos": stagePos,
            "index": stageIndex,
            "progress": Double(stageProgress),
            "accent": accentHex(),
            "playing": stagePlaying,
            "fs": Double(webScale),
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        wv.evaluateJavaScript("window.stage && stage.update(\(json))", completionHandler: nil)
    }

    @objc func cycleStyle() {
        switch style {
        case .flow: style = .stairs
        case .stairs: style = .mirror
        case .mirror: style = .flow
        }
        styleButton.title = ["流光", "云阶", "镜台"][style.rawValue]
        layoutForStyle(false)
        rebuildChars()
    }

    func update(title: String, artist: String, lyrics: [LyricLine], line: Int,
                position: Double, duration: Double, playing: Bool, lyricInfo: String) {
        titleLabel.stringValue = title
        artistLabel.stringValue = artist
        if !dragging {
            progress.maxValue = duration > 0 ? duration : 1
            progress.doubleValue = position
            let total = duration > 0 ? fmtTime(duration) : "--:--"
            timeLabel.stringValue = fmtTime(position) + "  /  " + total
        }

        let key = "\(line)|\(lyrics.count)|" + title
        if key != lastKey {
            lastKey = key
            if lyrics.isEmpty {
                curDim.stringValue = lyricInfo.isEmpty ? "暂无歌词" : lyricInfo
                curBright.stringValue = curDim.stringValue
                prevLabel.stringValue = ""
                nextLabel.stringValue = ""
                farPrevLabel.stringValue = ""
                farNextLabel.stringValue = ""
                mirrorLabel.stringValue = ""
            } else {
                func txt(_ i: Int) -> String { (i >= 0 && i < lyrics.count) ? lyrics[i].text : "" }
                let t = txt(line)
                prevLabel.stringValue = txt(line - 1)
                nextLabel.stringValue = txt(line + 1)
                farPrevLabel.stringValue = txt(line - 2)
                farNextLabel.stringValue = txt(line + 2)
                far2PrevLabel.stringValue = txt(line - 3)
                far2NextLabel.stringValue = txt(line + 3)
                far3PrevLabel.stringValue = txt(line - 4)
                far3NextLabel.stringValue = txt(line + 4)
                far4PrevLabel.stringValue = txt(line - 5)
                far4NextLabel.stringValue = txt(line + 5)
                curDim.stringValue = t
                curBright.stringValue = t
                mirrorLabel.stringValue = t
                currentText = t
                if !webOn { layoutForStyle(false); rebuildChars() }
            }
            animateLine()
        }

        posBase = position
        posAt = Date.timeIntervalSinceReferenceDate
        playingNow = playing
        currentLineIndex = line
        lineStart = (line >= 0 && line < lyrics.count) ? lyrics[line].time : position
        lineEnd = (line + 1 < lyrics.count) ? lyrics[line + 1].time : max(duration, lineStart + 1)
        startTicking()

        // 逐字擦亮：按当前行的时间进度推进遮罩
        if !lyrics.isEmpty, line >= 0, line < lyrics.count {
            let start = lyrics[line].time
            let end = (line + 1 < lyrics.count) ? lyrics[line + 1].time : max(duration, start + 1)
            let prog = progressAt(position)
            stageProgress = prog
            updateMask(prog, smooth: false)
        } else {
            tintChars(0)
        }

        stageLines = lyrics.map { $0.text }
        stageTimes = lyrics.map { $0.time }
        stagePos = position
        stageIndex = line
        stagePlaying = playing
        if webOn { styleButton.isHidden = true; setNativeLyricsHidden(true); pushStage() }

        if playing != isPlaying {
            isPlaying = playing
            playBtn.image = NSImage(systemSymbolName: playing ? "pause.fill" : "play.fill",
                                    accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 20, weight: .medium))
            setAmbient(playing)
            animateBars()
        }
    }

    private func startTicking() {
        if tick != nil { return }
        let t = Timer(timeInterval: 0.08, repeats: true) { [weak self] _ in self?.clockTick() }
        RunLoop.main.add(t, forMode: .common)
        tick = t
    }

    private func progressAt(_ pos: Double) -> CGFloat {
        let chars = Array(currentText)
        guard !chars.isEmpty else { return 0 }
        if currentLineIndex >= 0, currentLineIndex < charTimes.count {
            let ct = charTimes[currentLineIndex]
            if ct.count == chars.count {
                var lit = 0.0
                for c in ct {
                    if pos >= c[1] { lit += 1 }
                    else if pos > c[0] { lit += (pos - c[0]) / max(0.05, c[1] - c[0]) }
                }
                return CGFloat(max(0, min(1, lit / Double(chars.count))))
            }
        }
        let est = min(lineEnd - lineStart, Double(chars.count) * 0.30 + 0.5)
        return CGFloat(max(0, min(1, (pos - lineStart) / max(0.4, est))))
    }

    private func clockTick() {
        if window == nil || isHidden || !playingNow {
            tick?.invalidate()
            tick = nil
            return
        }
        let pos = posBase + (Date.timeIntervalSinceReferenceDate - posAt)
        updateMask(progressAt(pos), smooth: true)
    }

    private func updateMask(_ p: CGFloat, smooth: Bool = false) {
        let w = curWrap.bounds.width * p
        CATransaction.begin()
        if smooth {
            CATransaction.setAnimationDuration(0.12)
            CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .linear))
        } else {
            CATransaction.setDisableActions(true)
        }
        curMask.frame = CGRect(x: 0, y: 0, width: w, height: curWrap.bounds.height)
        CATransaction.commit()
    }

    private func animateLine() {
        curWrap.alphaValue = 0
        curWrap.layer?.setAffineTransform(CGAffineTransform(scaleX: 0.94, y: 0.94))
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.32
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            curWrap.animator().alphaValue = 1
        }
        let spring = CASpringAnimation(keyPath: "transform.scale")
        spring.fromValue = 0.94
        spring.toValue = 1.0
        spring.damping = 14
        spring.stiffness = 200
        spring.duration = spring.settlingDuration
        curWrap.layer?.add(spring, forKey: "line")
        glowLayer?.opacity = 0
        for (i, p) in particles.enumerated() {
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 0.9
            a.toValue = 0.15
            a.duration = 0.5
            a.beginTime = CACurrentMediaTime() + Double(i % 8) * 0.05
            a.autoreverses = true
            p.add(a, forKey: "pulse")
        }
    }

    private func setAmbient(_ on: Bool) {
        for l in particles + blobs {
            l.speed = on ? 1 : 0
        }
    }

    private func animateBars() {
        for (i, b) in bars.enumerated() {
            if isPlaying {
                let anim = CAKeyframeAnimation(keyPath: "bounds.size.height")
                anim.values = [8, 22, 12, 26, 9, 18]
                anim.keyTimes = [0, 0.2, 0.4, 0.6, 0.8, 1]
                anim.duration = 0.8 + Double(i) * 0.12
                anim.repeatCount = .infinity
                b.add(anim, forKey: "beat")
            } else {
                b.removeAnimation(forKey: "beat")
                b.bounds.size.height = 10
            }
        }
    }

    @objc private func onPlayTap() { onPlayPause?() }
    @objc private func onPrevTap() { onPrev?() }
    @objc private func onNextTap() { onNext?() }
    @objc private func onExitTap() { onExit?() }
    func setStyle(_ index: Int) {
        guard let s = LyricStyle(rawValue: index) else { return }
        style = s
        styleButton.title = ["流光", "云阶", "镜台"][index]
        layoutForStyle(false)
    }

    @objc private func onSeek() {
        progress.doubleValue = progress.doubleValue
        onSeekAction?(progress.doubleValue)
    }
    var onSeekAction: ((Double) -> Void)?
}

// MARK: - 状态栏

final class StatusBarController: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var timer: Timer?
    private var phase: Double = 0
    private var lastPlaying: Bool?
    private weak var windowController: MainWindowController?
    private var lastTitle = ""

    init(windowController: MainWindowController) {
        self.windowController = windowController
        super.init()
        if let button = item.button {
            button.target = self
            button.action = #selector(onClick)
            button.imagePosition = .imageLeft
            button.font = NSFont.systemFont(ofSize: 11.5)
        }
        let t = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
    }

    private func tick() {
        let p = Player.shared
        let playing = p.snap.state == "PLAYING"
        phase += 0.35

        if playing || lastPlaying != playing || item.button?.image == nil {
            item.button?.image = barsImage(playing: playing, phase: phase)
            lastPlaying = playing
        }

        var text = ""
        let idx = p.currentLine(at: p.snap.position)
        if idx >= 0 && idx < p.lyrics.count {
            text = p.lyrics[idx].text
        } else if !p.snap.title.isEmpty {
            text = p.snap.title
        }
        if text.count > 18 { text = String(text.prefix(18)) + "…" }
        if text != lastTitle {
            item.button?.title = text.isEmpty ? "" : " " + text
            lastTitle = text
        }
    }

    private func barsImage(playing: Bool, phase: Double) -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18))
        img.lockFocus()
        for i in 0..<4 {
            let amp = playing ? 5.0 + 7.0 * abs(sin(phase + Double(i) * 0.85)) : 5.0
            let h = CGFloat(amp)
            let r = NSBezierPath(roundedRect: NSRect(x: 1 + CGFloat(i) * 4.4,
                                                     y: (18 - h) / 2,
                                                     width: 2.6, height: h),
                                 xRadius: 1.3, yRadius: 1.3)
            NSColor.black.setFill()
            r.fill()
        }
        img.unlockFocus()
        img.isTemplate = true
        return img
    }

    @objc private func onClick() {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            let menu = NSMenu()
            let p = Player.shared
            menu.addItem(withTitle: p.snap.state == "PLAYING" ? "暂停" : "播放",
                         action: #selector(menuPlayPause), keyEquivalent: "").target = self
            menu.addItem(withTitle: "上一首", action: #selector(menuPrev), keyEquivalent: "").target = self
            menu.addItem(withTitle: "下一首", action: #selector(menuNext), keyEquivalent: "").target = self
            menu.addItem(withTitle: "停止", action: #selector(menuStop), keyEquivalent: "").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle: "显示窗口", action: #selector(menuShow), keyEquivalent: "").target = self
            menu.addItem(withTitle: "退出", action: #selector(menuQuit), keyEquivalent: "").target = self
            item.menu = menu
            item.button?.performClick(nil)
            item.menu = nil
        } else {
            menuShow()
        }
    }

    @objc private func menuPlayPause() { Player.shared.send(Player.shared.snap.state == "PLAYING" ? "pause" : "play") }
    @objc private func menuPrev() { Player.shared.send("prev") }
    @objc private func menuNext() { Player.shared.send("next") }
    @objc private func menuStop() { Player.shared.send("stop") }
    @objc private func menuQuit() { NSApp.terminate(nil) }
    @objc private func menuShow() {
        guard let w = windowController?.window else { return }
        if w.isVisible && w.isKeyWindow {
            w.orderOut(nil)
        } else {
            w.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }
}

// MARK: - 应用


final class RendererLauncher {
    static let shared = RendererLauncher()
    private var proc: Process?
    private let agentPlist = NSHomeDirectory() + "/Library/LaunchAgents/com.local.dlna-renderer.plist"
    private let logPath = NSHomeDirectory() + "/Library/Logs/TuneLink-renderer.log"

    func pythonPath() -> String? {
        for p in ["/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"]
        where FileManager.default.isExecutableFile(atPath: p) { return p }
        return nil
    }

    func scriptPath() -> String? {
        if let u = Bundle.main.url(forResource: "dlna_renderer", withExtension: "py") {
            return u.path
        }
        let dev = NSHomeDirectory() + "/MacMaintenance/huawei-cast/dlna_renderer.py"
        return FileManager.default.fileExists(atPath: dev) ? dev : nil
    }

    func portOpen() -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = UInt16(47999).bigEndian
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")
        let r = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return r == 0
    }

    private func log(_ s: String) {
        let line = "[\(Date())] \(s)\n"
        if let d = line.data(using: .utf8) {
            if let fh = FileHandle(forWritingAtPath: logPath) {
                fh.seekToEndOfFile(); fh.write(d); try? fh.close()
            } else {
                try? d.write(to: URL(fileURLWithPath: logPath))
            }
        }
    }

    func ensureStart() {
        guard !portOpen() else { return }
        // 本机已装 LaunchAgent 时交给 launchd，避免双实例
        if FileManager.default.fileExists(atPath: agentPlist) { return }
        guard let py = pythonPath(), let sp = scriptPath() else {
            log("找不到 python3 或 dlna_renderer.py，无法启动接收器")
            return
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: py)
        p.arguments = [sp, "--name", "TuneLink"]
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        p.environment = env
        if !FileManager.default.fileExists(atPath: logPath) {
            FileManager.default.createFile(atPath: logPath, contents: nil)
        }
        if let fh = FileHandle(forWritingAtPath: logPath) {
            fh.seekToEndOfFile()
            p.standardOutput = fh
            p.standardError = fh
        }
        do {
            try p.run()
            proc = p
            log("已启动接收器 pid=\(p.processIdentifier)")
        } catch {
            log("启动接收器失败: \(error)")
        }
    }

    func restart() {
        if FileManager.default.fileExists(atPath: agentPlist) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
            p.arguments = ["kickstart", "-k", "gui/\(getuid())/com.local.dlna-renderer"]
            try? p.run()
            return
        }
        proc?.terminate()
        proc = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.ensureStart() }
    }

    func stopIfOwned() {
        if proc?.isRunning == true { proc?.terminate() }
        proc = nil
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var mainWC: MainWindowController?
    private var statusBar: StatusBarController?

    @objc func fontBigger() {
        guard let wc = NSApp.windows.first?.windowController as? MainWindowController else { return }
        wc.onFontUp()
    }

    @objc func fontSmaller() {
        guard let wc = NSApp.windows.first?.windowController as? MainWindowController else { return }
        wc.onFontDown()
    }

    func applicationWillTerminate(_ notification: Notification) {
        RendererLauncher.shared.stopIfOwned()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 强制用包里的新图标，避免 Dock 缓存旧图标
        if let u = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: u) {
            NSApp.applicationIconImage = icon
        }
        RendererLauncher.shared.ensureStart()
        Player.shared.start()
        mainWC = MainWindowController()
        statusBar = StatusBarController(windowController: mainWC!)
        buildMenu()
        mainWC?.window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if CommandLine.arguments.contains("--immersive") {
            mainWC?.setImmersive(true)
            if let i = CommandLine.arguments.firstIndex(of: "--style"),
               i + 1 < CommandLine.arguments.count,
               let v = Int(CommandLine.arguments[i + 1]) {
                mainWC?.setImmersiveStyle(v)
            }
            if CommandLine.arguments.contains("--web") {
                mainWC?.setImmersiveWeb(true)
                if let i = CommandLine.arguments.firstIndex(of: "--webmode"),
                   i + 1 < CommandLine.arguments.count,
                   let v = Int(CommandLine.arguments[i + 1]) {
                    mainWC?.setImmersiveWebMode(v)
                }
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { mainWC?.window.makeKeyAndOrderFront(nil) }
        return true
    }

    private func buildMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于 TuneLink",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        let big = NSMenuItem(title: "放大字号", action: #selector(AppDelegate.fontBigger), keyEquivalent: "]")
        big.target = nil
        appMenu.addItem(big)
        let small = NSMenuItem(title: "缩小字号", action: #selector(AppDelegate.fontSmaller), keyEquivalent: "[")
        small.target = nil
        appMenu.addItem(small)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "隐藏", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "退出", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        NSApp.mainMenu = main
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
