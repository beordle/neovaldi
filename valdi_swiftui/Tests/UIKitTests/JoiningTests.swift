import Combine
import Testing

/// What comes of publishers that are made one.
@Suite struct JoiningTests {
    private struct Failed: Error, Equatable {}
    @Test func valuesOfSeveralComeAsTheyAre() {
        let (a, b, c) = (PassthroughSubject<Int, Never>(), PassthroughSubject<Int, Never>(), PassthroughSubject<Int, Never>())
        var got: [Int] = [], ends = 0
        let all = [Publishers.Merge3(a, b, c).sink(receiveCompletion: { _ in ends += 1 }, receiveValue: { got.append($0) })]
        a.send(1); b.send(2); c.send(3); a.send(4)
        b.send(completion: .finished)
        #expect(got == [1, 2, 3, 4] && ends == 0)
        a.send(completion: .finished); c.send(5); c.send(completion: .finished)
        #expect(got == [1, 2, 3, 4, 5] && ends == 1)
        all.forEach { $0.cancel() }
        let many = Publishers.MergeMany([Just(1), Just(2)]).collect().sink { got = $0 }
        #expect(got == [1, 2])
        let none = Publishers.MergeMany([Just<Int>]()).sink(receiveCompletion: { _ in ends += 1 }, receiveValue: { _ in })
        #expect(ends == 2)
        _ = (many, none)
    }
    @Test func oneThatWantsFewGetsFewAndLosesNone() {
        var got: [Int] = [], held: (any Subscription)?
        [1, 2, 3].publisher.merge(with: [4, 5].publisher).subscribe(AnySubscriber(receiveSubscription: { held = $0 }, receiveValue: { got.append($0); return .none }, receiveCompletion: { _ in got.append(0) }))
        #expect(got == [])
        held?.request(.max(2))
        #expect(got.count == 2)
        held?.request(.max(1))
        #expect(got.count == 3)
        held?.request(.unlimited)
        #expect(got.last == 0 && got.dropLast().sorted() == [1, 2, 3, 4, 5])
    }
    @Test func theNewestOfEachAreGivenTogether() {
        let name = CurrentValueSubject<String, Failed>("a"), number = PassthroughSubject<Int?, Failed>()
        var got: [String] = [], end: Subscribers.Completion<Failed>?
        let one = name.combineLatest(number) { "\($0)\($1 ?? 0)" }.sink(receiveCompletion: { end = $0 }, receiveValue: { got.append($0) })
        #expect(got == [])
        number.send(nil); name.send("b"); number.send(2)
        #expect(got == ["a0", "b0", "b2"])
        number.send(completion: .finished); name.send("c")
        #expect(got.last == "c2" && end == nil)
        name.send(completion: .failure(Failed()))
        #expect(end == .failure(Failed()))
        // Without a value of one there is never any.
        let two = Publishers.CombineLatest3(Just(1), Empty<Int, Never>(), PassthroughSubject<Int, Never>()).sink(receiveCompletion: { _ in got = ["over"] }, receiveValue: { _ in })
        #expect(got == ["over"])
        _ = (one, two)
    }
    @Test func nothingComesAfterItWasCancelled() {
        let a = PassthroughSubject<Int, Never>(), b = PassthroughSubject<Int, Never>()
        var got = 0
        let one = a.merge(with: b).sink { got += $0 }, two = Publishers.CombineLatest(a, b).sink { got += $0.0 + $0.1 }
        a.send(1); one.cancel(); two.cancel(); a.send(5); b.send(5)
        #expect(got == 1)
    }
}
