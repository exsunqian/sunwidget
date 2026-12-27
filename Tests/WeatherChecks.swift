import Foundation

// Synthetic fixture, never a persisted real network response. Calendar/shape
// checks are deterministic and do not rely on the internet or current clock.
@main struct WeatherChecks {
    static var passes=0
    static func expect(_ label:String,_ good:Bool){guard good else{fatalError(label)};passes+=1}
    static func reject(_ label:String,_ f:()throws->Void){do{try f();fatalError(label)}catch{passes+=1}}
    static func fixture(info:Any="-",img:Any="9999",station:String="Abc12",observed:String="2026-06-14 10:20",predictStation:String="Abc12",forecastAt:String="2026-06-14 08:00",temp:Any=24.6,wind:Any=2.0)->Data {
        let real:[String:Any]=["station":["code":station,"city":"测试城市","province":"测试省"],
                                "weather":["temperature":temp,"info":info,"img":img,"humidity":57],"publish_time":observed,
                                "wind":["direct":"东北风","speed":wind],"sunriseSunset":["sunrise":"2026-06-14 05:10","sunset":"2026-06-14 19:20"]]
        let detail:[[String:Any]]=[
            ["date":"2026-06-14","day":["weather":["info":"中雨","temperature":"28"]],"night":["weather":["info":"晴","temperature":"18"]]],
            ["date":"2026-06-15","day":["weather":["info":"多云","temperature":"25"]],"night":["weather":["info":"阴","temperature":"20"]]]]
        let predict:[String:Any]=["station":["code":predictStation],"publish_time":forecastAt,"detail":detail]
        let node:[String:Any]=["code":0,"data":["real":real,"predict":predict]]
        return try! JSONSerialization.data(withJSONObject:node)
    }
    // An on-demand synthetic stream: it can prove the iterator is no longer
    // consumed after the cap rather than pre-buffering an oversized fixture.
    final class ByteCounter {var requested=0}
    struct CountedBytes:AsyncSequence {
        typealias Element=UInt8
        let length:Int,counter:ByteCounter
        struct AsyncIterator:AsyncIteratorProtocol{
            let length:Int,counter:ByteCounter
            mutating func next()async->UInt8?{
                guard counter.requested<length else{return nil}
                counter.requested+=1;return 65
            }
        }
        func makeAsyncIterator()->AsyncIterator{.init(length:length,counter:counter)}
    }
    static func main() async throws {
        let limit=WeatherResponseLimit.maximum
        let exactCounter=ByteCounter()
        let exact=try await WeatherResponseLimit.collect(CountedBytes(length:limit,counter:exactCounter))
        expect("exact body cap allowed",exact.count==limit && exactCounter.requested==limit)
        for declared in [-1,1,limit]{
            let count=ByteCounter()
            do{
                _=try await WeatherResponseLimit.collect(CountedBytes(length:limit*4,counter:count),expectedLength:Int64(declared))
                fatalError("oversized streaming response should reject")
            }catch{
                expect("stop at first overflow even unknown/falsely small length",count.requested==limit+1)
            }
        }
        let before=ByteCounter()
        do{
            _=try await WeatherResponseLimit.collect(CountedBytes(length:limit,counter:before),expectedLength:Int64(limit+1))
            fatalError("declared oversized response should reject")
        }catch{expect("reject header before any body",before.requested==0)}
        func header(_ url:String,_ code:Int,_ length:String)->HTTPURLResponse {
            HTTPURLResponse(url:URL(string:url)!,statusCode:code,httpVersion:"HTTP/1.1",headerFields:["Content-Length":length])!
        }
        try WeatherResponseLimit.validate(header("https://www.nmc.cn/rest/weather",200,String(limit)))
        passes+=1
        reject("header oversize before body"){try WeatherResponseLimit.validate(header("https://www.nmc.cn/rest/weather",200,String(limit+1)))}
        reject("retain no insecure scheme"){try WeatherResponseLimit.validate(header("http://www.nmc.cn/rest/weather",200,"12"))}
        reject("retain official host only"){try WeatherResponseLimit.validate(header("https://example.com/rest/weather",200,"12"))}
        reject("retain status rejection"){try WeatherResponseLimit.validate(header("https://www.nmc.cn/rest/weather",302,"12"))}
        var epoch=WeatherChoiceEpoch()
        let provinceA=epoch.begin(),provinceB=epoch.begin()
        expect("out-of-order old province response rejected",!epoch.accepts(provinceA) && epoch.accepts(provinceB))
        let locating=epoch.begin(),manualCity=epoch.begin()
        expect("manual city supersedes location and prior province",!epoch.accepts(locating) && !epoch.accepts(provinceB) && epoch.accepts(manualCity))
        let dismissed=epoch.begin()
        expect("disable or dismissal invalidates all requests",!epoch.accepts(manualCity) && epoch.accepts(dismissed))

        let city=WeatherStation(code:"Abc12",province:"测试省",city:"测试城市"),now=NMCWeatherParser.stamp("2026-06-14 11:00")!
        let model=try NMCWeatherParser.parse(fixture(),station:city,at:now)
        expect("observation temperature retained",model.temperatureC==24.6 && model.temperatureText(at:now)=="25°")
        expect("missing phenomenon explicitly forecast",model.observedCondition==nil && model.condition(at:now).source == .forecast && model.conditionText(at:now)=="预报：中雨")
        expect("forecast rain level distinct",model.scene(at:now) == .rain && model.rainLevel(at:now) == .medium)
        expect("official day and night dates",model.todayForecast(at:now)?.highC==28 && model.todayForecast(at:now)?.lowC==18)
        expect("actual sunrise sunset determine scene",!model.isNight(at:now) && model.isNight(at:NMCWeatherParser.stamp("2026-06-14 20:00")!))
        let noForecast=try NMCWeatherParser.parse(fixture(predictStation:"Other"),station:city,at:now); expect("missing condition no unsupported forecast",noForecast.scene(at:now) == .unknown)
        let observed=try NMCWeatherParser.parse(fixture(info:"大雨",img:"9"),station:city,at:now)
        expect("actual phenomenon overrides forecast",observed.condition(at:now).source == .observation && observed.scene(at:now) == .rain && observed.rainLevel(at:now) == .heavy)
        let knownCode=try NMCWeatherParser.parse(fixture(img:14),station:city,at:now)
        expect("native weather code fallback",knownCode.observedCondition=="小雪" && knownCode.scene(at:now) == .snow)
        expect("stale observation clearly marked",observed.isStale(at:now.addingTimeInterval(3*3600)) && observed.status(at:now.addingTimeInterval(3*3600)).contains("较早观测"))
        let expired=now.addingTimeInterval(25*3600)
        expect("expired weather not shown as current",!observed.valid(at:expired) && observed.scene(at:expired) == .unknown && observed.temperatureText(at:expired)=="—")
        expect("cached refresh bounded",model.recommendedRefresh(at:now)>now && model.recommendedRefresh(at:now)<=now.addingTimeInterval(45*60))
        for (label,scene,level) in [("小雨",WeatherScene.rain,WeatherRainLevel.light),("中雨",.rain,.medium),("大雨",.rain,.heavy),("小到中雨",.rain,.medium),("中到大雨",.rain,.heavy),("暴雨",.rain,.heavy),("晴",.sun,.none),("多云",.cloud,.none),("暴雪",.snow,.none),("大风",.wind,.none),("暂无",.unknown,.none),("无雨",.unknown,.none)]{
            expect("weather scene \(label)",WeatherReadout.scene(for:label,windSpeedMS:nil,dark:false)==scene)
            if scene == .rain{expect("rain level \(label)",WeatherReadout.rainLevel(for:label)==level)}
        }
        expect("clear night",WeatherReadout.scene(for:"晴",windSpeedMS:3,dark:true) == .night)
        expect("wind threshold",WeatherReadout.scene(for:"晴",windSpeedMS:10.8,dark:false) == .wind)
        expect("exact date rejects invalid overflow",NMCWeatherParser.stamp("2026-02-29 10:00")==nil && NMCWeatherParser.stamp("2026-06-14T24:00")==nil)
        expect("sentinels booleans not numbers",NMCWeatherParser.number(9999,-90...60)==nil && NMCWeatherParser.number(true,0...100)==nil && NMCWeatherParser.number("9999",0...100)==nil)
        expect("station selection strict alphanumeric",city.isValid && WeatherStation.hangzhou.isValid && !WeatherStation(code:"x/../",province:"P",city:"X").isValid)
        reject("wrong returned station"){_=try NMCWeatherParser.parse(fixture(station:"Wrong"),station:city,at:now)}
        reject("expired observation rejected"){_=try NMCWeatherParser.parse(fixture(observed:"2026-06-12 11:00"),station:city,at:now)}
        reject("future observation rejected"){_=try NMCWeatherParser.parse(fixture(observed:"2026-06-14 12:30"),station:city,at:now)}
        reject("missing actual temp and phenomenon not faked"){_=try NMCWeatherParser.parse(fixture(temp:"9999"),station:city,at:now)}
        reject("invalid public province rejects arbitrary URL") { _=try JSONDecoder().decode(WeatherProvince.self,from:Data("{\"code\":7,\"name\":\"X\"}".utf8)) }
        print("WEATHER: \(passes) PASS")
    }
}
