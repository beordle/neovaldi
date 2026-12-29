import Foundation

/// Something that fingers do to a view, and what is to happen then.
@MainActor @preconcurrency public protocol Gesture<Value> {
    associatedtype Value
    associatedtype Body: Gesture
    var body: Body { get }
    static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value>
}
extension Gesture where Value == Body.Value {
    public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> { BodyRecognizer(gesture, context) }
}
extension Gesture where Body == Never { public var body: Never { fatalError("\(Self.self) has no body") } }
extension Never: Gesture {
    public static func _makeRecognizer(_ gesture: Never, _ context: _GestureContext) -> _Recognizer<Never> {}
}
extension Gesture {
    nonisolated public func onChanged(_ action: @escaping (Value) -> Void) -> _ChangedGesture<Self> where Value: Equatable { _ChangedGesture(base: self, action: action) }
    nonisolated public func onEnded(_ action: @escaping (Value) -> Void) -> _EndedGesture<Self> { _EndedGesture(base: self, action: action) }
    nonisolated public func map<T>(_ body: @escaping (Value) -> T) -> _MapGesture<Self, T> { _MapGesture(base: self, transform: body) }
    public func updating<State>(_ state: GestureState<State>, body: @escaping (Value, inout State, inout Transaction) -> Void) -> GestureStateGesture<Self, State> {
        GestureStateGesture(base: self, state: state, body: body)
    }
    nonisolated public func simultaneously<Other: Gesture>(with other: Other) -> SimultaneousGesture<Self, Other> { SimultaneousGesture(self, other) }
    public func sequenced<Other: Gesture>(before other: Other) -> SequenceGesture<Self, Other> { SequenceGesture(self, other) }
    nonisolated public func exclusively<Other: Gesture>(before other: Other) -> ExclusiveGesture<Self, Other> { ExclusiveGesture(self, other) }
}

@frozen nonisolated public struct AnyGesture<Value>: Gesture {
    public typealias Body = Never
    private let gesture: any Gesture<Value>
    public init<T: Gesture>(_ gesture: T) where T.Value == Value { self.gesture = gesture }
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> { AnyRecognizer(gesture.gesture, context) { ($0 as! Self).gesture } }
}

// MARK: What is done while a gesture goes on, and after it

nonisolated public struct _ChangedGesture<Base: Gesture>: Gesture where Base.Value: Equatable {
    public typealias Value = Base.Value
    public typealias Body = Never
    let base: Base
    let action: (Value) -> Void
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> {
        var last: Value?
        return ActionRecognizer(gesture, Base._makeRecognizer(gesture.base, context), base: \.base) { gesture, phase in
            guard case .active(let value) = phase else { return last = nil }
            guard value != last else { return }
            last = value
            // What moves under a finger goes on as fast as that did, with an animation that follows.
            withTransaction(\.tracksVelocity, true) { gesture.action(value) }
        }
    }
}
nonisolated public struct _EndedGesture<Base: Gesture>: Gesture {
    public typealias Value = Base.Value
    public typealias Body = Never
    let base: Base
    let action: (Value) -> Void
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> {
        ActionRecognizer(gesture, Base._makeRecognizer(gesture.base, context), base: \.base) { gesture, phase in if case .ended(let value) = phase { gesture.action(value) } }
    }
}
nonisolated public struct _MapGesture<Base: Gesture, Value>: Gesture {
    public typealias Body = Never
    let base: Base
    let transform: (Base.Value) -> Value
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> { MapRecognizer(gesture, context) }
}

/// A value for as long as a gesture goes on; then it is what it was before.
@propertyWrapper public struct GestureState<Value>: DynamicProperty {
    private let initial: Value
    fileprivate let reset: (Value, inout Transaction) -> Void
    private var location: Location<Value>?
    public init(wrappedValue: Value) { self.init(wrappedValue: wrappedValue, resetTransaction: Transaction()) }
    public init(initialValue: Value) { self.init(wrappedValue: initialValue) }
    public init(wrappedValue: Value, resetTransaction: Transaction) { self.init(wrappedValue: wrappedValue) { _, transaction in transaction = resetTransaction } }
    public init(initialValue: Value, resetTransaction: Transaction) { self.init(wrappedValue: initialValue, resetTransaction: resetTransaction) }
    public init(wrappedValue: Value, reset: @escaping (Value, inout Transaction) -> Void) {
        initial = wrappedValue
        self.reset = reset
    }
    public init(initialValue: Value, reset: @escaping (Value, inout Transaction) -> Void) { self.init(wrappedValue: initialValue, reset: reset) }
    public var wrappedValue: Value { MainActor.assumeIsolated { UncheckedBox(location?.read() ?? initial) }.value }
    public var projectedValue: GestureState<Value> { self }

    @MainActor fileprivate func change(tracksVelocity: Bool = false, _ body: (inout Value, inout Transaction) -> Void) {
        guard let location else { return }
        var value = location.read(), transaction = Transaction()
        transaction.tracksVelocity = tracksVelocity
        body(&value, &transaction)
        withTransaction(transaction) { location.write(value) }
    }
    @MainActor fileprivate func goBack() {
        change { value, transaction in
            reset(value, &transaction)
            value = initial
        }
    }
}
extension GestureState where Value: ExpressibleByNilLiteral {
    public init(resetTransaction: Transaction = Transaction()) { self.init(wrappedValue: nil, resetTransaction: resetTransaction) }
    public init(reset: @escaping (Value, inout Transaction) -> Void) { self.init(wrappedValue: nil, reset: reset) }
}
extension GestureState: @unchecked Sendable where Value: Sendable {}
extension GestureState: BuiltinDynamicProperty {
    mutating func bind(_ slot: inout AnyObject?, _ node: _ViewNode) {
        let location = slot as? Location<Value> ?? Location(initial)
        slot = location
        self.location = location
    }
}

nonisolated public struct GestureStateGesture<Base: Gesture, State>: Gesture {
    public typealias Value = Base.Value
    public typealias Body = Never
    public var base: Base
    public var state: GestureState<State>
    public var body: (Value, inout State, inout Transaction) -> Void
    public init(base: Base, state: GestureState<State>, body: @escaping (Value, inout State, inout Transaction) -> Void) {
        (self.base, self.state, self.body) = (base, state, body)
    }
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> {
        var isChanged = false
        return ActionRecognizer(gesture, Base._makeRecognizer(gesture.base, context), base: \.base) { gesture, phase in
            if case .active(let value) = phase {
                isChanged = true
                gesture.state.change(tracksVelocity: true) { gesture.body(value, &$0, &$1) }
            } else if isChanged {
                isChanged = false
                gesture.state.goBack()
            }
        }
    }
}

// MARK: Several gestures

nonisolated public struct SimultaneousGesture<First: Gesture, Second: Gesture>: Gesture {
    public typealias Body = Never
    public struct Value {
        public var first: First.Value?
        public var second: Second.Value?
    }
    public var first: First
    public var second: Second
    public init(_ first: First, _ second: Second) { (self.first, self.second) = (first, second) }
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> { SimultaneousRecognizer(gesture, context) }
}
extension SimultaneousGesture.Value: Sendable where First.Value: Sendable, Second.Value: Sendable {}
extension SimultaneousGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {}
extension SimultaneousGesture.Value: Hashable where First.Value: Hashable, Second.Value: Hashable {}

nonisolated public struct SequenceGesture<First: Gesture, Second: Gesture>: Gesture {
    public typealias Body = Never
    public enum Value {
        case first(First.Value)
        case second(First.Value, Second.Value?)
    }
    public var first: First
    public var second: Second
    public init(_ first: First, _ second: Second) { (self.first, self.second) = (first, second) }
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> { SequenceRecognizer(gesture, context) }
}
extension SequenceGesture.Value: Sendable where First.Value: Sendable, Second.Value: Sendable {}
extension SequenceGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {}

nonisolated public struct ExclusiveGesture<First: Gesture, Second: Gesture>: Gesture {
    public typealias Body = Never
    public enum Value {
        case first(First.Value)
        case second(Second.Value)
    }
    public var first: First
    public var second: Second
    public init(_ first: First, _ second: Second) { (self.first, self.second) = (first, second) }
    @MainActor public static func _makeRecognizer(_ gesture: Self, _ context: _GestureContext) -> _Recognizer<Value> { ExclusiveRecognizer(gesture, context) }
}
extension ExclusiveGesture.Value: Sendable where First.Value: Sendable, Second.Value: Sendable {}
extension ExclusiveGesture.Value: Equatable where First.Value: Equatable, Second.Value: Equatable {}
