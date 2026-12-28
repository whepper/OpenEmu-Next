//============================================================================
//
//   OpenEmu frontend for Stella
//
//   This program is free software; you can redistribute it and/or modify it
//   under the terms of the GNU General Public License as published by the
//   Free Software Foundation; either version 2 of the License, or (at your
//   option) any later version.
//============================================================================

#ifndef FBSURFACE_OPENEMU_HXX
#define FBSURFACE_OPENEMU_HXX

#include "FBSurface.hxx"
#include "bspf.hxx"

/**
  A simple software-backed FBSurface used by the OpenEmu frontend.  Stella's
  TIASurface renders into this surface; OpenEmu reads the pixels from it (or
  from the wrapper's staging buffer).
*/
class FBSurfaceOpenEmu : public FBSurface
{
  public:
    FBSurfaceOpenEmu(uInt32 width, uInt32 height,
                     const uInt32* data = nullptr)
      : myWidth{width},
        myHeight{height},
        myPixelData{make_unique<uInt32[]>(static_cast<size_t>(width) * height)}
    {
      const size_t count = static_cast<size_t>(myWidth) * myHeight;
      if(data != nullptr)
        std::copy_n(data, count, myPixelData.get());
      else
        std::fill_n(myPixelData.get(), count, 0xff000000u);

      ////////////////////////////////////////////////////
      // These *must* be set for the parent class
      myPixels = myPixelData.get();
      myPitch = myWidth;
      ////////////////////////////////////////////////////

      mySrcRect.setBounds(0, 0, myWidth, myHeight);
      myDstRect.setBounds(0, 0, myWidth, myHeight);
    }

    ~FBSurfaceOpenEmu() override = default;

    uInt32 width() const override { return myWidth; }
    uInt32 height() const override { return myHeight; }

    const Common::Rect& srcRect() const override { return mySrcRect; }
    const Common::Rect& dstRect() const override { return myDstRect; }

    void setSrcPos(uInt32 x, uInt32 y) override
    {
      mySrcRect.moveTo(x, y);
    }

    void setSrcSize(uInt32 w, uInt32 h) override
    {
      mySrcRect.setSize(Common::Size{w, h});
    }

    void setSrcRect(const Common::Rect& r) override { mySrcRect = r; }

    void setDstPos(uInt32 x, uInt32 y) override
    {
      myDstRect.moveTo(x, y);
    }

    void setDstSize(uInt32 w, uInt32 h) override
    {
      myDstRect.setSize(Common::Size{w, h});
    }

    void setDstRect(const Common::Rect& r) override { myDstRect = r; }

    void setVisible(bool visible) override { myVisible = visible; }

    void translateCoords(Int32& /*x*/, Int32& /*y*/) const override { }
    bool render() override { return true; }

    void invalidate() override
    {
      std::fill_n(myPixelData.get(),
                  static_cast<size_t>(myWidth) * myHeight, 0xff000000u);
    }

    void invalidateRect(uInt32 x, uInt32 y, uInt32 w, uInt32 h) override
    {
      const uInt32 x2 = std::min(x + w, myWidth);
      const uInt32 y2 = std::min(y + h, myHeight);
      for(uInt32 row = y; row < y2; ++row)
        std::fill_n(myPixelData.get() + static_cast<size_t>(row) * myWidth + x,
                    x2 - x, 0xff000000u);
    }

    void reload() override { }
    void resize(uInt32 width, uInt32 height) override
    {
      if(width == myWidth && height == myHeight)
        return;
      myWidth = width;
      myHeight = height;
      myPixelData = make_unique<uInt32[]>(static_cast<size_t>(width) * height);
      std::fill_n(myPixelData.get(), static_cast<size_t>(width) * height,
                  0xff000000u);
      myPixels = myPixelData.get();
      myPitch = myWidth;
      mySrcRect.setBounds(0, 0, myWidth, myHeight);
      myDstRect.setBounds(0, 0, myWidth, myHeight);
    }
    void setScalingInterpolation(ScalingInterpolation) override { }

  protected:
    void applyAttributes() override { }

  private:
    uInt32 myWidth{0}, myHeight{0};
    unique_ptr<uInt32[]> myPixelData;
    Common::Rect mySrcRect, myDstRect;
    bool myVisible{true};

  private:
    FBSurfaceOpenEmu() = delete;
    FBSurfaceOpenEmu(const FBSurfaceOpenEmu&) = delete;
    FBSurfaceOpenEmu(FBSurfaceOpenEmu&&) = delete;
    FBSurfaceOpenEmu& operator=(const FBSurfaceOpenEmu&) = delete;
    FBSurfaceOpenEmu& operator=(FBSurfaceOpenEmu&&) = delete;
};

#endif
