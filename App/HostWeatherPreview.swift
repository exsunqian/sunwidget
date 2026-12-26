import Foundation
import Combine

/// App-only presentation cache. WeatherService remains the single weather
/// source and owns its 45-minute caching/15-minute network backoff.
@MainActor
final class HostWeatherPreview:ObservableObject {
    struct Status:Equatable {
        var reading:WeatherReadout?
        var loading=false
        var unavailable=false
        var updatedAt=Date.distantPast
    }
    static let shared=HostWeatherPreview(service:.shared)
    @Published private(set) var readings:[String:Status]=[:]
    private let cached:@Sendable (WeatherStation) async -> WeatherReadout?
    private let read:@Sendable (WeatherStation) async -> WeatherReadout?

    convenience init(service:WeatherService){
        self.init(cached:{await service.cached(station:$0)},read:{await service.read(station:$0)})
    }
    // Dependency injection enables deterministic tests without persistent data
    // or network; production initialization above always uses WeatherService.
    init(cached:@escaping @Sendable (WeatherStation) async -> WeatherReadout?,
         read:@escaping @Sendable (WeatherStation) async -> WeatherReadout?){
        self.cached=cached;self.read=read
    }
    func reading(for station:WeatherStation?,at now:Date=Date())->WeatherReadout? {
        guard let station,station.isValid,let r=readings[station.code]?.reading,
              r.station.code==station.code,r.valid(at:now) else{return nil}
        return r
    }
    func isLoading(_ station:WeatherStation?)->Bool{
        guard let station else{return false};return readings[station.code]?.loading==true
    }
    func isUnavailable(_ station:WeatherStation?)->Bool{
        guard let station else{return false};return readings[station.code]?.unavailable==true
    }
    func refresh(_ station:WeatherStation)async{
        let code=station.code
        guard station.isValid,!Task.isCancelled,readings[code]?.loading != true else{return}
        let old=reading(for:station)
        readings[code]=Status(reading:old,loading:true,updatedAt:Date())
        // Publish a valid disk-cache reading immediately while fetching if due.
        if let r=await cached(station),r.station.code==code,r.valid(at:Date()),
           old==nil || r.observedAt>=old!.observedAt{
            readings[code]?.reading=r
        }
        // Complete an admitted request even if a thumbnail disappears.
        // Otherwise its coalesced visible sibling could be stranded loading.
        let fresh=await read(station)
        // A failed refresh never erases a still-valid observation; the
        // existing readout marks its observation time and staleness.
        let previous=reading(for:station)
        if let r=fresh,r.station.code==code,r.valid(at:Date()),
           previous==nil || r.observedAt>=previous!.observedAt{
            readings[code]?.reading=r
        }else{readings[code]?.reading=previous}
        readings[code]?.loading=false
        readings[code]?.unavailable=reading(for:station)==nil
        readings[code]?.updatedAt=Date()
        // At most 64 recent presentation entries; never remove in-flight reads.
        // WeatherService separately owns the persistent, bounded 32-city cache.
        if readings.count>64{
            let removable=readings.filter{!$0.value.loading}.sorted{$0.value.updatedAt<$1.value.updatedAt}
            for item in removable.prefix(readings.count-64){readings.removeValue(forKey:item.key)}
        }
    }
    func refreshConfigured(_ stations:[WeatherStation])async{
        var seen=Set<String>()
        for station in stations where station.isValid && seen.insert(station.code).inserted{
            guard !Task.isCancelled else{return}
            await refresh(station)
        }
    }
}
