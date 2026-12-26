import Foundation
import CoreLocation
import Combine

// Entirely opt-in. The system geocoder receives a coarse position only
// when the person presses the button; NMC never receives coordinates.
// Only the returned city/province candidate is exposed to the picker.
@MainActor
final class WeatherCityLocator:NSObject,ObservableObject,CLLocationManagerDelegate{
    struct City:Equatable{let province:String;let city:String}
    @Published private(set) var city:City?
    @Published private(set) var issue:String?
    @Published private(set) var busy=false
    private let manager=CLLocationManager()
    private let geocoder=CLGeocoder()
    private var pending=false
    override init(){
        super.init()
        manager.delegate=self
        manager.desiredAccuracy=kCLLocationAccuracyKilometer
    }
    func locate(){
        guard !busy else{return}
        pending=true;busy=true;issue=nil;city=nil
        switch manager.authorizationStatus{
        case .notDetermined:manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse,.authorizedAlways:manager.requestLocation()
        default:fail("没有定位权限；请手动选择城市")
        }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager:CLLocationManager){
        Task{@MainActor in
            guard self.pending else{return}
            switch self.manager.authorizationStatus{
            case .authorizedAlways,.authorizedWhenInUse:self.manager.requestLocation()
            case .denied,.restricted:self.fail("未获定位权限；请手动选择城市")
            default:break
            }
        }
    }
    nonisolated func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]){
        Task{@MainActor in
            guard self.pending else{return};self.pending=false
            self.manager.stopUpdatingLocation()
            guard let location=locations.last,location.horizontalAccuracy>=0 else{self.fail("当前无法定位；请手动选择城市");return}
            do{
                let marks=try await self.geocoder.reverseGeocodeLocation(location,preferredLocale:Locale(identifier:"zh_CN"))
                guard let mark=marks.first,let province=mark.administrativeArea,let city=mark.locality ?? mark.subAdministrativeArea else{
                    self.fail("暂时无法匹配城市；请手动选择");return
                }
                self.city=City(province:province,city:city);self.busy=false
            }catch{self.fail("系统城市查询失败；请手动选择")}
        }
    }
    nonisolated func locationManager(_ manager:CLLocationManager,didFailWithError error:Error){
        Task{@MainActor in if self.pending{self.fail("当前无法定位；请手动选择城市")}}
    }
    private func fail(_ message:String){pending=false;busy=false;manager.stopUpdatingLocation();issue=message}
    func cancel(){pending=false;busy=false;manager.stopUpdatingLocation();geocoder.cancelGeocode()}
}
