//============================================================================
//
//   OpenEmu frontend for Stella
//
//   This program is free software; you can redistribute it and/or modify it
//   under the terms of the GNU General Public License as published by the
//   Free Software Foundation; either version 2 of the License, or (at your
//   option) any later version.
//============================================================================

#ifdef SOUND_SUPPORT

#ifndef SOUND_OPENEMU_HXX
#define SOUND_OPENEMU_HXX

#include "AudioQueue.hxx"
#include "AudioSettings.hxx"
#include "EmulationTiming.hxx"
#include "OSystem.hxx"
#include "Sound.hxx"
#include "bspf.hxx"

/**
  Sound backend for OpenEmu.  Stella emulates audio into an AudioQueue; the
  core wrapper drains whole fragments from the queue once per frame and writes
  interleaved stereo 16-bit PCM into OpenEmu's ring buffer.
*/
class SoundOpenEmu : public Sound
{
  public:
    SoundOpenEmu(OSystem& osystem, AudioSettings& audioSettings)
      : Sound(osystem),
        myAudioSettings{audioSettings}
    {
    }
    ~SoundOpenEmu() override = default;

    void open(shared_ptr<AudioQueue> audioQueue,
              shared_ptr<const EmulationTiming>) override
    {
      audioQueue->ignoreOverflows(!myAudioSettings.enabled());

      myAudioQueue = std::move(audioQueue);
      myCurrentFragment = nullptr;
      myIsInitializedFlag = true;
    }

    /**
      Drain all complete fragments currently queued.

      @param stream   Output buffer (interleaved stereo Int16 samples)
      @param samples  Number of stereo frames written
    */
    void dequeue(Int16* stream, uInt32* samples)
    {
      uInt32 outIndex = 0;

      if(myAudioQueue)
      {
        while(myAudioQueue->size() > 0)
        {
          Int16* nextFragment = myAudioQueue->dequeue(myCurrentFragment);
          if(nextFragment == nullptr)
            break;

          myCurrentFragment = nextFragment;

          for(uInt32 i = 0; i < myAudioQueue->fragmentSize(); ++i)
          {
            Int16 sampleL = 0, sampleR = 0;

            if(myAudioQueue->isStereo())
            {
              sampleL = myCurrentFragment[2 * i + 0];
              sampleR = myCurrentFragment[2 * i + 1];
            }
            else
            {
              sampleL = sampleR = myCurrentFragment[i];
            }

            stream[outIndex++] = sampleL;
            stream[outIndex++] = sampleR;
          }
        }
      }
      *samples = outIndex / 2;
    }

  protected:
    void setEnabled(bool /*enable*/) override { }
    void queryHardware(VariantList& /*devices*/) override { }
    void setVolume(uInt32 /*percent*/) override { }
    void adjustVolume(int /*direction*/ = +1) override { }
    void mute(bool /*state*/) override { }
    void toggleMute() override { }
    bool pause(bool /*state*/) override { return !myIsInitializedFlag; }
    string about() const override { return "Sound system: OpenEmu"; }

  private:
    bool myIsInitializedFlag{false};
    shared_ptr<AudioQueue> myAudioQueue;
    Int16* myCurrentFragment{nullptr};
    AudioSettings& myAudioSettings;

  private:
    SoundOpenEmu() = delete;
    SoundOpenEmu(const SoundOpenEmu&) = delete;
    SoundOpenEmu(SoundOpenEmu&&) = delete;
    SoundOpenEmu& operator=(const SoundOpenEmu&) = delete;
    SoundOpenEmu& operator=(SoundOpenEmu&&) = delete;
};

#endif

#endif  // SOUND_SUPPORT
