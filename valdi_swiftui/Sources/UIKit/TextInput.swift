/// What a keyboard on the screen has keys for.
public enum UIKeyboardType: Int, Sendable {
    case `default` = 0, asciiCapable, numbersAndPunctuation, URL, numberPad, phonePad, namePhonePad, emailAddress, decimalPad, twitter, webSearch, asciiCapableNumberPad
    public static let alphabet = UIKeyboardType.asciiCapable
}
/// Which letters the keyboard makes capital by itself.
public enum UITextAutocapitalizationType: Int, Sendable { case none = 0, words, sentences, allCharacters }
/// What a text is for the user, by the names that a browser fills it in by. Those that it has none for are not among them.
public struct UITextContentType: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let name = UITextContentType(rawValue: "name"), namePrefix = UITextContentType(rawValue: "honorific-prefix"), givenName = UITextContentType(rawValue: "given-name")
    public static let middleName = UITextContentType(rawValue: "additional-name"), familyName = UITextContentType(rawValue: "family-name"), nameSuffix = UITextContentType(rawValue: "honorific-suffix")
    public static let nickname = UITextContentType(rawValue: "nickname"), jobTitle = UITextContentType(rawValue: "organization-title"), organizationName = UITextContentType(rawValue: "organization")
    public static let fullStreetAddress = UITextContentType(rawValue: "street-address"), streetAddressLine1 = UITextContentType(rawValue: "address-line1"), streetAddressLine2 = UITextContentType(rawValue: "address-line2")
    public static let addressCity = UITextContentType(rawValue: "address-level2"), addressState = UITextContentType(rawValue: "address-level1"), sublocality = UITextContentType(rawValue: "address-level3")
    public static let countryName = UITextContentType(rawValue: "country-name"), postalCode = UITextContentType(rawValue: "postal-code")
    public static let telephoneNumber = UITextContentType(rawValue: "tel"), emailAddress = UITextContentType(rawValue: "email"), URL = UITextContentType(rawValue: "url")
    public static let username = UITextContentType(rawValue: "username"), password = UITextContentType(rawValue: "password"), newPassword = UITextContentType(rawValue: "new-password")
    public static let oneTimeCode = UITextContentType(rawValue: "one-time-code")
    public static let creditCardNumber = UITextContentType(rawValue: "cc-number"), creditCardName = UITextContentType(rawValue: "cc-name"), creditCardGivenName = UITextContentType(rawValue: "cc-given-name")
    public static let creditCardMiddleName = UITextContentType(rawValue: "cc-additional-name"), creditCardFamilyName = UITextContentType(rawValue: "cc-family-name")
    public static let creditCardExpiration = UITextContentType(rawValue: "cc-exp"), creditCardExpirationMonth = UITextContentType(rawValue: "cc-exp-month"), creditCardExpirationYear = UITextContentType(rawValue: "cc-exp-year")
    public static let creditCardSecurityCode = UITextContentType(rawValue: "cc-csc"), creditCardType = UITextContentType(rawValue: "cc-type")
    public static let birthdate = UITextContentType(rawValue: "bday"), birthdateDay = UITextContentType(rawValue: "bday-day"), birthdateMonth = UITextContentType(rawValue: "bday-month"), birthdateYear = UITextContentType(rawValue: "bday-year")
}
