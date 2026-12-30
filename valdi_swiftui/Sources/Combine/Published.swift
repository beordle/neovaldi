import OpenCombine

/// A property of an object that tells of each new value, before it has it.
@propertyWrapper public struct Published<Value> {
    fileprivate final class Place {
        var value: Value
        /// There since somebody asked for the publisher.
        var subject: CurrentValueSubject<Value, Never>?
        weak var object: AnyObject? { didSet { id = object.map(ObjectIdentifier.init) } }
        /// Still says which it was when that is gone.
        private var id: ObjectIdentifier?
        /// What is assigned to the property for as long as that is there.
        var assigned: Set<AnyCancellable> = []
        init(_ value: Value) { self.value = value }
        deinit { if let id { ObjectPublishers.propertyWent(of: id) } }
        func set(_ new: Value) {
            if let object { ObjectPublishers.known(of: object)?.send() }
            subject?.send(new)
            value = new
        }
    }
    private let place: Place

    public init(wrappedValue: Value) { place = Place(wrappedValue) }
    public init(initialValue: Value) { place = Place(initialValue) }

    public struct Publisher: OpenCombine.Publisher {
        public typealias Output = Value
        public typealias Failure = Never
        fileprivate let place: Place
        public func receive<S: Subscriber>(subscriber: S) where S.Input == Value, S.Failure == Never {
            let subject = place.subject ?? CurrentValueSubject(place.value)
            place.subject = subject
            subject.receive(subscriber: subscriber)
        }
    }
    public var projectedValue: Publisher { mutating get { Publisher(place: place) } set { newValue.place.assigned.forEach { $0.store(in: &place.assigned) } } }

    @available(*, unavailable, message: "@Published is only available on properties of classes")
    public var wrappedValue: Value { get { fatalError() } set { fatalError() } }

    public static subscript<Object: AnyObject>(_enclosingInstance object: Object, wrapped wrapped: ReferenceWritableKeyPath<Object, Value>, storage storage: ReferenceWritableKeyPath<Object, Self>) -> Value {
        get { object[keyPath: storage].place.value }
        set {
            let place = object[keyPath: storage].place
            place.object = object
            place.set(newValue)
        }
    }
    /// The property knows its object also where only something assigned sets it.
    public static subscript<Object: AnyObject>(_enclosingInstance object: Object, projected projected: ReferenceWritableKeyPath<Object, Publisher>, storage storage: ReferenceWritableKeyPath<Object, Self>) -> Publisher {
        get {
            let place = object[keyPath: storage].place
            place.object = object
            return Publisher(place: place)
        }
        set { object[keyPath: storage].projectedValue = newValue }
    }
}
extension Published: @unchecked Sendable where Value: Sendable {}

extension Publisher where Failure == Never {
    /// Sets the property to each new value, for as long as that is there.
    public func assign(to published: inout Published<Output>.Publisher) {
        let place = published.place
        sink { [weak place] in place?.set($0) }.store(in: &place.assigned)
    }
}
