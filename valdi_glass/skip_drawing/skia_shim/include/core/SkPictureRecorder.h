#pragma once

#include "include/core/SkCanvas.h"
#include "include/core/SkPicture.h"
#include <memory>

class SkPictureRecorder {
public:
    SkPictureRecorder() = default;

    SkCanvas* beginRecording(const SkRect& bounds) {
        _bounds = bounds;
        _canvas = std::make_unique<SkCanvas>(bounds);
        return _canvas.get();
    }

    SkCanvas* beginRecording(SkScalar width, SkScalar height) {
        return beginRecording(SkRect::MakeWH(width, height));
    }

    SkCanvas* getRecordingCanvas() { return _canvas.get(); }

    sk_sp<SkPicture> finishRecordingAsPicture() {
        if (!_canvas) {
            return sk_make_sp<SkPicture>(_bounds, std::vector<SkipDrawCmd>{});
        }
        auto cmds = _canvas->takeCommands();
        _canvas.reset();
        return sk_make_sp<SkPicture>(_bounds, std::move(cmds));
    }

private:
    SkRect _bounds = SkRect::MakeEmpty();
    std::unique_ptr<SkCanvas> _canvas;
};
