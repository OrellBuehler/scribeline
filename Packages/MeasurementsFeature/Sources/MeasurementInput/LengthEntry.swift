public struct LengthEntry: Equatable, Sendable {
    private var typedText = ""
    private var chosenUnit: LengthUnit
    private let decimalSeparator: String
    public private(set) var reading: LaserReading?

    public init(tenthsOfMillimetre: Int? = nil, unit: LengthUnit, decimalSeparator: String) {
        chosenUnit = unit
        self.decimalSeparator = decimalSeparator
        if let tenthsOfMillimetre {
            typedText = unit.text(tenthsOfMillimetre: tenthsOfMillimetre, decimalSeparator: decimalSeparator)
        }
    }

    public var text: String {
        get { typedText }
        set {
            guard newValue != typedText else { return }
            typedText = newValue
            reading = nil
        }
    }

    public var unit: LengthUnit {
        get { chosenUnit }
        set {
            chosenUnit = newValue
            if let reading { take(reading) }
        }
    }

    public var result: Result<Int, LengthParseError> {
        Result { () throws(LengthParseError) in
            try LengthParser.tenthsOfMillimetre(from: typedText, defaultUnit: chosenUnit)
        }
    }

    public mutating func take(_ reading: LaserReading) {
        typedText = chosenUnit.text(
            tenthsOfMillimetre: reading.tenthsOfMillimetre,
            decimalSeparator: decimalSeparator
        )
        self.reading = reading
    }
}

extension LengthUnit {
    public func text(tenthsOfMillimetre: Int, decimalSeparator: String) -> String {
        let whole = tenthsOfMillimetre / self.tenthsOfMillimetre
        var rest = tenthsOfMillimetre % self.tenthsOfMillimetre
        guard rest > 0 else { return "\(whole)" }
        var step = self.tenthsOfMillimetre
        var decimals = ""
        while rest > 0 {
            step /= 10
            decimals += "\(rest / step)"
            rest %= step
        }
        return "\(whole)\(decimalSeparator)\(decimals)"
    }
}
