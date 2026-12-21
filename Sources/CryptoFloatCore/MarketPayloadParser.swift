import Foundation

enum MarketPayloadParser {
    static func kuCoinPrice(from data: Data) -> PriceData? {
        guard let json = jsonDictionary(from: data),
              json["code"] as? String == "200000",
              let payload = json["data"] as? [String: Any],
              let price = NumericValue.positiveDouble(from: payload["last"]) else {
            return nil
        }

        let change = NumericValue.finiteDouble(from: payload["changeRate"]).map { $0 * 100 }
        return PriceData(price: price, change24h: change, hasError: false)
    }

    static func binancePrice(from data: Data) -> PriceData? {
        guard let json = jsonDictionary(from: data),
              let price = NumericValue.positiveDouble(from: json["lastPrice"]) else {
            return nil
        }

        return PriceData(
            price: price,
            change24h: NumericValue.finiteDouble(from: json["priceChangePercent"]),
            hasError: false
        )
    }

    static func coinbasePrice(from data: Data) -> PriceData? {
        guard let json = jsonDictionary(from: data) else { return nil }
        return coinbasePrice(fromProduct: json)
    }

    static func coinbasePrices(
        from data: Data,
        productIDsBySymbol: [String: String]
    ) -> [String: PriceData] {
        guard let json = jsonDictionary(from: data),
              let products = json["products"] as? [[String: Any]] else {
            return [:]
        }

        var symbolsByProductID: [String: [String]] = [:]
        for (symbol, productID) in productIDsBySymbol {
            symbolsByProductID[productID.uppercased(), default: []].append(symbol)
        }

        var prices: [String: PriceData] = [:]
        for product in products {
            guard let productID = product["product_id"] as? String,
                  let symbols = symbolsByProductID[productID.uppercased()],
                  let price = coinbasePrice(fromProduct: product) else {
                continue
            }

            for symbol in symbols {
                prices[symbol] = price
            }
        }
        return prices
    }

    static func coinGeckoPrice(from data: Data, id: String) -> PriceData? {
        return coinGeckoPrices(from: data, idsBySymbol: [id: id])[id]
    }

    static func coinGeckoPrices(
        from data: Data,
        idsBySymbol: [String: String]
    ) -> [String: PriceData] {
        guard let json = jsonDictionary(from: data) else { return [:] }

        var prices: [String: PriceData] = [:]
        for (symbol, id) in idsBySymbol {
            guard let payload = json[id] as? [String: Any],
                  let price = NumericValue.positiveDouble(from: payload["usd"]) else {
                continue
            }

            prices[symbol] = PriceData(
                price: price,
                change24h: NumericValue.finiteDouble(from: payload["usd_24h_change"]),
                hasError: false
            )
        }
        return prices
    }

    static func kuCoinCandlePoints(from data: Data) -> [ChartPoint]? {
        guard let json = jsonDictionary(from: data),
              json["code"] as? String == "200000",
              let rows = json["data"] as? [[Any]] else {
            return nil
        }

        let points = rows.compactMap { row -> ChartPoint? in
            guard row.count > 2,
                  let time = NumericValue.positiveDouble(from: row[0]),
                  let price = NumericValue.positiveDouble(from: row[2]) else {
                return nil
            }
            return ChartPoint(time: time, price: price)
        }
        return SeriesUtilities.normalizedChartPoints(points)
    }

    static func binanceCandlePoints(from data: Data) -> [ChartPoint]? {
        guard let rows = try? JSONSerialization.jsonObject(with: data) as? [[Any]] else {
            return nil
        }

        let points = rows.compactMap { row -> ChartPoint? in
            guard row.count > 4,
                  let timeMilliseconds = NumericValue.positiveDouble(from: row[0]),
                  let price = NumericValue.positiveDouble(from: row[4]) else {
                return nil
            }
            return ChartPoint(time: timeMilliseconds / 1_000, price: price)
        }
        return SeriesUtilities.normalizedChartPoints(points)
    }

    static func coinbaseCandlePoints(from data: Data) -> [ChartPoint]? {
        guard let json = jsonDictionary(from: data),
              let rows = json["candles"] as? [[String: Any]] else {
            return nil
        }

        let points = rows.compactMap { row -> ChartPoint? in
            guard let time = NumericValue.positiveDouble(from: row["start"]),
                  let price = NumericValue.positiveDouble(from: row["close"]) else {
                return nil
            }
            return ChartPoint(time: time, price: price)
        }
        return SeriesUtilities.normalizedChartPoints(points)
    }

    static func coinGeckoMarketChartPoints(from data: Data) -> [ChartPoint]? {
        guard let json = jsonDictionary(from: data),
              let rows = json["prices"] as? [[Any]] else {
            return nil
        }

        let points = rows.compactMap { row -> ChartPoint? in
            guard row.count > 1,
                  let timeMilliseconds = NumericValue.positiveDouble(from: row[0]),
                  let price = NumericValue.positiveDouble(from: row[1]) else {
                return nil
            }
            return ChartPoint(time: timeMilliseconds / 1_000, price: price)
        }
        return SeriesUtilities.normalizedChartPoints(points)
    }

    private static func coinbasePrice(fromProduct payload: [String: Any]) -> PriceData? {
        guard let price = NumericValue.positiveDouble(from: payload["price"]) else {
            return nil
        }

        return PriceData(
            price: price,
            change24h: coinbasePercentage(from: payload["price_percentage_change_24h"]),
            hasError: false
        )
    }

    private static func coinbasePercentage(from value: Any?) -> Double? {
        if let rawString = value as? String {
            let trimmed = rawString.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleaned = trimmed.hasSuffix("%") ? String(trimmed.dropLast()) : trimmed
            return NumericValue.finiteDouble(from: cleaned)
        }
        return NumericValue.finiteDouble(from: value)
    }

    private static func jsonDictionary(from data: Data) -> [String: Any]? {
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}
