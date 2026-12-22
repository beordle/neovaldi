#pragma once

#include "include/core/SkImage.h"
#include "include/core/SkMatrix.h"
#include "include/core/SkPaint.h"
#include "include/core/SkPath.h"
#include "include/core/SkRect.h"
#include "include/core/SkRefCnt.h"
#include "include/core/SkTextBlob.h"
#include <vector>

class SkCanvas;

enum class SkipDrawOpKind : uint8_t {
    Save,
    SaveLayer,
    Restore,
    Concat,
    ClipRect,
    ClipPath,
    DrawRect,
    DrawPath,
    DrawImageRect,
    DrawTextBlob,
};

struct SkipDrawCmd {
    SkipDrawOpKind kind = SkipDrawOpKind::Save;
    SkRect rect = SkRect::MakeEmpty();
    SkRect srcRect = SkRect::MakeEmpty();
    SkMatrix matrix;
    SkPaint paint;
    bool hasPaint = false;
    SkPath path;
    sk_sp<SkImage> image;
    sk_sp<SkTextBlob> textBlob;
    SkPoint point{};
};

class SkPicture : public SkRefCnt {
public:
    SkPicture(const SkRect& cullRect, std::vector<SkipDrawCmd> cmds)
        : _cullRect(cullRect), _cmds(std::move(cmds)) {}

    SkRect cullRect() const { return _cullRect; }
    const std::vector<SkipDrawCmd>& commands() const { return _cmds; }
    void playback(SkCanvas* canvas) const;

private:
    SkRect _cullRect;
    std::vector<SkipDrawCmd> _cmds;
};
