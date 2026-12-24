#include "valdi_glass_host/EngineThreadQueue.hpp"

#include <gtest/gtest.h>

#include <atomic>
#include <thread>
#include <vector>

using Valdi::DispatchFunction;
using valdi_glass::host::EngineThreadQueue;

TEST(EngineThreadQueue, RunsWorkInOrderOnlyWhenDrained) {
    auto queue = Valdi::makeShared<EngineThreadQueue>();
    std::vector<int> ran;
    queue->dispatch(new DispatchFunction([&] { ran.push_back(1); }), false);
    queue->dispatch(new DispatchFunction([&] { ran.push_back(2); }), false);
    EXPECT_TRUE(ran.empty());
    EXPECT_EQ(queue->drain(), 2u);
    EXPECT_EQ(ran, (std::vector<int>{1, 2}));
    EXPECT_EQ(queue->drain(), 0u);
}

TEST(EngineThreadQueue, WorkQueuedByWorkWaitsForTheNextDrain) {
    auto queue = Valdi::makeShared<EngineThreadQueue>();
    int ran = 0;
    queue->dispatch(new DispatchFunction([&] {
                        queue->dispatch(new DispatchFunction([&] { ++ran; }), false);
                    }),
                    false);
    EXPECT_EQ(queue->drain(), 1u);
    EXPECT_EQ(ran, 0);
    EXPECT_EQ(queue->drain(), 1u);
    EXPECT_EQ(ran, 1);
}

TEST(EngineThreadQueue, TheEngineThreadRunsItsSynchronousWorkAtOnce) {
    auto queue = Valdi::makeShared<EngineThreadQueue>();
    int ran = 0;
    queue->dispatch(new DispatchFunction([&] { ++ran; }), true);
    EXPECT_EQ(ran, 1);
    queue->shutdown();
    queue->dispatch(new DispatchFunction([&] { ++ran; }), true);
    EXPECT_EQ(ran, 2);
}

TEST(EngineThreadQueue, AnotherThreadsSynchronousWorkRunsOnTheEngineThreadBeforeItReturns) {
    std::atomic<int> wakes = 0;
    auto queue = Valdi::makeShared<EngineThreadQueue>([&] { ++wakes; });
    std::thread::id ranOn;
    std::atomic<bool> returned = false;
    bool ranBeforeReturning = false;
    std::thread other([&] {
        bool ran = false;
        queue->dispatch(new DispatchFunction([&] {
                            ranOn = std::this_thread::get_id();
                            ran = true;
                        }),
                        true);
        ranBeforeReturning = ran;
        returned = true;
    });
    while (!returned) {
        queue->drain();
        std::this_thread::yield();
    }
    other.join();
    EXPECT_TRUE(ranBeforeReturning);
    EXPECT_EQ(ranOn, std::this_thread::get_id());
    EXPECT_EQ(wakes, 1);
}

// Joining a thread that waits for the engine thread is what tearing the runtime down does.
TEST(EngineThreadQueue, ShuttingDownLetsAWaitingThreadGo) {
    std::atomic<bool> queued = false;
    auto queue = Valdi::makeShared<EngineThreadQueue>([&] { queued = true; });
    std::atomic<int> ran = 0;
    std::thread other([&] {
        queue->dispatch(new DispatchFunction([&] { ++ran; }), true);
        queue->dispatch(new DispatchFunction([&] { ++ran; }), true);
        queue->dispatch(new DispatchFunction([&] { ++ran; }), false);
    });
    while (!queued) {
        std::this_thread::yield();
    }
    queue->shutdown();
    other.join();
    EXPECT_EQ(queue->drain(), 0u);
    EXPECT_EQ(ran, 0);
}

TEST(EngineThreadQueue, WorkThatShutsTheQueueDownIsTheLastToRun) {
    auto queue = Valdi::makeShared<EngineThreadQueue>();
    int ran = 0;
    queue->dispatch(new DispatchFunction([&] { queue->shutdown(); }), false);
    queue->dispatch(new DispatchFunction([&] { ++ran; }), false);
    EXPECT_EQ(queue->drain(), 1u);
    EXPECT_EQ(ran, 0);
}
