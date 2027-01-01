import Foundation

// Several publishers that become one. OpenCombine has `Zip` of these and neither `Merge` nor `CombineLatest`.

/// What a publisher made of others does with their values, for one that listens to it. All calls come under the lock of `Joint`.
private protocol Joining {
    associatedtype Output
    /// The value that there is to give away, and what is done when it is taken. It is only asked for when one is wanted.
    mutating func next() -> (value: Output, taken: () -> Void)
    var hasNext: Bool { get }
    /// Whether one that ended keeps the whole from going on.
    func isOver(afterEndOf upstream: Int, left: Int) -> Bool
}

private final class Joint<State: Joining, Failure: Error>: Subscription {
    typealias Output = State.Output
    private let lock = NSRecursiveLock()
    private var state: State
    private var downstream: AnySubscriber<Output, Failure>?
    private var upstreams: [Int: any Subscription] = [:], left: Int
    private var demand = Subscribers.Demand.none, isGiving = false, isEnding = false, isReady = false
    /// How much is asked of an upstream at its start, and again for each value that was given away: all at once where it does not matter how many come.
    private let isPatient: Bool
    private var wasAskedForAll = false
    init(_ state: State, count: Int, isPatient: Bool, _ downstream: AnySubscriber<Output, Failure>) { (self.state, left, self.isPatient, self.downstream) = (state, count, isPatient, downstream) }

    func begin(_ subscribes: [(Joint) -> Void]) {
        downstream?.receive(subscription: self)
        guard downstream != nil else { return }
        subscribes.forEach { $0(self) }
        lock.lock()
        isReady = true
        let isOver = isEnding
        lock.unlock()
        give()
        if isOver || subscribes.isEmpty { end(.finished) }
    }
    func came(_ subscription: any Subscription, _ index: Int) {
        lock.lock()
        let isWanted = downstream != nil
        if isWanted { upstreams[index] = subscription }
        let first = !isPatient || demand == .unlimited ? Subscribers.Demand.unlimited : .max(1)
        lock.unlock()
        if isWanted { subscription.request(first) } else { subscription.cancel() }
    }
    func came(_ change: (inout State) -> Void) {
        lock.lock()
        change(&state)
        lock.unlock()
        give()
    }
    /// Gives away what there is and what is wanted, one after the other: what is given may ask for more at once.
    private func give() {
        lock.lock()
        guard !isGiving else { return lock.unlock() }
        isGiving = true
        while demand > .none, let downstream, state.hasNext {
            let (value, taken) = state.next()
            demand -= 1
            lock.unlock()
            taken()
            let more = downstream.receive(value)
            lock.lock()
            demand += more
        }
        isGiving = false
        let isOver = isEnding && isReady && !state.hasNext
        lock.unlock()
        if isOver { end(.finished) }
    }
    func more(_ index: Int) {
        lock.lock()
        let upstream = upstreams[index]
        lock.unlock()
        upstream?.request(.max(1))
    }
    func request(_ more: Subscribers.Demand) {
        lock.lock()
        demand += more
        let all = isPatient && demand == .unlimited && !wasAskedForAll ? Array(upstreams.values) : []
        if demand == .unlimited { wasAskedForAll = true }
        lock.unlock()
        all.forEach { $0.request(.unlimited) }
        give()
    }
    func ended(_ completion: Subscribers.Completion<Failure>, _ index: Int) {
        if case .failure = completion { return end(completion) }
        lock.lock()
        upstreams[index] = nil
        left -= 1
        isEnding = isEnding || state.isOver(afterEndOf: index, left: left)
        let isOver = isEnding && isReady && !state.hasNext
        lock.unlock()
        if isOver { end(.finished) }
    }
    private func end(_ completion: Subscribers.Completion<Failure>) {
        lock.lock()
        let (told, others) = (downstream, Array(upstreams.values))
        (downstream, upstreams) = (nil, [:])
        lock.unlock()
        others.forEach { $0.cancel() }
        told?.receive(completion: completion)
    }
    func cancel() {
        lock.lock()
        let others = Array(upstreams.values)
        (downstream, upstreams) = (nil, [:])
        lock.unlock()
        others.forEach { $0.cancel() }
    }
}
extension Publisher {
    /// Listens for the whole, as its upstream `index`.
    fileprivate func join<State, Whole: Error>(_ joint: Joint<State, Whole>, _ index: Int, _ put: @escaping (inout State, Output, @escaping () -> Void) -> Void) where Failure == Whole {
        subscribe(AnySubscriber(receiveSubscription: { joint.came($0, index) }, receiveValue: { value in
            joint.came { put(&$0, value, { joint.more(index) }) }
            return .none
        }, receiveCompletion: { joint.ended($0, index) }))
    }
}

/// The values of all, as they come.
private struct Merging<Output>: Joining {
    var waiting: [(value: Output, taken: () -> Void)] = []
    var hasNext: Bool { !waiting.isEmpty }
    mutating func next() -> (value: Output, taken: () -> Void) { waiting.removeFirst() }
    func isOver(afterEndOf upstream: Int, left: Int) -> Bool { left == 0 }
}
private func merged<Output, Failure, S: Subscriber>(_ parts: [(Joint<Merging<Output>, Failure>, Int) -> Void], into subscriber: S) where S.Input == Output, S.Failure == Failure {
    Joint(Merging(), count: parts.count, isPatient: true, AnySubscriber(subscriber)).begin(parts.enumerated().map { index, part in { part($0, index) } })
}
/// The newest value of each, as soon as there is one of all.
private struct Latest<Output>: Joining {
    var values: [Any?], hasNext = false
    let make: ([Any?]) -> Output
    init(_ count: Int, _ make: @escaping ([Any?]) -> Output) { (values, self.make) = (Array(repeating: nil, count: count), make) }
    mutating func put(_ value: Any, _ index: Int) {
        values[index] = .some(value)
        hasNext = !values.contains { $0 == nil }
    }
    mutating func next() -> (value: Output, taken: () -> Void) {
        hasNext = false
        return (make(values), {})
    }
    /// One that ends without a value leaves the others nothing to go with.
    func isOver(afterEndOf upstream: Int, left: Int) -> Bool { left == 0 || values[upstream] == nil }
}
private func combined<Output, Failure, S: Subscriber>(_ parts: [(Joint<Latest<Output>, Failure>, Int) -> Void], into subscriber: S, _ make: @escaping ([Any?]) -> Output) where S.Input == Output, S.Failure == Failure {
    Joint(Latest(parts.count, make), count: parts.count, isPatient: false, AnySubscriber(subscriber)).begin(parts.enumerated().map { index, part in { part($0, index) } })
}
extension Publisher {
    fileprivate func merging(_ joint: Joint<Merging<Output>, Failure>, _ index: Int) { join(joint, index) { $0.waiting.append(($1, $2)) } }
    fileprivate func latest<Whole>(_ joint: Joint<Latest<Whole>, Failure>, _ index: Int) { join(joint, index) { state, value, _ in state.put(value, index) } }
}

extension Publishers {
    /// The values of any number of publishers of one kind, as they come.
    public struct MergeMany<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let publishers: [Upstream]
        public init(_ upstream: Upstream...) { publishers = upstream }
        public init<S: Swift.Sequence>(_ upstream: S) where Upstream == S.Element { publishers = Array(upstream) }
        public func receive<S: Subscriber>(subscriber: S) where Upstream.Failure == S.Failure, Upstream.Output == S.Input { merged(publishers.map { one in { one.merging($0, $1) } }, into: subscriber) }
        public func merge(with other: Upstream) -> MergeMany<Upstream> { MergeMany(publishers + [other]) }
    }
    /// The values of 2 publishers, as they come.
    public struct Merge<A: Publisher, B: Publisher>: Publisher where A.Failure == B.Failure, A.Output == B.Output {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A, b: B
        public init(_ a: A, _ b: B) { (self.a, self.b) = (a, b) }
        public func receive<S: Subscriber>(subscriber: S) where B.Failure == S.Failure, B.Output == S.Input { merged([a.merging, b.merging], into: subscriber) }
    }
    /// The values of 3 publishers, as they come.
    public struct Merge3<A: Publisher, B: Publisher, C: Publisher>: Publisher where A.Failure == B.Failure, A.Output == B.Output, B.Failure == C.Failure, B.Output == C.Output {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A, b: B, c: C
        public init(_ a: A, _ b: B, _ c: C) { (self.a, self.b, self.c) = (a, b, c) }
        public func receive<S: Subscriber>(subscriber: S) where C.Failure == S.Failure, C.Output == S.Input { merged([a.merging, b.merging, c.merging], into: subscriber) }
    }
    /// The values of 4 publishers, as they come.
    public struct Merge4<A: Publisher, B: Publisher, C: Publisher, D: Publisher>: Publisher where A.Failure == B.Failure, A.Output == B.Output, B.Failure == C.Failure, B.Output == C.Output, C.Failure == D.Failure, C.Output == D.Output {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A, b: B, c: C, d: D
        public init(_ a: A, _ b: B, _ c: C, _ d: D) { (self.a, self.b, self.c, self.d) = (a, b, c, d) }
        public func receive<S: Subscriber>(subscriber: S) where D.Failure == S.Failure, D.Output == S.Input { merged([a.merging, b.merging, c.merging, d.merging], into: subscriber) }
    }
    /// The values of 5 publishers, as they come.
    public struct Merge5<A: Publisher, B: Publisher, C: Publisher, D: Publisher, E: Publisher>: Publisher where A.Failure == B.Failure, A.Output == B.Output, B.Failure == C.Failure, B.Output == C.Output, C.Failure == D.Failure, C.Output == D.Output, D.Failure == E.Failure, D.Output == E.Output {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A, b: B, c: C, d: D, e: E
        public init(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E) { (self.a, self.b, self.c, self.d, self.e) = (a, b, c, d, e) }
        public func receive<S: Subscriber>(subscriber: S) where E.Failure == S.Failure, E.Output == S.Input { merged([a.merging, b.merging, c.merging, d.merging, e.merging], into: subscriber) }
    }
    /// The values of 6 publishers, as they come.
    public struct Merge6<A: Publisher, B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher>: Publisher where A.Failure == B.Failure, A.Output == B.Output, B.Failure == C.Failure, B.Output == C.Output, C.Failure == D.Failure, C.Output == D.Output, D.Failure == E.Failure, D.Output == E.Output, E.Failure == F.Failure, E.Output == F.Output {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A, b: B, c: C, d: D, e: E, f: F
        public init(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E, _ f: F) { (self.a, self.b, self.c, self.d, self.e, self.f) = (a, b, c, d, e, f) }
        public func receive<S: Subscriber>(subscriber: S) where F.Failure == S.Failure, F.Output == S.Input { merged([a.merging, b.merging, c.merging, d.merging, e.merging, f.merging], into: subscriber) }
    }
    /// The values of 7 publishers, as they come.
    public struct Merge7<A: Publisher, B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher, G: Publisher>: Publisher where A.Failure == B.Failure, A.Output == B.Output, B.Failure == C.Failure, B.Output == C.Output, C.Failure == D.Failure, C.Output == D.Output, D.Failure == E.Failure, D.Output == E.Output, E.Failure == F.Failure, E.Output == F.Output, F.Failure == G.Failure, F.Output == G.Output {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A, b: B, c: C, d: D, e: E, f: F, g: G
        public init(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E, _ f: F, _ g: G) { (self.a, self.b, self.c, self.d, self.e, self.f, self.g) = (a, b, c, d, e, f, g) }
        public func receive<S: Subscriber>(subscriber: S) where G.Failure == S.Failure, G.Output == S.Input { merged([a.merging, b.merging, c.merging, d.merging, e.merging, f.merging, g.merging], into: subscriber) }
    }
    /// The values of 8 publishers, as they come.
    public struct Merge8<A: Publisher, B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher, G: Publisher, H: Publisher>: Publisher where A.Failure == B.Failure, A.Output == B.Output, B.Failure == C.Failure, B.Output == C.Output, C.Failure == D.Failure, C.Output == D.Output, D.Failure == E.Failure, D.Output == E.Output, E.Failure == F.Failure, E.Output == F.Output, F.Failure == G.Failure, F.Output == G.Output, G.Failure == H.Failure, G.Output == H.Output {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A, b: B, c: C, d: D, e: E, f: F, g: G, h: H
        public init(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E, _ f: F, _ g: G, _ h: H) { (self.a, self.b, self.c, self.d, self.e, self.f, self.g, self.h) = (a, b, c, d, e, f, g, h) }
        public func receive<S: Subscriber>(subscriber: S) where H.Failure == S.Failure, H.Output == S.Input { merged([a.merging, b.merging, c.merging, d.merging, e.merging, f.merging, g.merging, h.merging], into: subscriber) }
    }
    /// The newest values of 2 publishers together, each time that one of them has another.
    public struct CombineLatest<A: Publisher, B: Publisher>: Publisher where A.Failure == B.Failure {
        public typealias Output = (A.Output, B.Output)
        public typealias Failure = A.Failure
        public let a: A, b: B
        public init(_ a: A, _ b: B) { (self.a, self.b) = (a, b) }
        public func receive<S: Subscriber>(subscriber: S) where B.Failure == S.Failure, S.Input == Output {
            combined([a.latest, b.latest], into: subscriber) { ($0[0] as! A.Output, $0[1] as! B.Output) }
        }
    }
    /// The newest values of 3 publishers together, each time that one of them has another.
    public struct CombineLatest3<A: Publisher, B: Publisher, C: Publisher>: Publisher where A.Failure == B.Failure, B.Failure == C.Failure {
        public typealias Output = (A.Output, B.Output, C.Output)
        public typealias Failure = A.Failure
        public let a: A, b: B, c: C
        public init(_ a: A, _ b: B, _ c: C) { (self.a, self.b, self.c) = (a, b, c) }
        public func receive<S: Subscriber>(subscriber: S) where C.Failure == S.Failure, S.Input == Output {
            combined([a.latest, b.latest, c.latest], into: subscriber) { ($0[0] as! A.Output, $0[1] as! B.Output, $0[2] as! C.Output) }
        }
    }
    /// The newest values of 4 publishers together, each time that one of them has another.
    public struct CombineLatest4<A: Publisher, B: Publisher, C: Publisher, D: Publisher>: Publisher where A.Failure == B.Failure, B.Failure == C.Failure, C.Failure == D.Failure {
        public typealias Output = (A.Output, B.Output, C.Output, D.Output)
        public typealias Failure = A.Failure
        public let a: A, b: B, c: C, d: D
        public init(_ a: A, _ b: B, _ c: C, _ d: D) { (self.a, self.b, self.c, self.d) = (a, b, c, d) }
        public func receive<S: Subscriber>(subscriber: S) where D.Failure == S.Failure, S.Input == Output {
            combined([a.latest, b.latest, c.latest, d.latest], into: subscriber) { ($0[0] as! A.Output, $0[1] as! B.Output, $0[2] as! C.Output, $0[3] as! D.Output) }
        }
    }
}
extension Publishers.MergeMany: Equatable where Upstream: Equatable {}
extension Publishers.Merge: Equatable where A: Equatable, B: Equatable {}
extension Publishers.Merge3: Equatable where A: Equatable, B: Equatable, C: Equatable {}
extension Publishers.Merge4: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable {}
extension Publishers.Merge5: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable, E: Equatable {}
extension Publishers.Merge6: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable, E: Equatable, F: Equatable {}
extension Publishers.Merge7: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable, E: Equatable, F: Equatable, G: Equatable {}
extension Publishers.Merge8: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable, E: Equatable, F: Equatable, G: Equatable, H: Equatable {}
extension Publishers.CombineLatest: Equatable where A: Equatable, B: Equatable {}
extension Publishers.CombineLatest3: Equatable where A: Equatable, B: Equatable, C: Equatable {}
extension Publishers.CombineLatest4: Equatable where A: Equatable, B: Equatable, C: Equatable, D: Equatable {}

extension Publisher {
    public func merge(with other: Self) -> Publishers.MergeMany<Self> { Publishers.MergeMany(self, other) }
    public func merge<P: Publisher>(with other: P) -> Publishers.Merge<Self, P> where Self.Failure == P.Failure, Self.Output == P.Output { Publishers.Merge(self, other) }
    public func merge<B: Publisher, C: Publisher>(with b: B, _ c: C) -> Publishers.Merge3<Self, B, C> where Self.Failure == B.Failure, Self.Output == B.Output, B.Failure == C.Failure, B.Output == C.Output { Publishers.Merge3(self, b, c) }
    public func merge<B: Publisher, C: Publisher, D: Publisher>(with b: B, _ c: C, _ d: D) -> Publishers.Merge4<Self, B, C, D> where Self.Failure == B.Failure, Self.Output == B.Output, B.Failure == C.Failure, B.Output == C.Output, C.Failure == D.Failure, C.Output == D.Output { Publishers.Merge4(self, b, c, d) }
    public func merge<B: Publisher, C: Publisher, D: Publisher, E: Publisher>(with b: B, _ c: C, _ d: D, _ e: E) -> Publishers.Merge5<Self, B, C, D, E> where Self.Failure == B.Failure, Self.Output == B.Output, B.Failure == C.Failure, B.Output == C.Output, C.Failure == D.Failure, C.Output == D.Output, D.Failure == E.Failure, D.Output == E.Output { Publishers.Merge5(self, b, c, d, e) }
    public func merge<B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher>(with b: B, _ c: C, _ d: D, _ e: E, _ f: F) -> Publishers.Merge6<Self, B, C, D, E, F> where Self.Failure == B.Failure, Self.Output == B.Output, B.Failure == C.Failure, B.Output == C.Output, C.Failure == D.Failure, C.Output == D.Output, D.Failure == E.Failure, D.Output == E.Output, E.Failure == F.Failure, E.Output == F.Output { Publishers.Merge6(self, b, c, d, e, f) }
    public func merge<B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher, G: Publisher>(with b: B, _ c: C, _ d: D, _ e: E, _ f: F, _ g: G) -> Publishers.Merge7<Self, B, C, D, E, F, G> where Self.Failure == B.Failure, Self.Output == B.Output, B.Failure == C.Failure, B.Output == C.Output, C.Failure == D.Failure, C.Output == D.Output, D.Failure == E.Failure, D.Output == E.Output, E.Failure == F.Failure, E.Output == F.Output, F.Failure == G.Failure, F.Output == G.Output { Publishers.Merge7(self, b, c, d, e, f, g) }
    public func merge<B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher, G: Publisher, H: Publisher>(with b: B, _ c: C, _ d: D, _ e: E, _ f: F, _ g: G, _ h: H) -> Publishers.Merge8<Self, B, C, D, E, F, G, H> where Self.Failure == B.Failure, Self.Output == B.Output, B.Failure == C.Failure, B.Output == C.Output, C.Failure == D.Failure, C.Output == D.Output, D.Failure == E.Failure, D.Output == E.Output, E.Failure == F.Failure, E.Output == F.Output, F.Failure == G.Failure, F.Output == G.Output, G.Failure == H.Failure, G.Output == H.Output { Publishers.Merge8(self, b, c, d, e, f, g, h) }
    public func combineLatest<P: Publisher>(_ other: P) -> Publishers.CombineLatest<Self, P> where Self.Failure == P.Failure { Publishers.CombineLatest(self, other) }
    public func combineLatest<P: Publisher, T>(_ other: P, _ transform: @escaping (Output, P.Output) -> T) -> Publishers.Map<Publishers.CombineLatest<Self, P>, T> where Self.Failure == P.Failure { Publishers.CombineLatest(self, other).map { transform($0.0, $0.1) } }
    public func combineLatest<P: Publisher, Q: Publisher>(_ publisher1: P, _ publisher2: Q) -> Publishers.CombineLatest3<Self, P, Q> where Self.Failure == P.Failure, P.Failure == Q.Failure { Publishers.CombineLatest3(self, publisher1, publisher2) }
    public func combineLatest<P: Publisher, Q: Publisher, T>(_ publisher1: P, _ publisher2: Q, _ transform: @escaping (Output, P.Output, Q.Output) -> T) -> Publishers.Map<Publishers.CombineLatest3<Self, P, Q>, T> where Self.Failure == P.Failure, P.Failure == Q.Failure { Publishers.CombineLatest3(self, publisher1, publisher2).map { transform($0.0, $0.1, $0.2) } }
    public func combineLatest<P: Publisher, Q: Publisher, R: Publisher>(_ publisher1: P, _ publisher2: Q, _ publisher3: R) -> Publishers.CombineLatest4<Self, P, Q, R> where Self.Failure == P.Failure, P.Failure == Q.Failure, Q.Failure == R.Failure { Publishers.CombineLatest4(self, publisher1, publisher2, publisher3) }
    public func combineLatest<P: Publisher, Q: Publisher, R: Publisher, T>(_ publisher1: P, _ publisher2: Q, _ publisher3: R, _ transform: @escaping (Output, P.Output, Q.Output, R.Output) -> T) -> Publishers.Map<Publishers.CombineLatest4<Self, P, Q, R>, T> where Self.Failure == P.Failure, P.Failure == Q.Failure, Q.Failure == R.Failure { Publishers.CombineLatest4(self, publisher1, publisher2, publisher3).map { transform($0.0, $0.1, $0.2, $0.3) } }
}
