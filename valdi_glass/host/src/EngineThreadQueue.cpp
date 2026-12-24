#include "valdi_glass_host/EngineThreadQueue.hpp"

#include <utility>

namespace valdi_glass::host {

EngineThreadQueue::EngineThreadQueue(Valdi::Function<void()> wake) : _wake(std::move(wake)) {}

EngineThreadQueue::~EngineThreadQueue() {
    shutdown();
}

void EngineThreadQueue::dispatch(Valdi::DispatchFunction* function, bool sync) {
    std::unique_ptr<Valdi::DispatchFunction> owned(function);
    if (owned == nullptr) {
        return;
    }
    if (sync && std::this_thread::get_id() == _engineThread) {
        (*owned)();
        return;
    }
    auto task = std::make_shared<Task>();
    task->function = std::move(owned);
    {
        std::lock_guard<std::mutex> lock(_mutex);
        if (_shutdown) {
            return;
        }
        _tasks.push_back(task);
    }
    if (_wake) {
        _wake();
    }
    if (sync) {
        std::unique_lock<std::mutex> lock(_mutex);
        _finished.wait(lock, [&task] { return task->finished; });
    }
}

size_t EngineThreadQueue::drain() {
    size_t left;
    {
        std::lock_guard<std::mutex> lock(_mutex);
        left = _tasks.size();
    }
    size_t ran = 0;
    // One at a time, so that a task that shuts the queue down stops the ones after it.
    for (; left > 0; --left) {
        std::shared_ptr<Task> task;
        {
            std::lock_guard<std::mutex> lock(_mutex);
            if (_tasks.empty()) {
                break;
            }
            task = std::move(_tasks.front());
            _tasks.pop_front();
        }
        (*task->function)();
        finish(*task);
        ++ran;
    }
    return ran;
}

void EngineThreadQueue::shutdown() {
    std::deque<std::shared_ptr<Task>> dropped;
    {
        std::lock_guard<std::mutex> lock(_mutex);
        _shutdown = true;
        dropped.swap(_tasks);
    }
    for (const auto& task : dropped) {
        finish(*task);
    }
}

// What the task holds is let go of first: a thread that waits for it may then rely on that.
void EngineThreadQueue::finish(Task& task) {
    task.function.reset();
    {
        std::lock_guard<std::mutex> lock(_mutex);
        task.finished = true;
    }
    _finished.notify_all();
}

} // namespace valdi_glass::host
