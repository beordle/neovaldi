#pragma once

#include "snap_drawing/cpp/Layers/ImageLayer.hpp"
#include "snap_drawing/cpp/Layers/Layer.hpp"
#include "snap_drawing/cpp/Layers/ScrollLayer.hpp"
#include "snap_drawing/cpp/Layers/TextLayer.hpp"
#include "valdi/snap_drawing/Layers/Classes/LayerClass.hpp"

namespace snap::drawing {

class SnapDrawingViewManager;

// ============================================================================
// 6 First-Class Self-Developed Valdi-Glass Optical Layer Subclasses
// ============================================================================

// 1. Single Superellipse Liquid Glass Layer (5 physical material tiers + GlassBg -> Children -> GlassFg sandwich)
class LiquidGlassLayer : public Layer {
public:
    explicit LiquidGlassLayer(const Ref<Resources>& resources);
    ~LiquidGlassLayer() override = default;
    SkipOpticalKind defaultOpticalKind() const override { return SkipOpticalKind::LiquidGlass; }

protected:
    void onDraw(DrawingContext& drawingContext) override;
    void onDrawForeground(DrawingContext& drawingContext) override;
    std::string_view getClassName() const override { return "LiquidGlassLayer"; }
};

// 2. Metaball Smooth-Union Group Container (auto-assigns shared merge_group for smin droplet fusion)
class LiquidGlassGroupLayer : public Layer {
public:
    explicit LiquidGlassGroupLayer(const Ref<Resources>& resources);
    ~LiquidGlassGroupLayer() override = default;
    SkipOpticalKind defaultOpticalKind() const override { return SkipOpticalKind::LiquidGlassGroup; }

    uint32_t groupId() const { return _groupId; }
    void setGroupId(uint32_t gid);

    // Reuse clears the optical state; the group's id is the layer's own and stays.
    bool prepareForReuse() override;

protected:
    void onChildInserted(Layer* childLayer, size_t index) override;
    std::string_view getClassName() const override { return "LiquidGlassGroupLayer"; }

private:
    uint32_t _groupId = 0;
};

// 3. 3x3 Bicubic OKLab Fluid MeshGradient Wallpaper Layer
class MeshGradientLayer : public Layer {
public:
    explicit MeshGradientLayer(const Ref<Resources>& resources);
    ~MeshGradientLayer() override = default;
    SkipOpticalKind defaultOpticalKind() const override { return SkipOpticalKind::MeshGradient; }

protected:
    std::string_view getClassName() const override { return "MeshGradientLayer"; }
};

// A beam of light that goes through the glasses drawn before it.
class LightLayer : public Layer {
public:
    explicit LightLayer(const Ref<Resources>& resources);
    ~LightLayer() override = default;
    SkipOpticalKind defaultOpticalKind() const override { return SkipOpticalKind::Light; }

protected:
    std::string_view getClassName() const override { return "LightLayer"; }
};

// A curtain of northern lights over the whole layer.
class AuroraLayer : public Layer {
public:
    explicit AuroraLayer(const Ref<Resources>& resources);
    ~AuroraLayer() override = default;
    SkipOpticalKind defaultOpticalKind() const override { return SkipOpticalKind::Aurora; }

protected:
    std::string_view getClassName() const override { return "AuroraLayer"; }
};

// An effect package (valdi_glass/effects) over the whole layer, under what is in it. LayerRoot moves
// its time on. It takes no touches.
class EffectLayer : public Layer {
public:
    explicit EffectLayer(const Ref<Resources>& resources);
    ~EffectLayer() override = default;
    SkipOpticalKind defaultOpticalKind() const override { return SkipOpticalKind::Effect; }

protected:
    std::string_view getClassName() const override { return "EffectLayer"; }
};

// An image the EffectLayer it is a child of reads. It loads as any image does and shows nothing
// itself. A child, since an element of the runtime holds one asset.
class EffectImageLayer : public ImageLayer {
public:
    explicit EffectImageLayer(const Ref<Resources>& resources);
    ~EffectImageLayer() override = default;

    // Which of the effect's images it is, from 0.
    uint32_t getSlot() const { return _slot; }
    void setSlot(uint32_t slot);

protected:
    std::string_view getClassName() const override { return "EffectImageLayer"; }

private:
    uint32_t _slot = 0;
};

// 4. Apple 26 Progressive Kawase Mip Scroll-Edge VariableBlur Layer
class VariableBlurLayer : public Layer {
public:
    explicit VariableBlurLayer(const Ref<Resources>& resources);
    ~VariableBlurLayer() override = default;
    SkipOpticalKind defaultOpticalKind() const override { return SkipOpticalKind::VariableBlur; }

protected:
    std::string_view getClassName() const override { return "VariableBlurLayer"; }
};

// 5. Jump Flooding Algorithm (JFA) Arbitrary-Shape SDF Liquid Glass Layer
class JfaGlassLayer : public Layer {
public:
    explicit JfaGlassLayer(const Ref<Resources>& resources);
    ~JfaGlassLayer() override = default;
    SkipOpticalKind defaultOpticalKind() const override { return SkipOpticalKind::JfaGlass; }

protected:
    std::string_view getClassName() const override { return "JfaGlassLayer"; }
};

// 6. Zero-Copy External GPU Texture Layer (Video / Camera / WebView / MapView sandwich)
class ExternalTextureLayer : public Layer {
public:
    explicit ExternalTextureLayer(const Ref<Resources>& resources);
    ~ExternalTextureLayer() override = default;
    SkipOpticalKind defaultOpticalKind() const override { return SkipOpticalKind::ExternalTexture; }

protected:
    std::string_view getClassName() const override { return "ExternalTextureLayer"; }
};

// ============================================================================
// LayerClass Definitions & Registration Entrypoints
// ============================================================================

class LiquidGlassLayerClass : public ILayerClass {
public:
    LiquidGlassLayerClass(const Ref<Resources>& resources,
                          const Ref<LayerClass>& parentClass,
                          const char* className = "LiquidGlassView");
    Valdi::Ref<Layer> instantiate() override;
    void bindAttributes(Valdi::AttributesBindingContext& binder) override;
};

class LiquidGlassGroupLayerClass : public ILayerClass {
public:
    LiquidGlassGroupLayerClass(const Ref<Resources>& resources,
                               const Ref<LayerClass>& parentClass,
                               const char* className = "LiquidGlassGroupView");
    Valdi::Ref<Layer> instantiate() override;
    void bindAttributes(Valdi::AttributesBindingContext& binder) override;
};

class MeshGradientLayerClass : public ILayerClass {
public:
    MeshGradientLayerClass(const Ref<Resources>& resources,
                           const Ref<LayerClass>& parentClass,
                           const char* className = "ValdiMeshGradientView");
    Valdi::Ref<Layer> instantiate() override;
    void bindAttributes(Valdi::AttributesBindingContext& binder) override;
};

class LightLayerClass : public ILayerClass {
public:
    LightLayerClass(const Ref<Resources>& resources, const Ref<LayerClass>& parentClass, const char* className = "ValdiLightView");
    Valdi::Ref<Layer> instantiate() override;
    void bindAttributes(Valdi::AttributesBindingContext& binder) override;
};

class AuroraLayerClass : public ILayerClass {
public:
    AuroraLayerClass(const Ref<Resources>& resources, const Ref<LayerClass>& parentClass, const char* className = "ValdiAuroraView");
    Valdi::Ref<Layer> instantiate() override;
    void bindAttributes(Valdi::AttributesBindingContext& binder) override;
};

class EffectLayerClass : public ILayerClass {
public:
    EffectLayerClass(const Ref<Resources>& resources, const Ref<LayerClass>& parentClass, const char* className = "ValdiEffectView");
    Valdi::Ref<Layer> instantiate() override;
    void bindAttributes(Valdi::AttributesBindingContext& binder) override;
};

class EffectImageLayerClass : public ILayerClass {
public:
    EffectImageLayerClass(const Ref<Resources>& resources, const Ref<LayerClass>& parentClass, const char* className = "ValdiEffectImageView");
    Valdi::Ref<Layer> instantiate() override;
    void bindAttributes(Valdi::AttributesBindingContext& binder) override;
};

class VariableBlurLayerClass : public ILayerClass {
public:
    VariableBlurLayerClass(const Ref<Resources>& resources,
                           const Ref<LayerClass>& parentClass,
                           const char* className = "ValdiVariableBlurView");
    Valdi::Ref<Layer> instantiate() override;
    void bindAttributes(Valdi::AttributesBindingContext& binder) override;
};

class JfaGlassLayerClass : public ILayerClass {
public:
    JfaGlassLayerClass(const Ref<Resources>& resources,
                       const Ref<LayerClass>& parentClass,
                       const char* className = "JfaGlassView");
    Valdi::Ref<Layer> instantiate() override;
    void bindAttributes(Valdi::AttributesBindingContext& binder) override;
};

class ExternalTextureLayerClass : public ILayerClass {
public:
    ExternalTextureLayerClass(const Ref<Resources>& resources,
                              const Ref<LayerClass>& parentClass,
                              const char* className = "ValdiExternalTextureView");
    Valdi::Ref<Layer> instantiate() override;
    void bindAttributes(Valdi::AttributesBindingContext& binder) override;
};

// Binds generic optical extensions (vibrancy, gradAngle, squircleN, backgroundColorEnd,
// Apple dual shadow, compositorLayer, clipToBounds, onTouchMove,
// plus liquid glass properties for custom-views using ValdiGlassView) onto base LayerClass.
void bindSkipBaseOpticalAttributes(LayerClass& baseLayerClass, Valdi::AttributesBindingContext& binder);
void bindSkipTextOpticalAttributes(Valdi::AttributesBindingContext& binder, const Ref<Resources>& resources);

// Registers all 6 optical layer classes and their TSX aliases on SnapDrawingViewManager.
void registerSkipGlassLayerClasses(SnapDrawingViewManager& viewManager,
                                   const Ref<Resources>& resources,
                                   const Ref<LayerClass>& baseLayerClass);

} // namespace snap::drawing
