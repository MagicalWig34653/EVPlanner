import Foundation

// The Fixtures directory is copied as a SwiftPM resource, so fixture values
// used by compiled tests live in Support while the requested fixture source
// remains alongside the copied resources as documentation.
enum GoingElectricFixtures {
    static let wrapped = Data(#"""
    {"chargelocations":[
      {"ge_id":"999000001","name":"Central Garage","coordinates":{"lat":48.1351,"lng":11.5820},"address":{"street":"Example 1","postcode":"80331","city":"Munich","country":"DE"},"operator":"Munich Energy GmbH","network":"Example Network","url":"//www.goingelectric.de/stromtankstellen/999000001","chargepoints":[{"type":"Typ2","power":22,"count":2},{"type":"FuturePlug","power":350,"count":1}],"openinghours":{"24/7":true},"barrierfree":true,"verified":true},
      {"ge_id":"999000002","name":"Office Charger","coordinates":{"lat":48.1451,"lng":11.5920},"address":{"city":"Munich","country":"DE"},"operator":"Acme Charge","network":null,"url":"//www.goingelectric.de/stromtankstellen/999000002","chargepoints":[{"type":"CHAdeMO","power":50,"count":1}],"barrierfree":false,"verified":false}
    ]}
    """#.utf8)
    static let bareArray = Data(#"""
    [{"ge_id":999000003,"name":"Array Station","coordinates":{"lat":48.13,"lng":11.58},"operator":"Array Operator","url":"//www.goingelectric.de/stromtankstellen/999000003","chargepoints":[{"type":"Typ2","power":11,"count":1}],"openinghours":{"24/7":true},"barrierfree":true,"verified":true}]
    """#.utf8)
    static let invalidCoordinate = Data(#"""
    {"ge_id":"bad-coordinate","name":"Invalid","coordinates":{"lat":91,"lng":11.58},"operator":"Invalid Operator","chargepoints":[]}
    """#.utf8)
    static let malformed = Data(#"{"chargelocations":[{"ge_id":"broken"}"#.utf8)
}
