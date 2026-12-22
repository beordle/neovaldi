#pragma once

#include <functional>

class SkExecutor {
public:
    virtual ~SkExecutor() = default;
    virtual void add(std::function<void()> fn) {
        if (fn) fn();
    }
};
