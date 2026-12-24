// Debug-only, isolated experiment for user-selected public IntentFile config.
// No real component data, no host vault reads, no ID encoding, no storage.
#if DEBUG
import Foundation
import AppIntents
import UniformTypeIdentifiers

enum ConfigFileProbeGroup:String,AppEnum {
    case a="A",b="B"
    static let typeDisplayRepresentation:TypeDisplayRepresentation="合成组件"
    static let caseDisplayRepresentations:[Self:DisplayRepresentation]=[.a:"探针组件 A",.b:"探针组件 B"]
}

struct ConfigFileProbeOptions:DynamicOptionsProvider {
    @IntentParameterDependency<ConfigFileProbeIntent>(\.$group) var config
    func results() async throws->[IntentFile] {
        // Positive result is only possible if the system calls the main
        // app's provider. This tests actual public routing, not a fallback.
        guard ProcessIdentity.isHost,let group=config?.group else{return []}
        return (1...2).map{ index in
            let nonce=String(UUID().uuidString.replacingOccurrences(of:"-",with:"").prefix(10))
            let marker=group.rawValue+String(index)+"HOST:"
            let bytes=Data((marker+nonce).utf8)
            precondition(bytes.count==17)
            return IntentFile(data:bytes,filename:"\(group.rawValue)\(index)-\(nonce).bin",type:.data)
        }
    }
}
struct ConfigFileProbeIntent:WidgetConfigurationIntent {
    static let title:LocalizedStringResource="实验·配置文件接力"
    static let description=IntentDescription("仅合成17B验证；不是正式组件，不读取用户数据。")
    static var allowedExecutionTargets:IntentExecutionTargets{.main}
    @Parameter(title:"探针组件") var group:ConfigFileProbeGroup?
    @Parameter(title:"合成实例快照",supportedContentTypes:[.data],optionsProvider:ConfigFileProbeOptions())
    var payload:IntentFile?
    static var parameterSummary:some ParameterSummary {
        Summary("选择 \(\.$group) 的 \(\.$payload)")
    }
    init(){}
}
#endif
