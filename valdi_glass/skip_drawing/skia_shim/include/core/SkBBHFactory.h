#pragma once

#include "include/core/SkRect.h"
#include "include/core/SkRefCnt.h"
#include <vector>

class SkBBoxHierarchy : public SkRefCnt {
public:
    virtual void insert(const SkRect rects[], int N) = 0;
    virtual void search(const SkRect& query, std::vector<int>* results) const = 0;
};

class SkipSimpleRTree final : public SkBBoxHierarchy {
public:
    void insert(const SkRect rects[], int N) override {
        _rects.assign(rects, rects + (N > 0 ? N : 0));
    }
    void search(const SkRect& query, std::vector<int>* results) const override {
        if (!results) return;
        results->clear();
        for (size_t i = 0; i < _rects.size(); ++i) {
            if (_rects[i].intersects(query)) {
                results->push_back(static_cast<int>(i));
            }
        }
    }

private:
    std::vector<SkRect> _rects;
};

class SkRTreeFactory {
public:
    sk_sp<SkBBoxHierarchy> operator()() const {
        return sk_make_sp<SkipSimpleRTree>();
    }
};
