/// What a keyboard on the screen has keys for.
public enum UIKeyboardType: Int, Sendable {
    case `default` = 0, asciiCapable, numbersAndPunctuation, URL, numberPad, phonePad, namePhonePad, emailAddress, decimalPad, twitter, webSearch, asciiCapableNumberPad
    public static let alphabet = UIKeyboardType.asciiCapable
}
/// What a text is for the user. Only what changes how it is typed here is among them.
public struct UITextContentType: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let telephoneNumber = UITextContentType(rawValue: "tel"), emailAddress = UITextContentType(rawValue: "email"), URL = UITextContentType(rawValue: "url")
    public static let username = UITextContentType(rawValue: "username"), password = UITextContentType(rawValue: "password"), newPassword = UITextContentType(rawValue: "new-password")
    public static let oneTimeCode = UITextContentType(rawValue: "one-time-code"), postalCode = UITextContentType(rawValue: "postal-code"), creditCardNumber = UITextContentType(rawValue: "cc-number")
}
