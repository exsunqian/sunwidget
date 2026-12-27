import Foundation
import CoreFoundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Station IDs are public city identifiers, not latitude/longitude or IP-derived
// positions. A weather component must opt in; never infer a request from prose.
struct WeatherStation:Codable,Equatable,Hashable,Identifiable,Sendable {
    let code:String,province:String,city:String
    var id:String {code}
    static let hangzhou=Self(code:"HIieJ",province:"浙江省",city:"杭州")
    static func validCode(_ x:String)->Bool {
        (5...8).contains(x.utf8.count) && x.utf8.allSatisfy{(48...57).contains($0)||(65...90).contains($0)||(97...122).contains($0)}
    }
    static func validText(_ x:String,_ limit:Int=36)->Bool {
        !x.isEmpty && x.count<=limit && x.utf8.count<=limit*4 && !x.unicodeScalars.contains(where:{CharacterSet.controlCharacters.contains($0)})
    }
    var isValid:Bool {Self.validCode(code) && Self.validText(province) && Self.validText(city)}
}
struct WeatherProvince:Codable,Equatable,Hashable,Identifiable,Sendable {
    let code:String,name:String
    var id:String {code}
    static func validCode(_ x:String)->Bool {x.utf8.count==3 && x.utf8.allSatisfy{(65...90).contains($0)}}
    var isValid:Bool {Self.validCode(code)&&WeatherStation.validText(name)}
}
enum WeatherScene:String,Codable,CaseIterable,Sendable {case sun,cloud,rain,snow,wind,night,unknown}
enum WeatherRainLevel:String,Codable,CaseIterable,Sendable {case none,light,medium,heavy}
enum WeatherConditionSource:String,Codable,Sendable {case observation,forecast,unavailable}
struct WeatherForecastDay:Codable,Equatable,Sendable {
    let date:String,highC:Double?,lowC:Double?,dayCondition:String?,nightCondition:String?
}
struct WeatherReadout:Codable,Equatable,Sendable {
    let station:WeatherStation,observedAt:Date,fetchedAt:Date
    let temperatureC:Double?,observedCondition:String?,windSpeedMS:Double?,windDirection:String?,humidity:Double?
    let forecastAt:Date?,forecast:[WeatherForecastDay]
    let sunrise:Date?,sunset:Date?
    static let refreshInterval:TimeInterval=45*60,staleAfter:TimeInterval=2*3600,expireAfter:TimeInterval=24*3600
    static let shanghai=TimeZone(identifier:"Asia/Shanghai")!
    var city:String {station.city}
    private static var calendar:Calendar {var c=Calendar(identifier:.gregorian);c.timeZone=shanghai;return c}
    static func dayText(_ date:Date)->String{
        let c=calendar.dateComponents([.year,.month,.day],from:date)
        return String(format:"%04d-%02d-%02d",c.year ?? 0,c.month ?? 0,c.day ?? 0)
    }
    private static func clock(_ date:Date)->String {
        let c=calendar.dateComponents([.hour,.minute],from:date)
        return String(format:"%02d:%02d",c.hour ?? 0,c.minute ?? 0)
    }
    func valid(at now:Date)->Bool {
        station.isValid && observedAt<=now.addingTimeInterval(600) && fetchedAt<=now.addingTimeInterval(600)
            && now.timeIntervalSince(observedAt)<=Self.expireAfter && now.timeIntervalSince(fetchedAt)<=Self.expireAfter
    }
    func isStale(at now:Date)->Bool {now.timeIntervalSince(observedAt)>Self.staleAfter}
    func isNight(at date:Date)->Bool {
        if let sunrise,let sunset,Self.dayText(sunrise)==Self.dayText(date),Self.dayText(sunset)==Self.dayText(date),sunrise<sunset{
            return date<sunrise || date>=sunset
        }
        // Only a presentation fallback, not a source sunrise/sunset claim.
        let h=Self.calendar.component(.hour,from:date);return h<6 || h>=18
    }
    func todayForecast(at now:Date)->WeatherForecastDay? {
        guard let f=forecastAt,now.timeIntervalSince(f) >= -3600,now.timeIntervalSince(f)<=20*3600 else{return nil}
        return forecast.first(where:{$0.date==Self.dayText(now)})
    }
    func condition(at now:Date)->(text:String?,source:WeatherConditionSource){
        guard valid(at:now) else{return (nil,.unavailable)}
        if !isStale(at:now),let text=observedCondition{return (text,.observation)}
        if let today=todayForecast(at:now),let text=isNight(at:now) ? today.nightCondition:today.dayCondition {return(text,.forecast)}
        // Keep the older observation visibly marked by status; do not pretend it is current.
        if let text=observedCondition{return(text,.observation)}
        return (nil,.unavailable)
    }
    func conditionText(at now:Date)->String {
        let c=condition(at:now)
        return c.source == .forecast ? "预报："+(c.text ?? "暂无天气") : c.text ?? "暂无天气现象"
    }
    func scene(at now:Date)->WeatherScene {
        guard valid(at:now) else{return .unknown}
        let c=condition(at:now)
        // Never invent weather from temperature or a precipitation amount.
        // A stale wind observation cannot override a current forecast.
        return Self.scene(for:c.text,windSpeedMS:isStale(at:now) ? nil:windSpeedMS,dark:isNight(at:now))
    }
    static func scene(for condition:String?,windSpeedMS:Double?,dark:Bool)->WeatherScene {
        let text=condition ?? ""
        if ["雪","冰雹","冰粒"].contains(where:text.contains){return .snow}
        let noRain=["无雨","不下雨","非雨","未下雨"].contains(where:text.contains)
        if !noRain && (text.contains("雨") || text.contains("雷")){return .rain}
        if ["大风","风暴","沙尘","扬沙","强风"].contains(where:text.contains) || (windSpeedMS ?? 0)>=10.8{return .wind}
        if ["多云","阴","雾","霾","浮尘"].contains(where:text.contains){return .cloud}
        if text.contains("晴"){return dark ? .night:.sun}
        return .unknown
    }
    func rainLevel(at now:Date)->WeatherRainLevel {
        guard scene(at:now) == .rain else{return .none}
        return Self.rainLevel(for:condition(at:now).text)
    }
    static func rainLevel(for condition:String?)->WeatherRainLevel {
        let text=condition ?? ""
        if ["暴雨","大雨","强降雨"].contains(where:text.contains){return .heavy}
        if ["中雨","雷阵雨","阵雨"].contains(where:text.contains){return .medium}
        if ["小雨","毛毛雨","零星雨","微雨","细雨","雨","雷"].contains(where:text.contains){return .light}
        return .none
    }
    func status(at now:Date)->String {
        guard valid(at:now) else{return "中央气象台 · 暂无有效实况"}
        let t=(Self.dayText(observedAt)==Self.dayText(now) ? "":String(Self.dayText(observedAt).suffix(5))+" ")+Self.clock(observedAt)
        return (isStale(at:now) ? "较早观测 · ":"中央气象台 · ")+t
    }
    func temperatureText(at now:Date)->String {
        guard valid(at:now),let temperatureC else{return "—"}
        return String(format:"%.0f°",temperatureC)
    }
    func recommendedRefresh(at now:Date)->Date {
        let next=now.addingTimeInterval(Self.refreshInterval)
        return [sunrise,sunset,Self.calendar.dateInterval(of:.day,for:now)?.end,observedAt.addingTimeInterval(Self.staleAfter),observedAt.addingTimeInterval(Self.expireAfter)]
            .compactMap{$0}.filter{$0>now.addingTimeInterval(60)}.reduce(next,min)
    }
}

enum NMCWeatherError:Error {case invalidStation,invalidResponse,network,unavailable}
/// Parses only the bounded fields used by the official public NMC city page.
/// No raw weather documents, samples of real API responses or credentials ship.
enum NMCWeatherParser {
    private static let descriptions=["晴","多云","阴","阵雨","雷阵雨","雷阵雨伴冰雹","雨夹雪","小雨","中雨","大雨","暴雨","大暴雨","特大暴雨","阵雪","小雪","中雪","大雪","暴雪","雾","冻雨","沙尘暴","小到中雨","中到大雨","大到暴雨","暴雨到大暴雨","大暴雨到特大暴雨","小到中雪","中到大雪","大到暴雪","浮尘","扬沙","强沙尘暴"]
    static func number(_ object:Any?,_ range:ClosedRange<Double>)->Double? {
        let value:Double?
        if let n=object as? NSNumber,CFGetTypeID(n) != CFBooleanGetTypeID(){value=n.doubleValue}
        else if let s=object as? String,s.utf8.count<=14,!s.isEmpty,s.utf8.allSatisfy({(48...57).contains($0)||$0==45||$0==46}) {value=Double(s)}else{value=nil}
        guard let value,value.isFinite,range.contains(value) else{return nil};return value
    }
    static func word(_ object:Any?,limit:Int=36)->String? {
        guard let raw=object as? String else{return nil}
        let s=raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard WeatherStation.validText(s,limit),!["-","—","–","9999","999.9","N/A","null"].contains(s) else{return nil}
        return s
    }
    static func stamp(_ raw:Any?)->Date? {
        guard let raw=raw as? String,raw.count==16 || raw.count==19 else{return nil}
        let normalized=raw.replacingOccurrences(of:"T",with:" ")
        let f=DateFormatter();f.locale=Locale(identifier:"en_US_POSIX");f.calendar=Calendar(identifier:.gregorian);f.timeZone=WeatherReadout.shanghai
        f.dateFormat=normalized.count==16 ? "yyyy-MM-dd HH:mm":"yyyy-MM-dd HH:mm:ss";f.isLenient=false
        guard let date=f.date(from:normalized),f.string(from:date)==normalized else{return nil};return date
    }
    static func info(_ item:[String:Any])->String? {
        if let w=word(item["info"]){return w}
        if let n=number(item["img"],0...31),n.rounded()==n{return descriptions[Int(n)]}
        return nil
    }
    static func parse(_ bytes:Data,station:WeatherStation,at now:Date)throws->WeatherReadout {
        guard station.isValid,bytes.count<=524_288,let root=try JSONSerialization.jsonObject(with:bytes) as? [String:Any],number(root["code"],0...0)==0,
              let data=root["data"] as? [String:Any],let real=data["real"] as? [String:Any],let infoStation=real["station"] as? [String:Any],
              let code=infoStation["code"] as? String,code==station.code,
              let city=word(infoStation["city"]),let province=word(infoStation["province"]),
              let observed=stamp(real["publish_time"]),observed<=now.addingTimeInterval(600),now.timeIntervalSince(observed)<=WeatherReadout.expireAfter,
              let weather=real["weather"] as? [String:Any]
        else{throw NMCWeatherError.invalidResponse}
        let selected=WeatherStation(code:code,province:province,city:city)
        guard selected.isValid else{throw NMCWeatherError.invalidResponse}
        let temp=number(weather["temperature"],-90...60),condition=info(weather)
        guard temp != nil || condition != nil else{throw NMCWeatherError.unavailable}
        let wind=(real["wind"] as? [String:Any]) ?? [:],sun=(real["sunriseSunset"] as? [String:Any]) ?? [:]
        var forecastAt:Date?,days:[WeatherForecastDay]=[]
        if let p=data["predict"] as? [String:Any],let st=p["station"] as? [String:Any],st["code"] as? String==code,
           let date=stamp(p["publish_time"]),date<=now.addingTimeInterval(3600),now.timeIntervalSince(date)<=20*3600,
           let detail=p["detail"] as? [[String:Any]],detail.count<=14 {
            forecastAt=date
            var seen=Set<String>()
            for day in detail {
                guard let d=day["date"] as? String,stamp(d+" 00:00") != nil,seen.insert(d).inserted else{continue}
                let a=(day["day"] as? [String:Any])?["weather"] as? [String:Any] ?? [:]
                let b=(day["night"] as? [String:Any])?["weather"] as? [String:Any] ?? [:]
                let hi=number(a["temperature"],-90...60),lo=number(b["temperature"],-90...60)
                guard hi != nil || lo != nil || info(a) != nil || info(b) != nil else{continue}
                // Preserve source label and high/low values without rewriting forecasts.
                days.append(.init(date:d,highC:hi,lowC:lo,dayCondition:info(a),nightCondition:info(b)))
            }
            days.sort{$0.date<$1.date};days=Array(days.prefix(7))
        }
        return .init(station:selected,observedAt:observed,fetchedAt:now,temperatureC:temp,observedCondition:condition,
                     windSpeedMS:number(wind["speed"],0...120),windDirection:word(wind["direct"]),humidity:number(weather["humidity"],0...100),
                     forecastAt:forecastAt,forecast:days,sunrise:stamp(sun["sunrise"]),sunset:stamp(sun["sunset"]))
    }
}

/// Tracks intent, not the arrival order of concurrent city requests.
struct WeatherChoiceEpoch {
    private(set) var current=UUID()
    @discardableResult mutating func begin()->UUID{current=UUID();return current}
    func accepts(_ token:UUID)->Bool{token==current}
}

/// Validate response headers before consuming data, and cap the *decoded*
/// stream even when Content-Length is unknown or compression understates it.
enum WeatherResponseLimit {
    static let maximum=524_288
    static func validate(_ response:URLResponse)throws{
        guard let http=response as? HTTPURLResponse,http.statusCode==200,
              http.url?.scheme=="https",http.url?.host=="www.nmc.cn",
              http.expectedContentLength<=Int64(maximum) else{throw NMCWeatherError.invalidResponse}
    }
    static func collect<S:AsyncSequence>(_ stream:S,expectedLength:Int64 = -1)async throws->Data where S.Element==UInt8{
        guard expectedLength<=Int64(maximum) else{throw NMCWeatherError.invalidResponse}
        var result=Data()
        if expectedLength>0{result.reserveCapacity(Int(expectedLength))}
        for try await byte in stream{
            try Task.checkCancellation()
            guard result.count<maximum else{throw NMCWeatherError.invalidResponse}
            result.append(byte)
        }
        return result
    }
}

private final class NMCNoRedirect:NSObject,URLSessionTaskDelegate,@unchecked Sendable {
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping (URLRequest?)->Void){completionHandler(nil)}
}
/// Project policy: personal, non-commercial use of official publicly served city data.
/// The city web page calls these endpoints without a credential. It is not a
/// promised public API, and failure is represented honestly, not bypassed.
actor WeatherService {
    static let shared=WeatherService()
    private let session:URLSession
    private let defaults:UserDefaults
    private static let cacheKey="SunWidget.nmc.city-cache.v1"
    private var cache:[String:WeatherReadout]=[:]
    private var lastAttempt:[String:Date]=[:]
    private var pending:[String:Task<WeatherReadout?,Never>]=[:]
    private var provinceCache:(Date,[WeatherProvince])?
    private var stationCache:[String:(Date,[WeatherStation])]=[:]
    init(defaults:UserDefaults = .standard) {
        self.defaults=defaults
        let c=URLSessionConfiguration.ephemeral;c.timeoutIntervalForRequest=8;c.timeoutIntervalForResource=12
        c.httpShouldSetCookies=false;c.httpCookieStorage=nil;c.urlCredentialStorage=nil;c.urlCache=nil
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        session=URLSession(configuration:c,delegate:NMCNoRedirect(),delegateQueue:nil)
        if let data=defaults.data(forKey:Self.cacheKey),data.count<=131_072,
           let saved=try? JSONDecoder().decode([String:WeatherReadout].self,from:data),saved.count<=32{cache=saved}
    }
    private func bytes(path:String,stationCode:String?=nil)throws->URLRequest {
        guard ["/rest/weather","/rest/province/all"].contains(path) || (path.hasPrefix("/rest/province/") && WeatherProvince.validCode(String(path.dropFirst(15)))) else{throw NMCWeatherError.invalidStation}
        var c=URLComponents();c.scheme="https";c.host="www.nmc.cn";c.path=path
        if let stationCode {guard WeatherStation.validCode(stationCode) else{throw NMCWeatherError.invalidStation};c.queryItems=[.init(name:"stationid",value:stationCode)]}
        guard let url=c.url else{throw NMCWeatherError.invalidStation}
        var r=URLRequest(url:url);r.httpMethod="GET";r.setValue("application/json",forHTTPHeaderField:"Accept");return r
    }
    private static func fetched(_ request:URLRequest,session:URLSession)async throws->Data {
        let (stream,response)=try await session.bytes(for:request)
        // Explicitly cancel the underlying task on a rejected header,
        // overflow, cancellation or transport error. No whole-body .data(for:).
        defer{stream.task.cancel()}
        try WeatherResponseLimit.validate(response)
        return try await WeatherResponseLimit.collect(stream,expectedLength:response.expectedContentLength)
    }
    private func persist() {
        if cache.count>32 {let sorted=cache.values.sorted{$0.fetchedAt>$1.fetchedAt};cache=Dictionary(uniqueKeysWithValues:sorted.prefix(32).map{($0.station.code,$0)})}
        if let data=try? JSONEncoder().encode(cache),data.count<=131_072 {defaults.set(data,forKey:Self.cacheKey)}
    }
    func cached(station:WeatherStation,at now:Date=Date())->WeatherReadout? {
        guard station.isValid,let old=cache[station.code],old.station.code==station.code,old.valid(at:now) else{return nil};return old
    }
    func read(station:WeatherStation,at now:Date=Date())async->WeatherReadout? {
        guard station.isValid else{return nil}
        let old=cached(station:station,at:now)
        if let old,now.timeIntervalSince(old.fetchedAt)>=0,now.timeIntervalSince(old.fetchedAt)<WeatherReadout.refreshInterval{return old}
        if let task=pending[station.code]{
            if let fresh=await task.value,old==nil || fresh.observedAt>=old!.observedAt{return fresh}
            return old
        }
        if let attempt=lastAttempt[station.code],now.timeIntervalSince(attempt)>=0,now.timeIntervalSince(attempt)<900{return old}
        guard let r=try? bytes(path:"/rest/weather",stationCode:station.code) else{return old}
        lastAttempt[station.code]=now
        // Bound in-memory state by removing oldest attempts. User location not inferred.
        if lastAttempt.count>64{lastAttempt=Dictionary(uniqueKeysWithValues:lastAttempt.sorted{$0.value>$1.value}.prefix(64).map{($0.key,$0.value)})}
        let session=session
        let task=Task<WeatherReadout?,Never> {
            guard let data=try? await Self.fetched(r,session:session),let fresh=try? NMCWeatherParser.parse(data,station:station,at:now) else{return nil}
            return fresh
        }
        pending[station.code]=task
        let fresh=await task.value;pending.removeValue(forKey:station.code)
        if let fresh,old==nil || fresh.observedAt>=old!.observedAt {cache[station.code]=fresh;persist();return fresh}
        return old
    }
    func provinces()async throws->[WeatherProvince] {
        let now=Date();if let c=provinceCache,now.timeIntervalSince(c.0)<86400{return c.1}
        let data=try await Self.fetched(bytes(path:"/rest/province/all"),session:session)
        let list=try JSONDecoder().decode([WeatherProvince].self,from:data)
        guard (1...40).contains(list.count),list.allSatisfy(\.isValid),Set(list.map(\.code)).count==list.count else{throw NMCWeatherError.invalidResponse}
        provinceCache=(now,list);return list
    }
    func stations(in provinceCode:String)async throws->[WeatherStation] {
        guard WeatherProvince.validCode(provinceCode) else{throw NMCWeatherError.invalidStation}
        let now=Date();if let c=stationCache[provinceCode],now.timeIntervalSince(c.0)<86400{return c.1}
        let data=try await Self.fetched(bytes(path:"/rest/province/"+provinceCode),session:session)
        let list=try JSONDecoder().decode([WeatherStation].self,from:data)
        guard (1...512).contains(list.count),list.allSatisfy(\.isValid),Set(list.map(\.code)).count==list.count else{throw NMCWeatherError.invalidResponse}
        if stationCache.count>=40 {stationCache.removeAll(keepingCapacity:true)}
        stationCache[provinceCode]=(now,list);return list
    }
}
