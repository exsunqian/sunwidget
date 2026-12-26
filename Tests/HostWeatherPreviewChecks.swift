import Foundation

private actor MockWeather {
    var final: [String:WeatherReadout]=[:]
    var saved: [String:WeatherReadout]=[:]
    var calls: [String:Int]=[:]
    var cacheCalls:[String:Int]=[:]
    func reset(code:String,cache:WeatherReadout?,result:WeatherReadout?){
        final[code]=result;saved[code]=cache
    }
    func cache(_ station:WeatherStation)->WeatherReadout?{
        cacheCalls[station.code,default:0]+=1
        return saved[station.code]
    }
    func read(_ station:WeatherStation)async->WeatherReadout?{
        calls[station.code,default:0]+=1
        try? await Task.sleep(nanoseconds:80_000_000)
        return final[station.code]
    }
    func count(_ station:WeatherStation)->Int{calls[station.code,default:0]}
}
@main @MainActor struct HostWeatherPreviewChecks {
    static var count=0
    static func expect(_ label:String,_ good:Bool){guard good else{fatalError(label)};count+=1}
    static func model(_ station:WeatherStation,now:Date,age:TimeInterval=30,temp:Double=4.5,condition:String?="晴")->WeatherReadout{
        .init(station:station,observedAt:now.addingTimeInterval(-age),fetchedAt:now,temperatureC:temp,
              observedCondition:condition,windSpeedMS:1,windDirection:nil,humidity:nil,
              forecastAt:nil,forecast:[],sunrise:nil,sunset:nil)
    }
    static func main()async{
        let now=Date(),station=WeatherStation(code:"AA001",province:"测试省",city:"测试甲"),
                other=WeatherStation(code:"AA002",province:"测试省",city:"测试乙"),
                invalid=WeatherStation(code:"../",province:"测试省",city:"错误")
        let fresh=model(station,now:now),b=model(other,now:now,temp:19,condition:"中雨")
        let mock=MockWeather()
        let host=HostWeatherPreview(cached:{await mock.cache($0)},read:{await mock.read($0)})
        await mock.reset(code:station.code,cache:nil,result:fresh)
        expect("no station no preview",host.reading(for:nil)==nil)
        await host.refreshConfigured([])
        await host.refresh(invalid)
        expect("unconfigured and invalid no entries",host.readings.isEmpty)
        let a=Task{@MainActor in await host.refresh(station)}
        let c=Task{@MainActor in await host.refresh(station)}
        await a.value;await c.value
        let calls=await mock.count(station)
        expect("concurrent duplicate reads coalesce",calls==1)
        expect("same station preview exact readout",host.reading(for:station)==fresh)
        expect("loading exits",!host.isLoading(station) && !host.isUnavailable(station))
        expect("other station not populated",host.reading(for:other)==nil)
        await mock.reset(code:other.code,cache:nil,result:b)
        await host.refreshConfigured([station,station,other,other])
        let ca=await mock.count(station),cb=await mock.count(other)
        expect("foreground duplicate station codes once",ca==2 && cb==1)
        expect("temperature and rain scene remain station-specific",host.reading(for:station)?.temperatureC==4.5 && host.reading(for:other)?.rainLevel(at:now) == .medium)
        await mock.reset(code:station.code,cache:nil,result:nil)
        await host.refresh(station)
        expect("failure preserves valid reading",host.reading(for:station)==fresh && !host.isUnavailable(station))
        await mock.reset(code:station.code,cache:nil,result:b)
        await host.refresh(station)
        expect("mismatched result cannot replace station",host.reading(for:station)==fresh)
        let stale=model(station,now:now,age:3*3600)
        let host2=HostWeatherPreview(cached:{await mock.cache($0)},read:{await mock.read($0)})
        await mock.reset(code:station.code,cache:stale,result:nil)
        let loading=Task{@MainActor in await host2.refresh(station)}
        for _ in 0..<25{
            if host2.reading(for:station) != nil{break}
            try? await Task.sleep(nanoseconds:1_000_000)
        }
        expect("cache available without waiting for fresh request",host2.reading(for:station)==stale)
        await loading.value
        expect("cached stale preserved with label",host2.reading(for:station)?.status(at:now).contains("较早观测")==true)
        expect("expired cache not displayed",host2.reading(for:station,at:now.addingTimeInterval(25*3600))==nil)
        let host3=HostWeatherPreview(cached:{await mock.cache($0)},read:{await mock.read($0)})
        await mock.reset(code:station.code,cache:model(station,now:now,age:25*3600),result:b)
        await host3.refresh(station)
        expect("expired cache and cross-city result unavailable",host3.reading(for:station)==nil && host3.isUnavailable(station))
        await mock.reset(code:station.code,cache:nil,result:fresh)
        await host3.refresh(station)
        expect("recovery replaces unavailable state",host3.reading(for:station)==fresh && !host3.isUnavailable(station))
        print("APP WEATHER PREVIEW: \(count) PASS")
    }
}
