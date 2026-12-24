#pragma once

#include "valdi_core/cpp/Interfaces/IMainThreadDispatcher.hpp"

#include <condition_variable>
#include <cstddef>
#include <deque>
#include <memory>
#include <mutex>
#include <thread>

namespace valdi_glass::host {

// The work waiting for the engine thread, for a host whose platform has no queue of its own that
// the session could drain. The thread that creates it is the engine thread.
//
// A synchronous dispatch from another thread returns once the engine thread has run the work, or
// once the queue is shut down, without it: whoever tears a session down waits for the runtime's
// threads, so none of them may be left waiting for the engine thread in turn.
class EngineThreadQueue final : public Valdi::IMainThreadDispatcher {
public:
    // `wake` is called after work was queued, on the thread that queued it and with no lock held:
    // for a platform that has to ask for the step that drains the queue.
    explicit EngineThreadQueue(Valdi::Function<void()> wake = {});
    ~EngineThreadQueue() override;

    void dispatch(Valdi::DispatchFunction* function, bool sync) override;

    // Runs what was queued before the call, on the engine thread. Returns how much of it ran.
    size_t drain();

    // Drops what is queued, and takes nothing more except what the engine thread dispatches
    // synchronously, which needs no queue.
    void shutdown();

private:
    struct Task {
        std::unique_ptr<Valdi::DispatchFunction> function;
        bool finished = false;
    };

    void finish(Task& task);

    const std::thread::id _engineThread = std::this_thread::get_id();
    const Valdi::Function<void()> _wake;
    std::mutex _mutex;
    std::condition_variable _finished;
    std::deque<std::shared_ptr<Task>> _tasks;
    bool _shutdown = false;
};

} // namespace valdi_glass::host
