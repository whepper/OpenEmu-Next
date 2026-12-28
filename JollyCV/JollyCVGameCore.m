/*
 Copyright (c) 2023, OpenEmu Team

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

#import "JollyCVGameCore.h"

#include "jollycv.h"

#import <OpenEmuBase/OERingBuffer.h>
#import "OEColecoVisionSystemResponderClient.h"
#import <CommonCrypto/CommonDigest.h>
#import <OpenGL/gl.h>

#define SAMPLERATE 48000
#define FRAMERATE 60
#define CHANNELS 1
#define NUMINPUTS 2

@interface JollyCVGameCore () <OEColecoVisionSystemResponderClient>
{
    NSData *_romData;
    uint8_t _padData[NUMINPUTS][OEColecoVisionButtonCount];
    int16_t *_soundBuffer;
    BOOL _initialized;
    NSString *_savedataPath;
}
@end

@implementation JollyCVGameCore

static __weak JollyCVGameCore *_current;

- (id)init
{
	if ((self = [super init]))
	{
        _current = self;
        _soundBuffer = (int16_t*)calloc(6400, sizeof(int16_t));
	}

	return self;
}

- (void)dealloc
{
    if (_initialized)
        jcv_deinit();
    free(_soundBuffer);
}

- (void)stopEmulation
{
    if (_initialized && _savedataPath.length > 0)
        jcv_savedata_save(_savedataPath.fileSystemRepresentation);

    [super stopEmulation];
}

#pragma mark - Execution

- (BOOL)loadFileAtPath:(NSString *)path error:(NSError **)error
{
    memset(_padData, 0, sizeof(_padData));

    _romData = [[NSData dataWithContentsOfFile:path] copy];
    if (_romData == nil) {
        if (error) {
            *error = [NSError errorWithDomain:OEGameCoreErrorDomain code:OEGameCoreCouldNotLoadROMError userInfo:@{
                NSLocalizedDescriptionKey : @"The ROM file could not be read."
            }];
        }
        return NO;
    }

    if (_initialized) {
        jcv_deinit();
        _initialized = NO;
    }

    // Set up JollyCV. yes, yes... jolly good!
    jcv_set_system(JCV_SYS_COLECO);
    jcv_set_region(JCV_REGION_NTSC);
    jcv_input_set_callback_coleco(jcv_input_poll, NULL);
    jcv_audio_set_callback(jcv_audio_out, NULL);
    jcv_audio_set_rate(SAMPLERATE);
    jcv_audio_set_rsqual(3);
    jcv_audio_set_buffer(_soundBuffer);
    jcv_video_set_palette_tms9918(0); // 0 = TeaTime, 1 = SYoung, 2 = GCDatasheet
    jcv_video_set_nosprlimit_tms9918(0);
    jcv_init();
    _initialized = YES;

    // Load BIOS
    NSString *biosPath = [self.biosDirectoryPath stringByAppendingPathComponent:@"coleco.rom"];
    if (!jcv_bios_load_file(biosPath.fileSystemRepresentation)) {
        if (error) {
            *error = [NSError errorWithDomain:OEGameCoreErrorDomain code:OEGameCoreCouldNotLoadROMError userInfo:@{
                NSLocalizedDescriptionKey : @"The ColecoVision BIOS (coleco.rom) could not be loaded."
            }];
        }
        return NO;
    }

    // Process the ROM hash so database-detected cartridge types (SRAM,
    // Activision EEPROM, Opcode, special controllers) are applied.
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    CC_MD5(_romData.bytes, (CC_LONG)_romData.length, digest);
#pragma clang diagnostic pop
    char md5[CC_MD5_DIGEST_LENGTH * 2 + 1];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; ++i)
        snprintf(&md5[i * 2], 3, "%02x", digest[i]);
    md5[CC_MD5_DIGEST_LENGTH * 2] = '\0';
    jcv_process_hash(md5);

    // Load ROM
    if (!jcv_media_load((void *)_romData.bytes, _romData.length)) {
        if (error) {
            *error = [NSError errorWithDomain:OEGameCoreErrorDomain code:OEGameCoreCouldNotLoadROMError userInfo:nil];
        }
        return NO;
    }

    // Load battery-backed SRAM/EEPROM save data, if this cartridge has any.
    _savedataPath = nil;
    NSString *batterySavesDirectory = self.batterySavesDirectoryPath;
    if (batterySavesDirectory.length > 0) {
        [[NSFileManager defaultManager] createDirectoryAtPath:batterySavesDirectory withIntermediateDirectories:YES attributes:nil error:NULL];
        NSString *filename = [path.lastPathComponent stringByDeletingPathExtension];
        _savedataPath = [batterySavesDirectory stringByAppendingPathComponent:[filename stringByAppendingPathExtension:@"srm"]];
        jcv_savedata_load(_savedataPath.fileSystemRepresentation);
    }

    jcv_reset(2); // First boot reset

	return YES;
}

- (void)executeFrame
{
    jcv_exec();
}

- (void)resetEmulation
{
    jcv_reset(0);
}

#pragma mark - Video

- (OEIntSize)aspectSize
{
    // Adjust Pixel Aspect Ratio
    // Stretch the 256px wide playfield (not including overscan) to 292px for a 8:7 (1.14) PAR
    return OEIntSizeMake(256 * (8.0/7.0), JCV_VIDEO_HEIGHT_MAX);
}

- (OEIntRect)screenRect
{
    return OEIntRectMake(6, 0, JCV_VIDEO_WIDTH_MAX - 12, JCV_VIDEO_HEIGHT_MAX);
}

- (OEIntSize)bufferSize
{
    return OEIntSizeMake(JCV_VIDEO_WIDTH_MAX, JCV_VIDEO_HEIGHT_MAX);
}

- (const void *)getVideoBufferWithHint:(void *)hint
{
    jcv_video_set_buffer((uint32_t *)hint);
    return hint;
}

- (GLenum)pixelFormat
{
    return GL_BGRA;
}

- (GLenum)pixelType
{
    return GL_UNSIGNED_INT_8_8_8_8_REV;
}

- (NSTimeInterval)frameInterval
{
	return 60;
}

#pragma mark - Audio

- (NSUInteger)channelCount
{
    return CHANNELS;
}

- (double)audioSampleRate
{
    return SAMPLERATE;
}

#pragma mark - Save State

- (NSData *)serializeStateWithError:(NSError **)outError
{
    const void *bytes = jcv_state_save_raw();
    size_t length = jcv_state_size();

    if(bytes && length)
        return [NSData dataWithBytes:bytes length:length];

    if(outError) {
        *outError = [NSError errorWithDomain:OEGameCoreErrorDomain code:OEGameCoreCouldNotSaveStateError  userInfo:@{
            NSLocalizedDescriptionKey : @"Save state data could not be written",
            NSLocalizedRecoverySuggestionErrorKey : @"The emulator could not write the state data."
        }];
    }

    return nil;
}

- (BOOL)deserializeState:(NSData *)state withError:(NSError **)outError
{
    size_t serialSize = jcv_state_size();

    // State size is variable: it includes SRAM/EEPROM save data for
    // cartridges that have it. Validate before passing bytes to the core.
    if(serialSize != state.length)
    {
        if (outError) {
            *outError = [NSError errorWithDomain:OEGameCoreErrorDomain code:OEGameCoreStateHasWrongSizeError  userInfo:@{
                NSLocalizedDescriptionKey : @"Save state has wrong file size.",
                NSLocalizedRecoverySuggestionErrorKey : [NSString stringWithFormat:@"The size of the save state does not have the right size, %zu expected, got: %lu.", serialSize, (unsigned long)state.length],
            }];
        }
        return NO;
    }

    jcv_state_load_raw(state.bytes);

    return YES;
}

- (void)saveStateToFileAtPath:(NSString *)fileName completionHandler:(void (^)(BOOL, NSError *))block
{
    NSError *error = nil;
    NSData *state = [self serializeStateWithError:&error];
    BOOL success = state != nil && [state writeToFile:fileName options:NSDataWritingAtomic error:&error];
    block(success, error);
}

- (void)loadStateFromFileAtPath:(NSString *)fileName completionHandler:(void (^)(BOOL, NSError *))block
{
    NSError *error = nil;
    NSData *state = [NSData dataWithContentsOfFile:fileName options:0 error:&error];
    if (state == nil) {
        block(NO, error);
        return;
    }
    BOOL success = [self deserializeState:state withError:&error];
    block(success, error);
}

#pragma mark - Input

// ColecoVision Paddle
static const uint32_t cv_input_map[OEColecoVisionButtonCount] = {
    COLECO_INPUT_U, COLECO_INPUT_D, COLECO_INPUT_L, COLECO_INPUT_R,
    COLECO_INPUT_FL, COLECO_INPUT_FR,
    COLECO_INPUT_1, COLECO_INPUT_2, COLECO_INPUT_3, COLECO_INPUT_4, COLECO_INPUT_5, COLECO_INPUT_6,
    COLECO_INPUT_7, COLECO_INPUT_8, COLECO_INPUT_9, COLECO_INPUT_0, COLECO_INPUT_STAR, COLECO_INPUT_POUND
};

- (oneway void)didPushColecoVisionButton:(OEColecoVisionButton)button forPlayer:(NSUInteger)player;
{
    _padData[player-1][button] = 1;
}

- (oneway void)didReleaseColecoVisionButton:(OEColecoVisionButton)button forPlayer:(NSUInteger)player;
{
    _padData[player-1][button] = 0;
}

#pragma mark - JollyCV callbacks

void jcv_audio_out(const void *u, size_t samples)
{
    (void)u;
    GET_CURRENT_OR_RETURN();
    id<OEAudioBuffer> buf = [current audioBufferAtIndex:0];
    [buf write:current->_soundBuffer maxLength:samples * sizeof(int16_t)];
}

unsigned jcv_input_poll(const void *u, int port)
{
    (void)u;
    GET_CURRENT_OR_RETURN(0);

    if (port < 0 || port >= NUMINPUTS)
        return 0;

    unsigned b = 0;
    for (int i = 0; i < OEColecoVisionButtonCount; ++i)
        if (current->_padData[port][i]) b |= cv_input_map[i];

    return b;
}

@end
