#if DEBUG
import SwiftUI
import WidgetKit
import AppIntents
import UniformTypeIdentifiers

struct ConfigFileProbeEntry:TimelineEntry {
    let date:Date
    let message:String
    let content:String?
    let digest:String?
    let count:Int?
}
struct ConfigFileProbeProvider:AppIntentTimelineProvider {
    func placeholder(in context:Context)->ConfigFileProbeEntry{
        .init(date:Date(),message:"长按：先选A/B，再选合成实例",content:nil,digest:nil,count:nil)
    }
    private func entry(_ intent:ConfigFileProbeIntent) async->ConfigFileProbeEntry {
        guard ProcessIdentity.isWidget else{
            return .init(date:Date(),message:"未在Widget扩展执行",content:nil,digest:nil,count:nil)
        }
        guard let group=intent.group else{return .init(date:Date(),message:"先选探针组件 A 或 B",content:nil,digest:nil,count:nil)}
        guard let file=intent.payload else{return .init(date:Date(),message:"未获得配置文件（系统可能不支持动态选择或未路由HOST）",content:nil,digest:nil,count:nil)}
        do{
            let bytes=try await file.withFile(contentType:.data,allowOpenInPlace:false){url,inPlace in
                guard !inPlace else{throw HostError.invalid("拒绝原地文件")}
                return try AtomicFiles.read(url,maxBytes:17,exact:17)
            }
            guard let text=String(data:bytes,encoding:.ascii),text.utf8.count==17,
                  text.first==group.rawValue.first,
                  let digit=text.dropFirst().first,["1","2"].contains(String(digit)),
                  text.dropFirst(2).prefix(5)=="HOST:",
                  text.utf8.suffix(10).allSatisfy({(48...57).contains($0)||(65...70).contains($0)}) else{
                throw HostError.invalid("类别或17B合成标记")
            }
            return .init(date:Date(),message:"EXTENSION 已读配置",content:text,digest:WidgetCodec.sha256(bytes),count:bytes.count)
        }catch{
            return .init(date:Date(),message:"配置文件未通过17B校验",content:nil,digest:nil,count:nil)
        }
    }
    func snapshot(for configuration:ConfigFileProbeIntent,in context:Context) async->ConfigFileProbeEntry{
        await entry(configuration)
    }
    func timeline(for configuration:ConfigFileProbeIntent,in context:Context) async->Timeline<ConfigFileProbeEntry>{
        Timeline(entries:[await entry(configuration)],policy:.never)
    }
}
struct ConfigFileProbeWidget:Widget {
    var body:some WidgetConfiguration {
        AppIntentConfiguration(kind:ProcessIdentity.configProbeKind,intent:ConfigFileProbeIntent.self,provider:ConfigFileProbeProvider()){entry in
            VStack(alignment:.leading,spacing:5){
                Text("实验 · 配置文件接力").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(entry.message).font(.subheadline.weight(.medium)).foregroundStyle(entry.content==nil ? Color.orange:Color.teal)
                if let content=entry.content,let digest=entry.digest,let count=entry.count{
                    Text(content).font(.system(size:14,weight:.semibold,design:.monospaced))
                    Text("\(count)B · SHA \(digest.prefix(12))").font(.system(size:11,design:.monospaced))
                    Text("仅合成文件，不是正式组件").font(.caption2).foregroundStyle(.secondary)
                }else{
                    Text("无文件时不要选外部真实文件；停止测试。").font(.caption2).foregroundStyle(.secondary)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
             .containerBackground(for:.widget){Color(uiColor:.secondarySystemBackground)}
        }
        .configurationDisplayName("实验·配置文件接力")
        .description("隔离验证仅17B动态生成文件，非正常使用入口。")
        .supportedFamilies([.systemMedium])
    }
}
#endif
