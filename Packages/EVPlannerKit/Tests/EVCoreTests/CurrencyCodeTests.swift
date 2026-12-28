import Testing
@testable import EVCore

@Suite("CurrencyCode value semantics")
struct CurrencyCodeTests {
    @Test func equalRawCodesAreEqualAndHashTogether() {
        let eur = CurrencyCode(raw: "EUR")
        var codes: Set<CurrencyCode> = [eur]
        codes.insert(CurrencyCode(raw: "EUR"))

        #expect(eur == CurrencyCode(raw: "EUR"))
        #expect(eur != CurrencyCode(raw: "CHF"))
        #expect(codes.count == 1)
    }
}
