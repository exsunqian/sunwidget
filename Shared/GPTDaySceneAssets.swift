import Foundation
import ImageIO
import CryptoKit

// Owner-local, non-networked episode pack. These paths are never taken from a
// render plan or user declaration; only the exact previously prepared schema
// and GPT role can be addressed. Metadata is validated as a whole, while PNG
// bytes and hashes are read on demand. No legacy/other role substitution.
struct GPTDaySceneFile: Decodable, Hashable, Sendable {
    let file: String
    let sha256: String
    let bytes: Int
}
struct GPTDaySceneAction: Decodable, Sendable {
    let id: String
    let fps: Int
    let width: Int
    let height: Int
    let files: [GPTDaySceneFile]
    let sequence: [Int]
    let posterIndex: Int
    let entryFrames: Int
    let coreFrames: Int
    let exitFrames: Int
    let playback: String
    let sourceNote: String
}
private struct GPTDaySceneManifest: Decodable {
    let schema: Int
    let role: String
    let actions: [GPTDaySceneAction]
}
struct GPTDaySceneClip: Sendable {
    let action: GPTDaySceneAction
    fileprivate let root: URL
    var id: String { action.id }
    var fps: Int { action.fps }
    var entryFrames: Int { action.entryFrames }
    var coreFrames: Int { action.coreFrames }
    var exitFrames: Int { action.exitFrames }
    var frameCount: Int { action.sequence.count }
    var duration: TimeInterval { Double(frameCount) / Double(fps) }
    var hasTimeline:Bool { action.playback != "posterOnly" && frameCount>1 }
    var title: String { GPTDaySceneAssets.titles[id] ?? id }
    var posterFile: GPTDaySceneFile { action.files[action.posterIndex] }
    func file(at sequenceIndex: Int) -> GPTDaySceneFile? {
        guard action.sequence.indices.contains(sequenceIndex) else { return nil }
        return action.files[action.sequence[sequenceIndex]]
    }
    func imageData(at sequenceIndex: Int) -> Data? {
        guard let file=file(at: sequenceIndex) else{return nil}
        return GPTDaySceneAssets.read(file,root:root,size:action.width)
    }
    func posterData() -> Data? { GPTDaySceneAssets.read(posterFile,root:root,size:action.width) }
    var terminalCoreIndex: Int { entryFrames+coreFrames-1 }
    // An ambient story enters once, then loops its actual approved core. Its
    // exit is chosen only when the episode changes. A once-only story stops
    // at its final nonblank core frame instead of jumping back to entry.
    func coreIndex(elapsedSeconds: TimeInterval, once: Bool) -> Int {
        guard elapsedSeconds.isFinite else{return entryFrames}
        let tick=max(0,Int(min(Double(Int.max/2),max(0,elapsedSeconds)*Double(fps))))
        if tick<entryFrames {return tick}
        let local=tick-entryFrames
        return entryFrames+(once ? min(coreFrames-1,local) : local%coreFrames)
    }
}

enum GPTDaySceneAssets {
    static let titles:[String:String]=[
        "01":"上班开电脑","02":"晨间伸展","03":"办公打字","04":"查看文件","05":"摸鱼玩手机",
        "06":"喝水","07":"工间肩背舒展","08":"午饭","09":"午休","10":"工资金币",
        "11":"看钟等下班","12":"下班庆祝","13":"沙发掌机","14":"看电视","15":"晚饭",
        "16":"阅读","17":"运动","18":"打哈欠","19":"盖被入睡","20":"熟睡"]
    private static let validIDs=Set(titles.keys)
    private static let lock=NSLock()
    // Pack bytes are immutable in the signed App/Widget bundle. Optional roots
    // used in isolated tests are never put in the bundled metadata cache.
    private static var cachedBundle: [String:GPTDaySceneClip]?
    private static var bundledAvailable:Set<String>?
    private static let perFileLimit=1_048_576, maxCatalogBytes=1_048_576
    private static let maxTotalBytes=400*1_048_576
    private static let pngMagic:[UInt8]=[137,80,78,71,13,10,26,10]
    private static func directory(_ u:URL)->Bool {
        guard let rv=try? u.resourceValues(forKeys:[.isDirectoryKey,.isSymbolicLinkKey]) else{return false}
        return rv.isDirectory==true && rv.isSymbolicLink != true
    }
    private static func root(in bundle:Bundle)->URL? {
        guard let base=bundle.resourceURL else{return nil}
        var path=base
        for part in ["GPTDayScenesPrivate","gptDragon"] {
            path=path.appendingPathComponent(part,isDirectory:true)
            guard directory(path) else{return nil}
        }
        return path
    }
    private static func safeFile(_ path:String)->Bool {
        let sections=path.split(separator:"/",omittingEmptySubsequences:false)
        guard sections.count==2,validIDs.contains(String(sections[0])) else{return false}
        let filename=Array(sections[1].utf8)
        return filename.count==7 && filename.prefix(3).allSatisfy{(48...57).contains($0)} && filename.suffix(4).elementsEqual([46,112,110,103])
    }
    private static func regular(_ url:URL,limit:Int,exact:Int?=nil)->Data? {
        guard let rv=try? url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]),
              rv.isRegularFile==true,rv.isSymbolicLink != true,let n=rv.fileSize,
              (1...limit).contains(n),exact==nil || n==exact,
              let data=try? Data(contentsOf:url,options:.mappedIfSafe),data.count==n else{return nil}
        return data
    }
    private static func validSHA(_ hash:String)->Bool {
        hash.utf8.count==64 && hash.utf8.allSatisfy{(48...57).contains($0)||(97...102).contains($0)}
    }
    private static func load(_ root:URL)->[String:GPTDaySceneClip] {
        guard directory(root),let bytes=regular(root.appendingPathComponent("catalog.json"),limit:maxCatalogBytes),
              let m=try? JSONDecoder().decode(GPTDaySceneManifest.self,from:bytes),m.schema==1,m.role=="gptDragon",
              (1...20).contains(m.actions.count),Set(m.actions.map(\.id)).count==m.actions.count else{return [:]}
        var out=[String:GPTDaySceneClip](), paths=[String:GPTDaySceneFile](),total=0
        for a in m.actions {
            guard validIDs.contains(a.id),a.fps==24,[320,384].contains(a.width),a.width==a.height,
                  (1...300).contains(a.files.count),(1...300).contains(a.sequence.count),
                  a.files.indices.contains(a.posterIndex),a.sequence.allSatisfy({a.files.indices.contains($0)}),
                  (0...120).contains(a.entryFrames),(1...300).contains(a.coreFrames),(0...120).contains(a.exitFrames),
                  a.entryFrames+a.coreFrames+a.exitFrames==a.sequence.count,
                  ["onceThenStill","ambient","continuous","posterOnly"].contains(a.playback),
                  a.playback != "posterOnly" || (a.files.count==1 && a.sequence==[0] && a.posterIndex==0 && a.entryFrames==0 && a.coreFrames==1 && a.exitFrames==0),
                  !a.sourceNote.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,a.sourceNote.utf8.count<=8192,
                  a.sequence[a.entryFrames..<(a.entryFrames+a.coreFrames)].contains(a.posterIndex),
                  Set(a.files.map(\.file)).count==a.files.count else{return [:]}
            for f in a.files {
                guard safeFile(f.file),f.file.hasPrefix(a.id+"/"),validSHA(f.sha256),(1...perFileLimit).contains(f.bytes) else{return [:]}
                if let old=paths[f.file] {guard old==f else{return [:]}}
                else {
                    paths[f.file]=f;total += f.bytes
                    guard paths.count<=2000,total<=maxTotalBytes else{return [:]}
                }
            }
            out[a.id]=GPTDaySceneClip(action:a,root:root)
        }
        // A shared file (normally the identical transparent endpoint) must
        // also be declared by the owning action with exactly the same digest
        // and byte count. A cross-directory orphan cannot supply a scene.
        for clip in out.values {
            for f in clip.action.files {
                let owner=String(f.file.split(separator:"/")[0])
                guard out[owner]?.action.files.contains(f)==true else{return [:]}
            }
        }
        return out
    }
    // rootOverride names the pack itself, not an arbitrary media path. It is
    // solely for isolated local test fixtures (never exposed via UI/config).
    static func catalog(rootOverride:URL?=nil,bundle:Bundle = .main)->[String:GPTDaySceneClip] {
        if let rootOverride{return load(rootOverride)}
        lock.lock();defer{lock.unlock()}
        if let cachedBundle{return cachedBundle}
        let result=root(in:bundle).map(load) ?? [:]
        cachedBundle=result
        return result
    }
    static func available(rootOverride:URL?=nil)->Set<String> {
        if let rootOverride {return Set(catalog(rootOverride:rootOverride).values.filter{$0.posterData() != nil}.map(\.id))}
        let clips=catalog()
        lock.lock();defer{lock.unlock()}
        if let bundledAvailable{return bundledAvailable}
        // Only posters are inspected to determine readiness; all animation
        // files remain lazily validated when their actual frame is requested.
        let ready=Set(clips.values.filter{$0.posterData() != nil}.map(\.id))
        bundledAvailable=ready
        return ready
    }
    static func clip(_ id:String,rootOverride:URL?=nil)->GPTDaySceneClip? {
        guard validIDs.contains(id) else{return nil}
        return catalog(rootOverride:rootOverride)[id]
    }
    fileprivate static func read(_ file:GPTDaySceneFile,root:URL,size:Int)->Data? {
        guard safeFile(file.file),validSHA(file.sha256),directory(root) else{return nil}
        let parts=file.file.split(separator:"/")
        let folder=root.appendingPathComponent(String(parts[0]),isDirectory:true)
        guard directory(folder) else{return nil}
        let url=folder.appendingPathComponent(String(parts[1]),isDirectory:false)
        guard let data=regular(url,limit:perFileLimit,exact:file.bytes),data.count>=33,
              data.starts(with:pngMagic),data[25]==6, // true RGBA PNG IHDR color type
              SHA256.hash(data:data).map({String(format:"%02x",$0)}).joined()==file.sha256,
              let source=CGImageSourceCreateWithData(data as CFData,nil),CGImageSourceGetCount(source)==1,
              let properties=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue==size,
              (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue==size else{return nil}
        return data
    }
}
