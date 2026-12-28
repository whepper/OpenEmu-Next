//============================================================================
//
//   OpenEmu frontend for Stella
//
//   This program is free software; you can redistribute it and/or modify it
//   under the terms of the GNU General Public License as published by the
//   Free Software Foundation; either version 2 of the License, or (at your
//   option) any later version.
//============================================================================

#ifndef FB_BACKEND_OPENEMU_HXX
#define FB_BACKEND_OPENEMU_HXX

class OSystem;

#include "FBBackend.hxx"
#include "FBSurfaceOpenEmu.hxx"
#include "bspf.hxx"

/**
  Framebuffer backend for OpenEmu.  Rendering is done into software surfaces
  which the core wrapper hands to OpenEmu; there is no window or GL context
  managed by Stella itself.
*/
class FBBackendOpenEmu : public FBBackend
{
  public:
    explicit FBBackendOpenEmu(OSystem& osystem) : myOSystem{osystem} { }
    ~FBBackendOpenEmu() override = default;

  protected:
    uInt32 mapRGB(uInt8 r, uInt8 g, uInt8 b) const override
    {
      // Pixels are consumed as GL_BGRA / GL_UNSIGNED_INT_8_8_8_8_REV,
      // which on little-endian hosts is 0xAARRGGBB in a uInt32.
      return (0xffu << 24) | (uInt32(r) << 16) | (uInt32(g) << 8) | b;
    }

    uInt32 mapRGBA(uInt8 r, uInt8 g, uInt8 b, uInt8 a) const override
    {
      return (uInt32(a) << 24) | (uInt32(r) << 16) | (uInt32(g) << 8) | b;
    }

    void queryHardware(vector<Common::Size>& fullscreenRes,
                       vector<Common::Size>& windowedRes,
                       VariantList& renderers) override
    {
      fullscreenRes.emplace_back(3840, 2160);
      windowedRes.emplace_back(3840, 2160);
      VarList::push_back(renderers, "software", "Software");
    }

    unique_ptr<FBSurface>
      createSurface(uInt32 w, uInt32 h, ScalingInterpolation,
                    const uInt32* data) const override
    {
      return make_unique<FBSurfaceOpenEmu>(w, h, data);
    }

    string about() const override { return "Video system: OpenEmu software"; }

    int scaleX(int x) const override { return x; }
    int scaleY(int y) const override { return y; }
    void setTitle(string_view) override { }
    void showCursor(bool) override { }
    bool fullScreen() const override { return false; }
    void getRGB(uInt32 pixel, uInt8* r, uInt8* g, uInt8* b) const override
    {
      if(r) *r = (pixel >> 16) & 0xff;
      if(g) *g = (pixel >> 8) & 0xff;
      if(b) *b = pixel & 0xff;
    }
    void getRGBA(uInt32 pixel, uInt8* r, uInt8* g, uInt8* b, uInt8* a) const override
    {
      getRGB(pixel, r, g, b);
      if(a) *a = (pixel >> 24) & 0xff;
    }
    void readPixels(uInt8* buffer, size_t pitch,
                    const Common::Rect& rect) const override
    {
      if(buffer != nullptr)
        std::fill_n(buffer, pitch * rect.h(), 0);
    }
    bool isCurrentWindowPositioned() const override { return true; }
    Common::Point getCurrentWindowPos() const override { return Common::Point{}; }
    Int32 getCurrentDisplayIndex() const override { return 0; }
    void clear() override { }
    bool setVideoMode(const VideoModeHandler::Mode&,
                      int, const Common::Point&) override { return true; }
    void grabMouse(bool) override { }
    void renderToScreen() override { }
    int refreshRate() const override { return 60; }

  private:
    OSystem& myOSystem;

    FBBackendOpenEmu() = delete;
    FBBackendOpenEmu(const FBBackendOpenEmu&) = delete;
    FBBackendOpenEmu(FBBackendOpenEmu&&) = delete;
    FBBackendOpenEmu& operator=(const FBBackendOpenEmu&) = delete;
    FBBackendOpenEmu& operator=(FBBackendOpenEmu&&) = delete;
};

#endif
