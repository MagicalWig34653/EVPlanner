import EVCore

/// Aggregates frozen per-stop prices without currency conversion. A completely
/// unresolved stop invalidates both totals because `ClosedRange` cannot express
/// the honest unbounded upper end of that unknown cost.
public enum TripCostCalculator {
    public struct TripCost: Sendable, Equatable {
        public let total: Money?
        public let range: ClosedRange<Money>?
        public let perStop: [ChargingStopID: EffectivePrice]
        public let currencyConflict: Bool
        public let facts: [PlanExplanation.Fact]

        public init(total: Money?, range: ClosedRange<Money>?, perStop: [ChargingStopID: EffectivePrice], currencyConflict: Bool, facts: [PlanExplanation.Fact]) {
            self.total = total
            self.range = range
            self.perStop = perStop
            self.currencyConflict = currencyConflict
            self.facts = facts
        }
    }

    public static func total(for plan: [ChargingStopPlan]) -> TripCost {
        let perStop = Dictionary(plan.map { ($0.id, $0.effectivePrice) }, uniquingKeysWith: { _, latest in latest })
        guard let currency = plan.lazy.compactMap({ stop in
            stop.effectivePrice.amount?.currency ?? stop.effectivePrice.range?.lowerBound.currency
        }).first else {
            let empty = plan.isEmpty
            let facts = empty
                ? [fact("No stops were selected, so there is no cost to report.", rule: "noStops")]
                : plan.map { stop in
                    fact("Stop \(stop.id) cost is entirely unresolved and was excluded; no honest trip total or bounded range can be reported.", rule: "unresolvedStop(\(stop.id))")
                }
            return TripCost(
                total: nil, range: nil, perStop: perStop, currencyConflict: false,
                facts: facts
            )
        }

        var lower = Money(minorUnits: 0, currency: currency)
        var upper = lower
        var hasRange = false
        var conflict = false
        var unresolved = false
        var facts: [PlanExplanation.Fact] = []

        for stop in plan {
            if let amount = stop.effectivePrice.amount {
                guard amount.currency == currency else {
                    conflict = true
                    facts.append(fact("Stop \(stop.id) in \(amount.currency.raw) was excluded from the \(currency.raw) trip total because currencies cannot be mixed.", rule: "currencyConflict(\(stop.id))"))
                    continue
                }
                lower = (try? lower.adding(amount)) ?? lower
                upper = (try? upper.adding(amount)) ?? upper
            } else if let range = stop.effectivePrice.range {
                guard range.lowerBound.currency == currency, range.upperBound.currency == currency else {
                    conflict = true
                    facts.append(fact("Stop \(stop.id)'s range was excluded from the \(currency.raw) trip total because currencies cannot be mixed.", rule: "currencyConflict(\(stop.id))"))
                    continue
                }
                hasRange = true
                lower = (try? lower.adding(range.lowerBound)) ?? lower
                upper = (try? upper.adding(range.upperBound)) ?? upper
            } else {
                unresolved = true
                facts.append(fact("Stop \(stop.id) cost is entirely unresolved and was excluded; no honest trip total or bounded range can be reported.", rule: "unresolvedStop(\(stop.id))"))
            }
        }

        if unresolved {
            return TripCost(total: nil, range: nil, perStop: perStop, currencyConflict: conflict, facts: facts)
        }
        if hasRange {
            return TripCost(total: nil, range: lower...upper, perStop: perStop, currencyConflict: conflict, facts: facts)
        }
        return TripCost(total: lower, range: nil, perStop: perStop, currencyConflict: conflict, facts: facts)
    }

    private static func fact(_ statement: String, rule: String) -> PlanExplanation.Fact {
        PlanExplanation.Fact(stage: .priceResolution, statement: statement, appliedRule: rule)
    }
}
