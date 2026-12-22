#pragma once

#include "include/core/SkBlendMode.h"
#include "include/core/SkColor.h"
#include "include/core/SkFont.h"
#include "include/core/SkImage.h"
#include "include/core/SkImageInfo.h"
#include "include/core/SkMatrix.h"
#include "include/core/SkPaint.h"
#include "include/core/SkPath.h"
#include "include/core/SkPicture.h"
#include "include/core/SkRect.h"
#include "include/core/SkSamplingOptions.h"
#include "include/core/SkTextBlob.h"
#include <vector>

class SkCanvas {
public:
    enum SrcRectConstraint {
        kStrict_SrcRectConstraint,
        kFast_SrcRectConstraint,
    };

    SkCanvas() { _stackDepth = 1; }
    explicit SkCanvas(const SkRect& bounds) : _bounds(bounds) { _stackDepth = 1; }
    virtual ~SkCanvas() = default;

    int save() {
        SkipDrawCmd cmd;
        cmd.kind = SkipDrawOpKind::Save;
        _cmds.push_back(std::move(cmd));
        return _stackDepth++;
    }

    int saveLayer(const SkRect* bounds, const SkPaint* paint) {
        SkipDrawCmd cmd;
        cmd.kind = SkipDrawOpKind::SaveLayer;
        if (bounds) cmd.rect = *bounds;
        if (paint) { cmd.paint = *paint; cmd.hasPaint = true; }
        _cmds.push_back(std::move(cmd));
        return _stackDepth++;
    }

    int only_axis_aligned_saveBehind(const SkRect* subset) {
        return saveLayer(subset, nullptr);
    }

    void restore() {
        if (_stackDepth > 1) {
            --_stackDepth;
            SkipDrawCmd cmd;
            cmd.kind = SkipDrawOpKind::Restore;
            _cmds.push_back(std::move(cmd));
        }
    }

    void restoreToCount(int saveCount) {
        while (_stackDepth > saveCount && _stackDepth > 1) {
            restore();
        }
    }

    int getSaveCount() const { return _stackDepth; }

    void translate(SkScalar dx, SkScalar dy) {
        concat(SkMatrix::Translate(dx, dy));
    }

    void scale(SkScalar sx, SkScalar sy) {
        concat(SkMatrix::Scale(sx, sy));
    }

    void concat(const SkMatrix& matrix) {
        if (matrix.isIdentity()) return;
        SkipDrawCmd cmd;
        cmd.kind = SkipDrawOpKind::Concat;
        cmd.matrix = matrix;
        _cmds.push_back(std::move(cmd));
    }

    void clipRect(const SkRect& rect, bool /*doAntiAlias*/ = false) {
        SkipDrawCmd cmd;
        cmd.kind = SkipDrawOpKind::ClipRect;
        cmd.rect = rect;
        _cmds.push_back(std::move(cmd));
    }

    void clipPath(const SkPath& path, bool /*doAntiAlias*/ = false) {
        SkipDrawCmd cmd;
        cmd.kind = SkipDrawOpKind::ClipPath;
        cmd.path = path;
        _cmds.push_back(std::move(cmd));
    }

    void clear(SkColor color) {
        SkPaint p;
        p.setColor(color);
        p.setBlendMode(SkBlendMode::kSrc);
        drawRect(_bounds, p);
    }

    void drawColor(SkColor color, SkBlendMode mode = SkBlendMode::kSrcOver) {
        SkPaint p;
        p.setColor(color);
        p.setBlendMode(mode);
        drawRect(_bounds, p);
    }

    void drawPaint(const SkPaint& paint) {
        drawRect(_bounds, paint);
    }

    void drawRect(const SkRect& rect, const SkPaint& paint) {
        SkipDrawCmd cmd;
        cmd.kind = SkipDrawOpKind::DrawRect;
        cmd.rect = rect;
        cmd.paint = paint;
        cmd.hasPaint = true;
        _cmds.push_back(std::move(cmd));
    }

    void drawPath(const SkPath& path, const SkPaint& paint) {
        SkipDrawCmd cmd;
        cmd.kind = SkipDrawOpKind::DrawPath;
        cmd.path = path;
        cmd.paint = paint;
        cmd.hasPaint = true;
        _cmds.push_back(std::move(cmd));
    }

    void drawImage(const sk_sp<SkImage>& image,
                   SkScalar left,
                   SkScalar top,
                   const SkSamplingOptions& sampling = SkSamplingOptions(),
                   const SkPaint* paint = nullptr) {
        if (!image) return;
        SkRect src = SkRect::MakeWH(static_cast<SkScalar>(image->width()), static_cast<SkScalar>(image->height()));
        SkRect dst = SkRect::MakeXYWH(left, top, src.width(), src.height());
        drawImageRect(image, src, dst, sampling, paint, kFast_SrcRectConstraint);
    }

    void drawImageRect(const sk_sp<SkImage>& image,
                       const SkRect& src,
                       const SkRect& dst,
                       const SkSamplingOptions& /*sampling*/,
                       const SkPaint* paint,
                       SrcRectConstraint /*constraint*/) {
        if (!image) return;
        SkipDrawCmd cmd;
        cmd.kind = SkipDrawOpKind::DrawImageRect;
        cmd.image = image;
        cmd.srcRect = src;
        cmd.rect = dst;
        if (paint) { cmd.paint = *paint; cmd.hasPaint = true; }
        _cmds.push_back(std::move(cmd));
    }

    void drawImageRect(const sk_sp<SkImage>& image,
                       const SkRect& dst,
                       const SkSamplingOptions& sampling,
                       const SkPaint* paint = nullptr) {
        if (!image) return;
        SkRect src = SkRect::MakeWH(static_cast<SkScalar>(image->width()), static_cast<SkScalar>(image->height()));
        drawImageRect(image, src, dst, sampling, paint, kFast_SrcRectConstraint);
    }

    void drawTextBlob(const sk_sp<SkTextBlob>& blob, SkScalar x, SkScalar y, const SkPaint& paint) {
        drawTextBlob(blob.get(), x, y, paint);
    }

    void drawTextBlob(const SkTextBlob* blob, SkScalar x, SkScalar y, const SkPaint& paint) {
        if (!blob) return;
        SkipDrawCmd cmd;
        cmd.kind = SkipDrawOpKind::DrawTextBlob;
        cmd.textBlob = sk_ref_sp(const_cast<SkTextBlob*>(blob));
        cmd.point = {x, y};
        cmd.paint = paint;
        cmd.hasPaint = true;
        _cmds.push_back(std::move(cmd));
    }

    void drawPicture(const sk_sp<SkPicture>& picture) {
        drawPicture(picture.get(), nullptr, nullptr);
    }

    void drawPicture(const SkPicture* picture, const SkMatrix* matrix = nullptr, const SkPaint* paint = nullptr) {
        if (!picture) return;
        int sc = getSaveCount();
        if (paint) saveLayer(nullptr, paint);
        else if (matrix) save();
        if (matrix) concat(*matrix);
        picture->playback(this);
        if (paint || matrix) restoreToCount(sc);
    }

    std::vector<SkipDrawCmd> takeCommands() {
        _stackDepth = 1;
        return std::move(_cmds);
    }

    const std::vector<SkipDrawCmd>& commands() const { return _cmds; }

private:
    SkRect _bounds = SkRect::MakeEmpty();
    int _stackDepth = 1;
    std::vector<SkipDrawCmd> _cmds;
};

inline void SkPicture::playback(SkCanvas* canvas) const {
    if (!canvas) return;
    for (const auto& c : _cmds) {
        switch (c.kind) {
            case SkipDrawOpKind::Save: canvas->save(); break;
            case SkipDrawOpKind::SaveLayer: canvas->saveLayer(c.rect.isEmpty() ? nullptr : &c.rect, c.hasPaint ? &c.paint : nullptr); break;
            case SkipDrawOpKind::Restore: canvas->restore(); break;
            case SkipDrawOpKind::Concat: canvas->concat(c.matrix); break;
            case SkipDrawOpKind::ClipRect: canvas->clipRect(c.rect); break;
            case SkipDrawOpKind::ClipPath: canvas->clipPath(c.path); break;
            case SkipDrawOpKind::DrawRect: canvas->drawRect(c.rect, c.paint); break;
            case SkipDrawOpKind::DrawPath: canvas->drawPath(c.path, c.paint); break;
            case SkipDrawOpKind::DrawImageRect:
                canvas->drawImageRect(c.image, c.srcRect, c.rect, SkSamplingOptions(), c.hasPaint ? &c.paint : nullptr, SkCanvas::kFast_SrcRectConstraint);
                break;
            case SkipDrawOpKind::DrawTextBlob:
                canvas->drawTextBlob(c.textBlob, c.point.fX, c.point.fY, c.paint);
                break;
        }
    }
}
