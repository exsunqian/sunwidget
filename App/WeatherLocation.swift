import Foundation
import CoreLocation
import Combine

// Entirely opt-in. A fresh manager + request ID for each deliberate search
// prevents callbacks queued by an old permission/geocoder request from
// updating a newer city choice. NMC never receives coordinates.
@MainActor
final class WeatherCityLocator:NSObject,ObservableObject,CLLocationManagerDelegate{
    struct City:Equatable{let province:String;let city:String;let requestID:UUID}
    @Published private(set) var city:City?
    @Published private(set) var issue:String?
    @Published private(set) var busy=false
    private var manager:CLLocationManager?
    private var geocoder:CLGeocoder?
    private var requestID:UUID?
    private var requestingLocation=false
    func locate(requestID:UUID){
        cancel()
        self.requestID=requestID;busy=true;issue=nil;city=nil
        let newManager=CLLocationManager()
        manager=newManager
        newManager.desiredAccuracy=kCLLocationAccuracyKilometer
        newManager.delegate=self
        switch newManager.authorizationStatus{
        case .notDetermined:newManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse,.authorizedAlways:requestLocation(newManager)
        default:fail("没有定位权限；请手动选择城市",id:requestID)
        }
    }
    private func requestLocation(_ manager:CLLocationManager){
        guard self.manager === manager,requestID != nil,!requestingLocation,geocoder==nil else{return}
        requestingLocation=true;manager.requestLocation()
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager:CLLocationManager){
        let identity=ObjectIdentifier(manager)
        Task{@MainActor in
            guard let live=self.manager,ObjectIdentifier(live)==identity,let id=self.requestID else{return}
            switch live.authorizationStatus{
            case .authorizedAlways,.authorizedWhenInUse:self.requestLocation(live)
            case .denied,.restricted:self.fail("未获定位权限；请手动选择城市",id:id)
            default:break
            }
        }
    }
    nonisolated func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]){
        let identity=ObjectIdentifier(manager)
        Task{@MainActor in
            guard let live=self.manager,ObjectIdentifier(live)==identity,let id=self.requestID,
                  self.requestingLocation,self.geocoder==nil else{return}
            live.stopUpdatingLocation()
            self.requestingLocation=false
            guard let location=locations.last,location.horizontalAccuracy>=0 else{self.fail("当前无法定位；请手动选择城市",id:id);return}
            let g=CLGeocoder();self.geocoder=g
            do{
                let marks=try await g.reverseGeocodeLocation(location,preferredLocale:Locale(identifier:"zh_CN"))
                guard self.requestID==id,self.geocoder === g else{return}
                guard let mark=marks.first,let province=mark.administrativeArea,let city=mark.locality ?? mark.subAdministrativeArea else{
                    self.fail("暂时无法匹配城市；请手动选择",id:id);return
                }
                self.finish()
                self.city=City(province:province,city:city,requestID:id)
            }catch{
                guard self.requestID==id,self.geocoder === g else{return}
                self.fail("系统城市查询失败；请手动选择",id:id)
            }
        }
    }
    nonisolated func locationManager(_ manager:CLLocationManager,didFailWithError error:Error){
        let identity=ObjectIdentifier(manager)
        Task{@MainActor in
            guard let live=self.manager,ObjectIdentifier(live)==identity,self.requestingLocation,let id=self.requestID else{return}
            self.fail("当前无法定位；请手动选择城市",id:id)
        }
    }
    private func fail(_ message:String,id:UUID){
        guard requestID==id else{return};finish();issue=message
    }
    private func finish(){
        requestID=nil;requestingLocation=false;busy=false
        manager?.delegate=nil;manager?.stopUpdatingLocation();manager=nil
        geocoder?.cancelGeocode();geocoder=nil
    }
    func cancel(){finish();city=nil;issue=nil}
}
