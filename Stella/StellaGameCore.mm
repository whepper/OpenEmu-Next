/*
 Copyright (c) 2014, OpenEmu Team
 

 Redistribution and use in source and binary forms, with or without
 modification, are permitted provided that the following conditions are met:
     * Redistributions of source code must retain the above copyright
       notice, this list of conditions and the following disclaimer.
     * Redistributions in binary form must reproduce the above copyright
       notice, this list of conditions and the following disclaimer in the
       documentation and/or other materials provided with the distribution.
     * Neither the name of the OpenEmu Team nor the
       names of its contributors may be used to endorse or promote products
       derived from this software without specific prior written permission.

 THIS SOFTWARE IS PROVIDED BY OpenEmu Team ''AS IS'' AND ANY
 EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
 WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
 DISCLAIMED. IN NO EVENT SHALL OpenEmu Team BE LIABLE FOR ANY
 DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
 (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
  LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
 ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
 (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
  SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
 */

// Stella's FrameBufferConstants.hxx defines a global 'kColor' constant which
// collides with Carbon's Finder.h (pulled in by Cocoa.h).  Stella's C++
// headers are included before Cocoa and this single constant is renamed for
// this translation unit only.
#define kColor Stella_kColor

#include "OSystemOpenEmu.hxx"
#include "OSystem.hxx"
#include "Console.hxx"
#include "Settings.hxx"
#include "EventHandler.hxx"
#include "StateManager.hxx"
#include "Serializer.hxx"
#include "TIA.hxx"
#include "TIASurface.hxx"
#include "FBSurface.hxx"
#include "FrameBuffer.hxx"
#include "SoundOpenEmu.hxx"
#include "AudioSettings.hxx"
#include "Switches.hxx"
#include "Paddles.hxx"
#include "PhosphorHandler.hxx"
#include "ConsoleTiming.hxx"

#undef kColor

#import "StellaGameCore.h"
#import <OpenEmuBase/OERingBuffer.h>
#import "OE2600SystemResponderClient.h"
#import <OpenGL/gl.h>

#include <cstring>

#define OptionDefault(_NAME_, _PREFKEY_) @{ OEGameCoreDisplayModeNameKey : _NAME_, OEGameCoreDisplayModePrefKeyNameKey : _PREFKEY_, OEGameCoreDisplayModeStateKey : @YES, }
#define Option(_NAME_, _PREFKEY_) @{ OEGameCoreDisplayModeNameKey : _NAME_, OEGameCoreDisplayModePrefKeyNameKey : _PREFKEY_, OEGameCoreDisplayModeStateKey : @NO, }
#define OptionIndented(_NAME_, _PREFKEY_) @{ OEGameCoreDisplayModeNameKey : _NAME_, OEGameCoreDisplayModePrefKeyNameKey : _PREFKEY_, OEGameCoreDisplayModeStateKey : @NO, OEGameCoreDisplayModeIndentationLevelKey : @(1), }
#define OptionToggleable(_NAME_, _PREFKEY_) @{ OEGameCoreDisplayModeNameKey : _NAME_, OEGameCoreDisplayModePrefKeyNameKey : _PREFKEY_, OEGameCoreDisplayModeStateKey : @NO, OEGameCoreDisplayModeAllowsToggleKey : @YES, }
#define OptionToggleableNoSave(_NAME_, _PREFKEY_) @{ OEGameCoreDisplayModeNameKey : _NAME_, OEGameCoreDisplayModePrefKeyNameKey : _PREFKEY_, OEGameCoreDisplayModeStateKey : @NO, OEGameCoreDisplayModeAllowsToggleKey : @YES, OEGameCoreDisplayModeDisallowPrefSaveKey : @YES, }
#define Label(_NAME_) @{ OEGameCoreDisplayModeLabelKey : _NAME_, }
#define SeparatorItem() @{ OEGameCoreDisplayModeSeparatorItemKey : @"",}

// Stella renders a 160-pixel-wide TIA image.  The maximum number of visible
// scanlines in Stella 7 is 288 (PAL); round up to 320 for the staging buffer.
static constexpr int kVideoBufferWidth  = 160;
static constexpr int kVideoBufferHeight = 320;
// Queued audio is drained once per frame; 16384 stereo frames is ample headroom.
static constexpr size_t kAudioBufferSamples = 32768;

@interface StellaGameCore () <OE2600SystemResponderClient>
{
    OSystemOpenEmu *_osystem;
    SoundOpenEmu *_sound;
    uint32_t *_videoBuffer;
    uint32_t *_activeVideoBuffer;
    int16_t *_sampleBuffer;
    int _videoWidth, _videoHeight;
    NSMutableArray <NSMutableDictionary <NSString *, id> *> *_availableDisplayModes;
}

- (void)loadDisplayModeOptions;
- (void)tearDownEmulation;
- (void)sendButton:(OE2600Button)button pressed:(BOOL)pressed forPlayer:(NSUInteger)player;

@end

@implementation StellaGameCore

- (id)init
{
    if((self = [super init]))
    {
        _videoBuffer = (uint32_t *)malloc(kVideoBufferWidth * kVideoBufferHeight * sizeof(uint32_t));
        if(_videoBuffer)
            memset(_videoBuffer, 0, kVideoBufferWidth * kVideoBufferHeight * sizeof(uint32_t));
        _activeVideoBuffer = _videoBuffer;
        _sampleBuffer = (int16_t *)malloc(kAudioBufferSamples * sizeof(int16_t));
        _videoWidth = kVideoBufferWidth;
        _videoHeight = 240;
    }

    return self;
}

- (void)tearDownEmulation
{
    if(_osystem)
    {
        delete _osystem;
        _osystem = nullptr;
    }
    _sound = nullptr;
    _availableDisplayModes = nil;
}

- (void)dealloc
{
    [self tearDownEmulation];

    free(_videoBuffer);
    _videoBuffer = nullptr;
    free(_sampleBuffer);
    _sampleBuffer = nullptr;
}

# pragma mark - Execution

- (BOOL)loadFileAtPath:(NSString *)path error:(NSError **)error
{
    [self tearDownEmulation];

    _osystem = new OSystemOpenEmu();
    const Settings::Options options;
    if(!_osystem->initialize(options))
    {
        [self tearDownEmulation];
        if(error) {
            *error = [NSError errorWithDomain:OEGameCoreErrorDomain code:OEGameCoreCouldNotStartCoreError userInfo:@{
                NSLocalizedDescriptionKey : @"Could not initialize Stella",
            }];
        }
        return NO;
    }

    Settings& settings = _osystem->settings();

    // OpenEmu drives timing, video and audio itself; disable Stella's desktop
    // features and timemachine/high-score persistence.
    settings.setValue("speed", 1.0);
    settings.setValue("uimessages", false);
    settings.setValue("threads", false);
    settings.setValue("tv.filter", 0);
    settings.setValue(PhosphorHandler::SETTING_MODE, "byrom");
    settings.setValue("tia.inter", false);
    settings.setValue("tia.zoom", 1);
    settings.setValue("tia.vsizeadjust", 0);
    settings.setValue("tia.correct_aspect", false);
    settings.setValue("dev.settings", false);
    settings.setValue("plr.timemachine", false);
    settings.setValue("dev.timemachine", false);
    settings.setValue("plr.stats", false);
    settings.setValue("dev.stats", false);
    settings.setValue("saveonexit", "none");
    settings.setValue("autofire", false);

    // Configure the audio queue for a stable 60/50 Hz frame-driven consumer.
    settings.setValue(AudioSettings::SETTING_PRESET,
                      static_cast<int>(AudioSettings::Preset::custom));
    settings.setValue(AudioSettings::SETTING_SAMPLE_RATE, 31440);
    settings.setValue(AudioSettings::SETTING_FRAGMENT_SIZE, 128);
    settings.setValue(AudioSettings::SETTING_BUFFER_SIZE, 8);
    settings.setValue(AudioSettings::SETTING_HEADROOM, 0);
    settings.setValue(AudioSettings::SETTING_RESAMPLING_QUALITY,
                      static_cast<int>(AudioSettings::ResamplingQuality::nearestNeighbour));
    settings.setValue(AudioSettings::SETTING_VOLUME, 100);
    settings.setValue(AudioSettings::SETTING_STEREO, true);
    settings.setValue(AudioSettings::SETTING_ENABLED, true);

    const string romPath = path.stringByStandardizingPath.fileSystemRepresentation;
    const string errorMsg = _osystem->createConsole(FSNode(romPath));
    if(!errorMsg.empty())
    {
        if(error) {
            *error = [NSError errorWithDomain:OEGameCoreErrorDomain code:OEGameCoreCouldNotLoadROMError userInfo:@{
                NSLocalizedDescriptionKey : [NSString stringWithUTF8String:errorMsg.c_str()],
            }];
        }
        [self tearDownEmulation];
        return NO;
    }

    // PAL/SECAM consoles use a slightly lower native sample rate (31200 Hz).
    // Re-open the audio queue at the exact rate for the detected format.
    Console& console = _osystem->console();
    const uInt32 audioRate = console.emulationTiming().audioSampleRate();
    if(settings.getInt(AudioSettings::SETTING_SAMPLE_RATE) != static_cast<int>(audioRate))
    {
        settings.setValue(AudioSettings::SETTING_SAMPLE_RATE, static_cast<int>(audioRate));
        console.initializeAudio();
    }

    _sound = static_cast<SoundOpenEmu *>(&_osystem->sound());
    _videoWidth = static_cast<int>(console.tia().width());
    _videoHeight = static_cast<int>(console.tia().height());

    // Restore the previously selected display format, if any.
    _availableDisplayModes = nil;
    if ([self respondsToSelector:@selector(displayModeInfo)]) {
        [self loadDisplayModeOptions];
    }

    return YES;
}

- (void)executeFrame
{
    if(!_osystem || !_osystem->hasConsole() || !_sound)
        return;

    Console& console = _osystem->console();

    console.leftController().update();
    console.rightController().update();
    console.switches().update();

    TIA& tia = console.tia();
    while(true)
    {
        tia.updateScanline();
        if(tia.scanlines() == 0)
            break;
    }

    if(tia.newFramePending())
    {
        tia.renderToFrameBuffer();
        _osystem->frameBuffer().updateInEmulationMode(0);
    }

    // Always publish the current TIA surface (black before the first frame)
    // into OpenEmu's buffer so the hint buffer is never left uninitialized.
    const FBSurface& surface =
        _osystem->frameBuffer().tiaSurface().tiaSurface();
    uInt32 *src = nullptr;
    uInt32 pitch = 0;
    surface.basePtr(src, pitch);

    _videoWidth = static_cast<int>(tia.width());
    _videoHeight = static_cast<int>(tia.height());

    if(src != nullptr && _activeVideoBuffer != nullptr)
    {
        const size_t rowBytes = static_cast<size_t>(_videoWidth) * sizeof(uint32_t);
        for(int y = 0; y < _videoHeight; ++y)
        {
            memcpy(_activeVideoBuffer + static_cast<size_t>(y) * kVideoBufferWidth,
                   src + static_cast<size_t>(y) * pitch, rowBytes);
        }
    }

    // Drain all complete audio fragments queued during this frame.
    uInt32 frames = 0;
    _sound->dequeue(_sampleBuffer, &frames);
    if(frames > 0)
    {
        id<OEAudioBuffer> audioBuffer = [self audioBufferAtIndex:0];
        if(audioBuffer)
            [audioBuffer write:_sampleBuffer maxLength:frames * 4];
    }
}

- (void)setupEmulation
{
}

- (void)resetEmulation
{
    if(_osystem && _osystem->hasConsole())
        _osystem->console().system().reset();
}

- (void)stopEmulation
{
    [self tearDownEmulation];
    [super stopEmulation];
}

- (NSTimeInterval)frameInterval
{
    if(_osystem && _osystem->hasConsole())
        return _osystem->console().gameRefreshRate();
    return 60.0;
}

# pragma mark - Video

- (const void *)getVideoBufferWithHint:(void *)hint
{
    _activeVideoBuffer = hint ? (uint32_t *)hint : _videoBuffer;
    return _activeVideoBuffer;
}

- (OEIntRect)screenRect
{
    return OEIntRectMake(0, 0, _videoWidth, _videoHeight);
}

- (OEIntSize)bufferSize
{
    return OEIntSizeMake(kVideoBufferWidth, kVideoBufferHeight);
}

- (OEIntSize)aspectSize
{
    BOOL isPAL = YES;
    if(_osystem && _osystem->hasConsole())
    {
        const ConsoleTiming timing = _osystem->console().timing();
        isPAL = timing == ConsoleTiming::pal || timing == ConsoleTiming::secam;
    }

    // Old wrapper values: PAL/SECAM PAR 2.079283, NTSC PAR 12/7
    const double PAR = isPAL ? 2.079283 : 12.0 / 7.0;
    return OEIntSizeMake(_videoWidth * PAR, _videoHeight);
}

- (GLenum)pixelFormat
{
    return GL_BGRA;
}

- (GLenum)pixelType
{
    return GL_UNSIGNED_INT_8_8_8_8_REV;
}

# pragma mark - Audio

- (double)audioSampleRate
{
    if(_osystem && _osystem->hasConsole())
        return _osystem->console().emulationTiming().audioSampleRate();
    return 31440.0;
}

- (NSUInteger)channelCount
{
    return 2;
}

# pragma mark - Save States

- (void)saveStateToFileAtPath:(NSString *)fileName completionHandler:(void (^)(BOOL, NSError *))block
{
    if(!_osystem || !_osystem->hasConsole())
    {
        if(block) block(NO, nil);
        return;
    }

    Serializer state(fileName.fileSystemRepresentation,
                     Serializer::Mode::ReadWriteTrunc);
    BOOL success = state && _osystem->state().saveState(state);
    if(block) block(success, nil);
}

- (void)loadStateFromFileAtPath:(NSString *)fileName completionHandler:(void (^)(BOOL, NSError *))block
{
    if(!_osystem || !_osystem->hasConsole())
    {
        if(block) block(NO, nil);
        return;
    }

    Serializer state(fileName.fileSystemRepresentation,
                     Serializer::Mode::ReadOnly);
    BOOL success = state && _osystem->state().loadState(state);
    if(block) block(success, nil);
}

- (NSData *)serializeStateWithError:(NSError **)outError
{
    if(_osystem && _osystem->hasConsole())
    {
        Serializer serializer;
        if(_osystem->state().saveState(serializer))
        {
            const size_t length = serializer.size();
            serializer.rewind();

            NSMutableData *data = [NSMutableData dataWithLength:length];
            if(data != nil)
            {
                serializer.getByteArray((uInt8 *)data.mutableBytes, length);
                return data;
            }
        }
    }

    if (outError) {
        *outError = [NSError errorWithDomain:OEGameCoreErrorDomain code:OEGameCoreCouldNotSaveStateError userInfo:@{
            NSLocalizedDescriptionKey : @"Could not serialize save state data"
        }];
    }

    return nil;
}

- (BOOL)deserializeState:(NSData *)state withError:(NSError **)outError
{
    if(_osystem && _osystem->hasConsole() && state.length > 0)
    {
        Serializer serializer;
        serializer.putByteArray((const uInt8 *)state.bytes, state.length);
        serializer.rewind();

        if(_osystem->state().loadState(serializer))
            return YES;
    }

    if(outError) {
        *outError = [NSError errorWithDomain:OEGameCoreErrorDomain code:OEGameCoreCouldNotLoadStateError userInfo:@{
            NSLocalizedDescriptionKey : @"The save state data could not be loaded"
        }];
    }

    return NO;
}

# pragma mark - Input

- (void)sendButton:(OE2600Button)button pressed:(BOOL)pressed forPlayer:(NSUInteger)player
{
    if(!_osystem || !_osystem->hasConsole())
        return;

    EventHandler& handler = _osystem->eventHandler();
    const bool isLeft = (player == 1);
    const Int32 value = pressed ? 1 : 0;

    switch (button) {
        case OE2600ButtonUp:
            handler.handleEvent(isLeft ? Event::LeftJoystickUp : Event::RightJoystickUp, value);
            break;
        case OE2600ButtonDown:
            handler.handleEvent(isLeft ? Event::LeftJoystickDown : Event::RightJoystickDown, value);
            break;
        case OE2600ButtonLeft:
            handler.handleEvent(isLeft ? Event::LeftJoystickLeft : Event::RightJoystickLeft, value);
            break;
        case OE2600ButtonRight:
            handler.handleEvent(isLeft ? Event::LeftJoystickRight : Event::RightJoystickRight, value);
            break;
        case OE2600ButtonFire1:
            handler.handleEvent(isLeft ? Event::LeftJoystickFire : Event::RightJoystickFire, value);
            break;
        case OE2600ButtonLeftDiffA:
            handler.handleEvent(Event::ConsoleLeftDiffA, value);
            break;
        case OE2600ButtonLeftDiffB:
            handler.handleEvent(Event::ConsoleLeftDiffB, value);
            break;
        case OE2600ButtonRightDiffA:
            handler.handleEvent(Event::ConsoleRightDiffA, value);
            break;
        case OE2600ButtonRightDiffB:
            handler.handleEvent(Event::ConsoleRightDiffB, value);
            break;
        case OE2600ButtonTVTypeColor:
            handler.handleEvent(Event::ConsoleColor, value);
            break;
        case OE2600ButtonTVTypeBlackAndWhite:
            handler.handleEvent(Event::ConsoleBlackWhite, value);
            break;
        case OE2600ButtonReset:
            handler.handleEvent(Event::ConsoleReset, value);
            break;
        case OE2600ButtonSelect:
            handler.handleEvent(Event::ConsoleSelect, value);
            break;

        default:
            break;
    }
}

- (oneway void)didPush2600Button:(OE2600Button)button forPlayer:(NSUInteger)player
{
    [self sendButton:button pressed:YES forPlayer:player];
}

- (oneway void)didRelease2600Button:(OE2600Button)button forPlayer:(NSUInteger)player
{
    [self sendButton:button pressed:NO forPlayer:player];
}

- (oneway void)mouseMovedAtPoint:(OEIntPoint)point
{
}

- (oneway void)leftMouseDownAtPoint:(OEIntPoint)point
{
}

- (oneway void)leftMouseUp
{
}

# pragma mark - Display Mode

- (NSArray <NSDictionary <NSString *, id> *> *)displayModes
{
    if (_availableDisplayModes.count == 0)
    {
        _availableDisplayModes = [NSMutableArray array];

        BOOL isPAL = YES;
        if(_osystem && _osystem->hasConsole())
            isPAL = _osystem->console().gameRefreshRate() == 50;

        NSArray <NSDictionary <NSString *, id> *> *availableModesWithDefault =
        @[
          Label(@"Format"),
          OptionDefault(@"Auto", @"format"),
          isPAL ? Option(@"NTSC50", @"format") : Option(@"NTSC", @"format"),
          isPAL ? Option(@"PAL", @"format")    : Option(@"PAL60", @"format"),
          isPAL ? Option(@"SECAM", @"format")  : Option(@"SECAM60", @"format"),
          ];

        // Deep mutable copy
        _availableDisplayModes = (NSMutableArray *)CFBridgingRelease(CFPropertyListCreateDeepCopy(kCFAllocatorDefault, (CFArrayRef)availableModesWithDefault, kCFPropertyListMutableContainers));
    }

    return [_availableDisplayModes copy];
}

- (void)changeDisplayWithMode:(NSString *)displayMode
{
    if(!_osystem || !_osystem->hasConsole())
        return;

    if (_availableDisplayModes.count == 0)
        [self displayModes];

    // First check if 'displayMode' is valid
    BOOL isValidDisplayMode = NO;

    for (NSDictionary *modeDict in _availableDisplayModes) {
        if ([modeDict[OEGameCoreDisplayModeNameKey] isEqualToString:displayMode]) {
            isValidDisplayMode = YES;
            break;
        }
    }

    // Disallow a 'displayMode' not found in _availableDisplayModes
    if (!isValidDisplayMode)
        return;

    // Handle option state changes
    for (NSMutableDictionary *optionDict in _availableDisplayModes) {
        if (!optionDict[OEGameCoreDisplayModeNameKey])
            continue;
        // Mutually exclusive option state change
        else if ([optionDict[OEGameCoreDisplayModeNameKey] isEqualToString:displayMode])
            optionDict[OEGameCoreDisplayModeStateKey] = @YES;
        // Reset
        else
            optionDict[OEGameCoreDisplayModeStateKey] = @NO;
    }

    uInt32 format = 0;
    if ([displayMode isEqualToString:@"Auto"])
        format = 0;
    else if ([displayMode isEqualToString:@"NTSC"])
        format = 1;
    else if ([displayMode isEqualToString:@"PAL"])
        format = 2;
    else if ([displayMode isEqualToString:@"SECAM"])
        format = 3;
    else if ([displayMode isEqualToString:@"NTSC50"])
        format = 4;
    else if ([displayMode isEqualToString:@"PAL60"])
        format = 5;
    else if ([displayMode isEqualToString:@"SECAM60"])
        format = 6;
    else
        return;

    Console& console = _osystem->console();
    console.setFormat(format);

    // Keep the audio output rate in sync if the TV standard changed.
    Settings& settings = _osystem->settings();
    const uInt32 audioRate = console.emulationTiming().audioSampleRate();
    if(settings.getInt(AudioSettings::SETTING_SAMPLE_RATE) != static_cast<int>(audioRate))
    {
        settings.setValue(AudioSettings::SETTING_SAMPLE_RATE, static_cast<int>(audioRate));
        console.initializeAudio();
        [self.audioDelegate audioSampleRateDidChange];
    }

    _videoWidth = static_cast<int>(console.tia().width());
    _videoHeight = static_cast<int>(console.tia().height());
}

- (void)loadDisplayModeOptions
{
    // Restore format
    NSString *lastFormat = self.displayModeInfo[@"format"];
    if (lastFormat && ![lastFormat isEqualToString:@"Auto"]) {
        [self changeDisplayWithMode:lastFormat];
    }
}

@end
